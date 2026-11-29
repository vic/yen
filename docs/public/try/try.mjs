// "Try it": boot Linux in this tab, mount one docs page or starter template, and open it in Neovim next to a `nix repl` over its evaluation
// Engine: unkernel (Linux as WebAssembly). Programs: nix and neovim closures from cache.nixos.org,
// fetched lazily and verified. Yen sources, pages and templates come from this site (/try/*.json).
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
    // the lines tmux types first come from the docs build (docs/try/default.nix `start`)
    start: (pins) => pins.start.pages[name],
  }),
  template: (name) => ({
    json: `templates/${name}.json`,
    entry: `(import /yen/docs/try { root = /yen; }).repl.template { name = "${name}"; dir = ./.; }`,
    dir: () => "modules",
    start: (pins) => pins.start.templates[name],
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

  say("resolving nix, neovim, tmux and coreutils");
  const infos = await closure([pins.nix, pins.neovim, pins.tmux, pins.coreutils]);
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
    mounts: { "/nix/store": store, "/yen": { fs: yen, readOnly: true }, "/w": work },
  });
  // tmux: Neovim with the file tree on the left, a `nix repl` on the right (a shell stays when it exits).
  // Each tmux argument is its own argv entry; only the two pane commands pass through a shell.
  // the file tree (netrw) opens narrow on the example directory, the editor on its main file
  const dir = subject.dir(files);
  const tree = dir === "." ? files : files[dir];
  const nvim = `nvim --cmd 'let g:netrw_winsize = 20' --cmd 'let g:netrw_banner = 0' -c 'Lexplore ${dir}' -c 'wincmd l' -c 'edit ${dir}/${openIn(tree)}'`;
  const tmux = ["-f", "/dev/null", "new-session", "-s", "yen", nvim, ";", "set", "-g", "mouse", "on", ";", "set", "-g", "status", "off"];
  // The pane turns terminal echo off and only then signals `repl`; tmux waits for it before it types
  // the start lines, so they show once, at the REPL prompt, and not echoed above the banner.
  const repl = `stty -echo; tmux wait-for -S repl; nix repl --expr '${subject.entry}'; stty echo; exec sh`;
  const typed = subject.start(pins).flatMap((line) => [";", "send-keys", "-l", line, ";", "send-keys", "Enter"]);
  const pty = await vm.spawn("tmux", [...tmux, ";", "split-window", "-h", "-l", "45%", repl, ";", "wait-for", "repl", ...typed], {
    cols: term.cols,
    rows: term.rows,
    cwd: "/w",
    env: {
      PATH: `${pins.nix}/bin:${pins.neovim}/bin:${pins.tmux}/bin:${pins.coreutils}/bin:/bin:/usr/bin`,
      HOME: "/tmp",
      TERM: "xterm-256color",
      TMUX_TMPDIR: "/tmp",
      // Boehm GC starts with a larger heap so an eval runs fewer collections. Half of the memory the
      // guest really booted with (the SDK may fall back below memoryMiB): the rest is for the kernel,
      // its page cache, tmux and Neovim. A heap as large as the guest fails ("failed to expand heap").
      GC_INITIAL_HEAP_SIZE: `${Math.floor(vm.memoryMiB / 2)}M`,
      // no network in the guest: never look for substituters or refresh anything online
      NIX_CONFIG: "experimental-features = flakes nix-command\nbuild-users-group =\nstore = /tmp/store\nsubstitute = false\nsubstituters =",
    },
  });
  say(`${name}: Neovim on the left, nix repl on the right (click a pane to focus it; :r reloads after :w)`);
  pty.output.pipeTo(new WritableStream({ write: (b) => term.write(b) }));
  term.onData((d) => pty.write(d));
  term.onResize(({ cols, rows }) => pty.resize(cols, rows));
}
