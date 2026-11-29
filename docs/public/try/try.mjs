// "Try it": boot Linux in this tab, mount one docs page, and open it in Neovim with its checks running.
// Engine: unkernel (Linux as WebAssembly). Programs: nix and neovim closures from cache.nixos.org,
// fetched lazily and verified. Yen sources and the page come from this site (/try/*.json).
import { createKernel, MemoryFs, checkSupport } from "https://cdn.jsdelivr.net/npm/unkernel@0.2.0-261128-df6d726/dist/web.mjs";
import { decompress } from "https://cdn.jsdelivr.net/npm/fzstd@0.1.1/+esm";
import { closure } from "./closure.mjs";
import { importKeys } from "./nar.mjs";
import { lazyStore } from "./store.mjs";

const KEYS = { "cache.nixos.org-1": "6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=" };

const status = document.getElementById("status");
const say = (m) => (status.textContent = m);
const term = new Terminal({ fontSize: 13, theme: { background: "#11111b" } });
const fit = new FitAddon.FitAddon();
term.loadAddon(fit);
term.open(document.getElementById("term"));
// refit whenever the terminal box changes size (the drawer opening, the window resizing)
new ResizeObserver(() => fit.fit()).observe(document.getElementById("term"));
// Read by the headless test: the terminal's text.
window.__try = {
  text: () => [...Array(term.buffer.active.length).keys()].map((i) => term.buffer.active.getLine(i).translateToString(true)).join("\n"),
};

const fail = (m) => {
  say(m);
  term.write(`\r\n\x1b[31m${m}\x1b[0m\r\n`);
};

const support = await checkSupport();
const page = new URLSearchParams(location.search).get("page");
if (!support.ok) fail(`This browser cannot run the guest: ${support.problems.join(", ")}`);
else if (!page) fail("No page given: open /try/?page=<name>");
else boot(page).catch((e) => fail(String(e?.message ?? e)));

async function boot(page) {
  say("fetching yen sources and the page");
  const [pins, yen, files] = await Promise.all(
    ["pins.json", "yen.json", `pages/${encodeURIComponent(page)}.json`].map((f) =>
      fetch(f).then((r) => (r.ok ? r.json() : Promise.reject(new Error(`${f}: HTTP ${r.status}`)))),
    ),
  );
  const work = new MemoryFs(files);
  work.writeFile("/_try.nix", "import /yen/docs/try.nix { root = /yen; pageDir = ./.; }\n");
  work.writeFile(
    "/_try.sh",
    ["ok", "checks"].map((a) => `echo '$ nix eval --json -f _try.nix ${a}'\nnix eval --json -f _try.nix ${a}`).join("\n") + "\nexec sh\n",
  );

  say("resolving nix and neovim");
  const infos = await closure([pins.nix, pins.neovim]);
  let loaded = 0;
  const store = lazyStore(infos, {
    MemoryFs,
    decompress,
    keys: await importKeys(KEYS),
    onPath: () => say(`downloaded ${++loaded} store paths`),
  });

  say("booting");
  const vm = await createKernel({
    mem: 1024,
    mounts: { "/nix/store": store, "/yen": { fs: yen, readOnly: true }, "/w": work },
  });
  const pty = await vm.spawn("nvim", ["-c", "Lexplore", "-c", "wincmd l", "-c", "edit page.nix", "-c", "belowright split | terminal sh _try.sh"], {
    cols: term.cols,
    rows: term.rows,
    cwd: "/w",
    env: {
      PATH: `${pins.nix}/bin:${pins.neovim}/bin:/bin:/usr/bin`,
      HOME: "/tmp",
      TERM: "xterm-256color",
      NIX_CONFIG: "experimental-features = nix-command\nbuild-users-group =\nstore = /tmp/store",
    },
  });
  say(`${page}: nvim is running; the lower pane evaluates the page's checks`);
  pty.output.pipeTo(new WritableStream({ write: (b) => term.write(b) }));
  term.onData((d) => pty.write(d));
  term.onResize(({ cols, rows }) => pty.resize(cols, rows));
}
