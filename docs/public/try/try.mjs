// "Try it": boot Linux in this tab, mount one docs page or starter template, and open it in Neovim next to a `nix repl` over its evaluation
// Engine: unkernel (Linux as WebAssembly). Programs: nix and neovim closures from cache.nixos.org,
// fetched lazily and verified. Yen sources, pages and templates come from this site (/try/*.json).
import { createKernel, MemoryFs, checkSupport } from "https://cdn.jsdelivr.net/npm/unkernel/dist/web.mjs";
import { decompress } from "https://cdn.jsdelivr.net/npm/fzstd/+esm";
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

// The file Neovim opens in a directory tree: `fleet.nix`, else the first `.nix` file.
const openIn = (tree) =>
  "fleet.nix" in tree ? "fleet.nix" : Object.keys(tree).sort().find((n) => typeof tree[n] === "string" && n.endsWith(".nix"));

// What the drawer opens: a docs page or a starter template. The right pane is one `nix repl` whose
// scope (`yen`, `checks`, the `help` tour) comes from docs/try/default.nix `repl`. `:r` there
// evaluates the files again after an edit on the left.
// A name reaches a Nix string below, so only plain names are accepted.
const kinds = {
  page: (name) => ({
    json: `pages/${name}.json`,
    entry: "(import /yen/docs/try { root = /yen; }).repl.page ./.",
    dir: (files) => (files._files ? "_files" : "."),
    // the lines tuios types first and the docs-pane tour come from the docs build (docs/try/default.nix)
    start: (pins) => pins.start.pages[name],
    docs: (pins) => pins.docs.pages[name],
  }),
  template: (name) => ({
    json: `templates/${name}.json`,
    entry: `(import /yen/docs/try { root = /yen; }).repl.template { name = "${name}"; dir = ./.; }`,
    dir: () => "modules",
    start: (pins) => pins.start.templates[name],
    docs: (pins) => pins.docs.templates[name],
  }),
};
const params = new URLSearchParams(location.search);
const kind = Object.keys(kinds).find((k) => params.has(k));
const name = kind && params.get(kind);

const support = await checkSupport();
if (!support.ok) fail(`This browser cannot run the guest: ${support.problems.join(", ")}`);
else if (!kind || !/^[a-z0-9-]+$/.test(name)) fail("Open /try/?page=<name> or /try/?template=<name>");
else boot(name, kinds[kind](name)).catch((e) => fail(String(e?.message ?? e)));

async function boot(name, subject) {
  say(`fetching yen sources and ${name}`);
  const [pins, yen, files] = await Promise.all(
    ["pins.json", "yen.json", subject.json].map((f) =>
      fetch(f).then((r) => (r.ok ? r.json() : Promise.reject(new Error(`${f}: HTTP ${r.status}`)))),
    ),
  );
  const work = new MemoryFs(files);
  const docsFs = new MemoryFs({ "tour.md": subject.docs(pins) });

  say("resolving nix, neovim and tuios");
  const infos = await closure([pins.nix, pins.neovim, pins.tuios]);
  let loaded = 0;
  const store = lazyStore(infos, {
    MemoryFs,
    decompress,
    keys: await importKeys(KEYS),
    onPath: () => say(`downloaded ${++loaded} store paths`),
  });

  say("booting");
  // Same settings as trynix (site/js/unkernel.js): several CPUs on the SMP kernel, each in a worker,
  // where the page is cross-origin isolated (/coi-sw.js); 2 GiB on a computer, 512 MiB on a touch
  // screen; expedited RCU, so the extra CPUs do not slow the boot. Nix's GC marks in parallel.
  const isolated = globalThis.crossOriginIsolated === true;
  const touch = matchMedia("(pointer: coarse)").matches;
  const cpus = isolated ? Math.max(1, Math.min(touch ? 2 : 4, Math.floor((navigator.hardwareConcurrency || 2) / 2))) : 1;
  const vm = await createKernel({
    cmdline: "console=hvc0 rdinit=/init rcupdate.rcu_expedited=1",
    memoryMiB: 1024,
    cpus,
    worker: isolated,
    mounts: { "/nix/store": store, "/yen": { fs: yen, readOnly: true }, "/docs": { fs: docsFs, readOnly: true }, "/w": work },
  });
  // tuios: Neovim on the left, `nix repl` top-right, and `docs` bottom-right.
  // the file tree (netrw) opens narrow on the example directory, the editor on its main file
  const sh = (s) => `'${s.replace(/'/g, "'\\''")}'`;
  const dir = subject.dir(files);
  const tree = dir === "." ? files : files[dir];
  const typed = subject
    .start(pins)
    .map((line) => `tuios send-text -s yen -w repl ${sh(line)} && tuios send-keys -s yen -w repl Enter`)
    .join(" && ");
  // Wait for the REPL prompt before typing the start lines so they appear once, at the prompt.
  const bootScript = [
    "set -e",
    "tuios new yen --detach --cwd /w >/dev/null",
    `tuios new-window -s yen editor --cwd /w -- nvim --cmd 'let g:netrw_winsize = 20' --cmd 'let g:netrw_banner = 0' -c ${sh(`Lexplore ${dir}`)} -c 'wincmd l' -c ${sh(`edit ${dir}/${openIn(tree)}`)} >/dev/null`,
    "tuios close-window -s yen 0 >/dev/null",
    `tuios split-window -s yen right --ratio 45 --name repl --cwd /w -- sh -c ${sh(`nix repl --expr ${sh(subject.entry)}; exec sh`)} >/dev/null`,
    `tuios split-window -s yen down -w repl --ratio 40 --name docs --no-focus --cwd /w -- nvim -R -c 'setlocal wrap linebreak nonumber signcolumn=no laststatus=0' -c 'nnoremap <buffer> q :q<CR>' /docs/tour.md >/dev/null`,
    `(tuios wait-for window-output -s yen -w repl --pattern 'nix-repl>' --timeout 60000 && ${typed}) >/dev/null 2>&1 &`,
    "exec tuios attach yen --terminal-mode --no-animations",
  ].join("\n");
  const pty = await vm.spawn("sh", ["-c", bootScript], {
    cols: term.cols,
    rows: term.rows,
    cwd: "/w",
    env: {
      PATH: `${pins.nix}/bin:${pins.neovim}/bin:${pins.tuios}/bin:/bin:/usr/bin`,
      HOME: "/tmp",
      SHELL: "/bin/sh",
      TERM: "xterm-256color",
      XDG_RUNTIME_DIR: "/tmp",
      // Boehm GC starts with a larger heap so an eval runs fewer collections. Half of the memory the
      // guest really booted with (the SDK may fall back below memoryMiB): the rest is for the kernel,
      // its page cache, tuios and Neovim. A heap as large as the guest fails ("failed to expand heap").
      GC_INITIAL_HEAP_SIZE: `${Math.floor(vm.memoryMiB / 2)}M`,
      // no network in the guest: never look for substituters or refresh anything online
      NIX_CONFIG: "experimental-features = flakes nix-command\nbuild-users-group =\nstore = /tmp/store\nsubstitute = false\nsubstituters =",
    },
  });
  say(`${name}: editor (left), nix repl (top-right), docs (bottom-right) — click a pane to focus; :r reloads after :w`);
  pty.output.pipeTo(new WritableStream({ write: (b) => term.write(b) }));
  term.onData((d) => pty.write(d));
  term.onResize(({ cols, rows }) => pty.resize(cols, rows));
}
