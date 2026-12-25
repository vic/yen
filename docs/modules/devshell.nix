# Devshell tasks: single source of truth for `docs/flake.nix` commands and generated `justfile`.
{
  yen,
  ...
}:
let
  b = builtins;

  tasks = [
    {
      name = "fmt";
      doc = "Format all tracked .nix files with nixfmt";
      body = ''
        git ls-files -z '*.nix' | while IFS= read -r -d "" f; do [ -f "$f" ] && printf '%s\0' "$f"; done | xargs -0 nixfmt
      '';
    }
    {
      name = "fmt-check";
      doc = "Check nixfmt formatting and statix lints";
      body = ''
        git ls-files -z '*.nix' | while IFS= read -r -d "" f; do [ -f "$f" ] && printf '%s\0' "$f"; done | timeout 60 xargs -0 nixfmt --check
        statix check -c statix.toml .
      '';
    }
    {
      name = "lint";
      doc = "Validate GitHub workflows (actionlint) and shell scripts (shellcheck)";
      body = ''
        actionlint .github/workflows/*.yml
        shellcheck docs/issue/*.sh
      '';
    }
    {
      name = "engine-test";
      doc = "Run engine, library, and style test suites and flake check";
      body = ''
        res=$(nix-instantiate --eval --strict --json ./tests/_run.nix -A summary)
        echo "$res" | jq .
        test "$(echo "$res" | jq -r .ok)" = "true"
        nix flake check --no-build "path:$PWD"
      '';
    }
    {
      name = "std-test";
      doc = "Run std sub-flake tests and flake check";
      body = ''
        res=$(nix eval --json "path:$PWD?dir=std#tests.summary")
        echo "$res" | jq .
        test "$(echo "$res" | jq -r .ok)" = "true"
        nix flake check --no-build "path:$PWD?dir=std"
      '';
    }
    {
      name = "agent-test";
      doc = "Run agent sub-flake tests and flake check";
      body = ''
        res=$(nix eval --json "path:$PWD?dir=agent#tests.summary")
        echo "$res" | jq .
        test "$(echo "$res" | jq -r .ok)" = "true"
        nix flake check --no-build "path:$PWD?dir=agent"
      '';
    }
    {
      name = "template-test";
      doc = "Evaluate templates as nix flake init copies them (pass names or omit for all)";
      body = ''
        names=("$@")
        if [ ''${#names[@]} -eq 0 ]; then
          mapfile -t names < <(ls templates)
        fi
        for t in "''${names[@]}"; do
          echo "== template $t"
          test -d "templates/$t" || { echo "no template $t" >&2; exit 1; }
          dir=$(mktemp -d)
          cp -r "templates/$t/." "$dir/"
          if [ -f "$dir/flake.nix" ]; then
            over=(--no-write-lock-file --override-input yen "path:$PWD")
            if grep -q 'yen-std' "$dir/flake.nix"; then
              over+=(--override-input yen-std "path:$PWD/std")
            fi
            res=$(nix eval --json "''${over[@]}" "path:$dir#yen.ok")
            echo "yen.ok = $res"
            test "$res" = "true"
            nix flake check --no-build "''${over[@]}" "path:$dir"
          else
            res=$(nix-instantiate --eval --strict --json --arg yenSrc "$PWD" "$dir/default.nix" -A ok)
            echo "ok = $res"
            test "$res" = "true"
          fi
          rm -rf "$dir"
        done
      '';
    }
    {
      name = "lean-test";
      doc = "Run Lean 4 proofs, zero-sorry check, and fleet verification";
      body = ''
        nix flake check -L "path:$PWD?dir=lean"
      '';
    }
    {
      name = "docs-write";
      doc = "Regenerate committed docs, workflows, issue templates, and justfile";
      body = ''
        nix run "path:$PWD?dir=docs#write-files"
      '';
    }
    {
      name = "docs-test";
      doc = "Run pure docs fleet checks and link verification";
      body = ''
        res=$(nix-instantiate --eval --strict --json ./docs/default.nix -A tests.summary)
        echo "$res" | jq .
        test "$(echo "$res" | jq -r .ok)" = "true"
      '';
    }
    {
      name = "docs-e2e";
      doc = "Run real NixOS and Home Manager e2e evaluations";
      body = ''
        res=$(nix eval --json "path:$PWD?dir=docs#e2e.summary")
        echo "$res" | jq .
        test "$(echo "$res" | jq -r .ok)" = "true"
      '';
    }
    {
      name = "docs-check";
      doc = "Verify committed generated files and issue extractor are current";
      body = ''
        nix flake check -L "path:$PWD?dir=docs"
      '';
    }
    {
      name = "docs-dev";
      doc = "Start the Astro Starlight documentation dev server";
      body = ''
        nix run "path:$PWD?dir=docs#write-files"
        cd docs
        CI=true pnpm install --config.confirmModulesPurge=false
        pnpm dev
      '';
    }
    {
      name = "docs-build";
      doc = "Build the Astro Starlight documentation site";
      body = ''
        nix run "path:$PWD?dir=docs#write-files"
        cd docs
        CI=true pnpm install --frozen-lockfile --config.confirmModulesPurge=false
        pnpm build
      '';
    }
    {
      name = "issue-eval";
      doc = "Evaluate Nix code blocks from an issue body";
      body = ''
        bash docs/issue/run.sh "$@"
      '';
    }
    {
      name = "issue-comment";
      doc = "Post or update an evaluation comment on a GitHub issue";
      body = ''
        gh issue comment "$1" --edit-last --body-file "$2" || gh issue comment "$1" --body-file "$2"
      '';
    }
    {
      name = "perf-lint";
      doc = "Run nixperf static performance linter across all Nix files";
      body = ''
        nixperf lint \
          --min-severity info \
          --fail-on info \
          --exclude docs/node_modules \
          --exclude docs/dist \
          --exclude docs/.astro \
          --exclude .direnv \
          --exclude .git \
          --exclude .jj \
          .
      '';
    }
    {
      name = "perf";
      doc = "Measure Nix evaluation performance with nixperf (all, engine, docs, std, agent)";
      body = ''
        suite="''${1:-all}"
        runs="''${PERF_RUNS:-3}"
        warmup="''${PERF_WARMUP:-1}"
        run_suite() {
          case "$1" in
            engine)
              echo "== perf: engine (./tests/_run.nix)"
              nixperf profile --runs "$runs" --warmup "$warmup" --file ./tests/_run.nix -- --json summary
              ;;
            docs)
              echo "== perf: docs (./docs/default.nix)"
              nixperf profile --runs "$runs" --warmup "$warmup" --file ./docs/default.nix -- --json tests.summary
              ;;
            std)
              echo "== perf: std"
              nixperf profile --runs "$runs" --warmup "$warmup" "path:$PWD?dir=std#tests.summary"
              ;;
            agent)
              echo "== perf: agent"
              nixperf profile --runs "$runs" --warmup "$warmup" "path:$PWD?dir=agent#tests.summary"
              ;;
            *)
              echo "unknown suite: $1 (expected: all, engine, docs, std, agent)" >&2
              exit 1
              ;;
          esac
        }
        if [ "$suite" = "all" ]; then
          run_suite engine
          run_suite docs
        else
          run_suite "$suite"
        fi
      '';
    }
    {
      name = "perf-check";
      doc = "Run perf-lint and compare performance against a base git ref (PR regression gate)";
      body = ''
        perf-lint

        base_ref="''${1:-''${PERF_BASE_REF:-}}"
        engine_runs="''${PERF_ENGINE_RUNS:-3}"
        docs_runs="''${PERF_DOCS_RUNS:-2}"
        warmup="''${PERF_WARMUP:-1}"
        max_alloc="''${PERF_MAX_ALLOC_REGRESSION:-5}"
        max_rss="''${PERF_MAX_RSS_REGRESSION:-10}"
        max_time="''${PERF_MAX_TIME_REGRESSION:-25}"

        tmp=$(mktemp -d)
        cleanup() {
          if [ -d "$tmp/base" ]; then
            git worktree remove --force "$tmp/base" >/dev/null 2>&1 || true
          fi
          rm -rf "$tmp"
        }
        trap cleanup EXIT

        if [ -z "$base_ref" ]; then
          echo "== perf-check: no base ref; profiling current tree"
          nixperf profile --runs "$engine_runs" --warmup "$warmup" --json-out "$tmp/head-engine.json" --file ./tests/_run.nix -- --json summary
          nixperf profile --runs "$docs_runs" --warmup "$warmup" --json-out "$tmp/head-docs.json" --file ./docs/default.nix -- --json tests.summary
          exit 0
        fi

        base_sha=$(git rev-parse --verify "$base_ref" 2>/dev/null || git rev-parse --verify "origin/$base_ref")
        echo "== perf-check: comparing against $base_ref ($base_sha)"
        git worktree add --detach "$tmp/base" "$base_sha"

        nixperf profile --runs "$engine_runs" --warmup "$warmup" --json-out "$tmp/base-engine.json" --file "$tmp/base/tests/_run.nix" -- --json summary >/dev/null
        nixperf profile --runs "$engine_runs" --warmup "$warmup" --json-out "$tmp/head-engine.json" --file ./tests/_run.nix -- --json summary >/dev/null

        nixperf profile --runs "$docs_runs" --warmup "$warmup" --json-out "$tmp/base-docs.json" --file "$tmp/base/docs/default.nix" -- --json tests.summary >/dev/null
        nixperf profile --runs "$docs_runs" --warmup "$warmup" --json-out "$tmp/head-docs.json" --file ./docs/default.nix -- --json tests.summary >/dev/null

        status=0
        echo "## Engine Suite (./tests/_run.nix)"
        if ! nixperf compare --max-alloc-regression "$max_alloc" --max-rss-regression "$max_rss" --max-time-regression "$max_time" "$tmp/base-engine.json" "$tmp/head-engine.json" | tee "$tmp/engine.md"; then
          status=1
        fi
        echo ""
        echo "## Docs Suite (./docs/default.nix)"
        if ! nixperf compare --max-alloc-regression "$max_alloc" --max-rss-regression "$max_rss" --max-time-regression "$max_time" "$tmp/base-docs.json" "$tmp/head-docs.json" | tee "$tmp/docs.md"; then
          status=1
        fi

        if [ -n "''${GITHUB_STEP_SUMMARY:-}" ]; then
          {
            echo "## Nix Performance Comparison vs $base_ref"
            echo ""
            echo "### Engine Suite"
            cat "$tmp/engine.md"
            echo ""
            echo "### Docs Suite"
            cat "$tmp/docs.md"
          } >> "$GITHUB_STEP_SUMMARY"
        fi

        exit "$status"
      '';
    }
    {
      name = "ci";
      doc = "Run the full local CI check suite";
      body = ''
        for c in fmt-check lint perf-lint engine-test std-test agent-test template-test lean-test docs-test docs-e2e docs-check docs-build; do
          echo "== $c"
          "$c"
        done
      '';
    }
  ];

  renderRecipe = t: ''
    # ${t.doc}
    ${t.name} *args:
        ${t.name} {{args}}
  '';

  justfile = ''
    # DO-NOT-EDIT. Generated by docs/modules/devshell.nix (the docs fleet). Regenerate: nix run ./docs#write-files
    # All recipes forward to commands provided by the ./docs devshell.

    # List all available devshell tasks
    default:
        @just --list

    ${b.concatStringsSep "\n" (map renderRecipe tasks)}'';
in
{
  yen.aspects.devshell = {
    at = yen.root;
    out.devTasks = tasks;
    repoFiles.justfile = justfile;
    assertions = {
      "devshell.tasks-documented" = b.all (t: t.name != "" && t.doc != "" && t.body != "") tasks;
    };
  };
}
