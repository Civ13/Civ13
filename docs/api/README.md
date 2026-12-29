# Generating the source API reference

Civ13 uses [SpacemanDMM dmdoc suite-1.10](https://github.com/SpaceManiac/SpacemanDMM/releases/tag/suite-1.10),
GPL-3.0, rather than PHPDocumentor (PHP) or Doxygen (no native DM parser).
The upstream DM preprocessor/parser reads the real `civ13.dme`, including macros,
conditional compilation and inheritance. No alternate DME or regex parser is maintained.
The tool renders annotated files, macros, types, vars, global/member procs, inheritance,
module/type navigation and browser-side navigation filtering. It does not infer descriptions
for every declaration, document inactive branches, or replace DreamMaker compilation.

## Local generation

Install Python 3.12 or newer. In the repository root on Windows, use a verified interpreter:

```powershell
& 'C:\Path\To\Python\python.exe' scripts/build-api-docs.py
```

On Linux x64:

```sh
python3 scripts/build-api-docs.py
```

The script downloads the Windows/Linux x64 release executable over HTTPS and verifies
its SHA-256 against the upstream `suite-1.10.sha256` manifest values committed in the script.
This pins release bytes; it is not independent signature verification. Upstream also publishes
an armored signed manifest. No executable is committed. To upgrade, review the release,
manifest and compatibility, update both hashes and tag, then run both CI and local generation.

Output is ignored `dmdoc/`; open `dmdoc/index.html` in a browser or serve that directory
with `python3 -m http.server --directory dmdoc`. Logs are in `.cache/api-docs/generation.log`.
Generation replaces only the fixed repository-root `dmdoc/` directory. Do not store edits there.
For clickable source links run from a pushed branch with its upstream configured.
Links target the recorded commit; CI builds the PR head, not a merge preview.

## Contributor comments

Use Markdown with `///` or `/** ... */` immediately before the declaration:

```dm
/** Stores a target and reusable arguments.
 * See [/datum/callback/dynamic] for invocation-time targets.
 */
/datum/callback

/// Calls the target and returns its result.
/datum/callback/proc/Invoke(...)
```

Use `//!` or `/*! ... */` inside an item for that enclosing item; at file scope these
annotate the module. Document arguments, return values, side effects and sleep behavior
in prose. Crosslinks use `[/type/proc/name]`, `[/type/var/name]`, `[MACRO]` or
`[label][/type]`; the destination must be documented. Escape literal bracket expressions
or format them as code. A one-line type note without documented members may not get a page.
Only `///` and `/** */` are read; a plain `//` comment never reaches the reference. A comment
above the first of a group of vars or defines documents that one item only, so keep section
headings as plain `//` comments. The landing page is `docs/api/index.md`, set as `index_file`
in `SpacemanDMM.toml`; every link on it must point at a documented item.
See the [upstream conventions](https://github.com/SpaceManiac/SpacemanDMM/blob/suite-1.10/crates/dmdoc/README.md).

## Validation and publication

The read-only-permissions PR/default-branch workflow builds and uploads an HTML artifact
and diagnostic log. It never deploys PR content and requires no secrets. Bulk HTML stays
out of history. `build.json` records head SHA, generator hash and page count.
The script checks local links, fragments, assets, and representative callback proc pages.
`baseline-diagnostics.txt` lists the crosslink diagnostics the build accepts. It is empty:
any diagnostic fails the build, so fix the comment (document the target, or put bracketed
text in backticks) instead of adding a line there.
dmdoc prints parser errors but may return success, so unexpected stderr also fails validation.
Coverage is deliberately informational, not a universal annotation requirement.

The hosted reference is [civ13.github.io/Civ13](https://civ13.github.io/Civ13/).
The master-only Pages workflow regenerates, validates and publishes the same output,
with write permissions restricted to the deployment job. PRs only build artifacts.
Every generated page header also links to the companion [UML Atlas](https://civ13.github.io/architecture/),
[Crafting Atlas](https://civ13.github.io/Civ13/crafting/) and [Player wiki](https://civ13.github.io/Civ13/wiki/);
the root showcase and player wiki remain separate sites.
Markdown guides inside the `core/` submodule (including nested `README.md` pages such as
`core/tools/savestream/README.md`) are rewritten by `core_links()` to open their generated HTML
pages when present rather than falling back to external GitHub links.

Search on every page links to `index.html#search` (focusing the search box automatically and
accepting an optional `?q=` query parameter), where case-insensitive words match documented
page paths and proc, var and macro anchors and rank exact/tail matches ahead of deeper paths.
Leading type slashes and actual `.dm`/`.md` filenames are supported. Press Enter to focus the first result,
then Enter to follow it (or Escape to clear the query). Results are capped at 100; refine the query for more precise
matches. JavaScript is required for search, while the generated reference remains
browsable without it. This searches emitted documentation, not every source declaration.
The footer and build.json identify the exact source commit.

## Admin proc browser

The same `///` and `/** */` comments describe procs in the in-game proc browser
(View Variables "Call Proc", Advanced ProcCall Target, Debug Menu and Global Proc
Browser). The game lists every proc itself; `scripts/build_proc_index.py` writes the
argument lists and descriptions of documented procs, and of verbs with a `set desc`,
to `code/modules/admin/callproc/proc_index.json`, which is embedded in the .rsc and
read on first use. After adding or changing a doc comment run
`python3 scripts/build_proc_index.py` (`agent_preflight.py generated --write` does it
too). An override without its own comment shows the nearest documented definition up
its type chain, so document the base proc first.
