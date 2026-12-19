# Papyrus compile checks

Two layers, because the cloud cannot run the Papyrus compiler (it and the vanilla script sources are on the play PC).

## 1. Static checks (CI, every push and pull request)

`python Scripts/tests/run_checks.py` runs every static check; GitHub Actions runs the same on each push
(`.github/workflows/papyrus-checks.yml`).

- `Scripts/tests/papyrus_lint.py`: reserved words used as names (`int state`), parameters/locals that repeat a
  script variable, property, parameter or outer local ignoring case (`Float endGt` vs `EndGt`, `anchor` vs
  `Anchor[]`), unqualified calls to another script's global function without `Import` (`Wait(1.0)` without
  `Import Utility`), unknown `Import`s, and `Script.Func()` on a function that is not global.
  `python Scripts/tests/papyrus_lint.py path\to\One.psc` checks one file.
- `Scripts/tests/check_type_name_clash.py`: names that clash with a type (`int weather`, `Book book`).
- The feature checks (`check_*.py` under `Scripts/tests` and `Tools/*/tests`).

These catch the mistakes that broke PC builds before. They cannot know whether a vanilla function exists or what
its arguments are: that needs the real compiler.

## 2. Real compile on the play PC

```
cd D:\ModdingTools\MantellaForks\<your Mantella-Spell checkout>
git fetch origin main
powershell -ExecutionPolicy Bypass -File Tools\PapyrusCompile\compile_changed.ps1
```

Compiles every `.psc` changed against `origin/main` (committed on the branch, staged, unstaged or untracked).
`-All` compiles every script in the repository, `-Files a.psc,b.psc` only those, `-Base <ref>` changes what
"changed" is measured against, `-Lint` runs the static checks first.

Output goes to `%TEMP%\PapyrusCompileCheck\<time>` and is deleted afterwards (`-KeepOutput` keeps it). The game's
Data folder and Vortex staging are never written. Exit code 1 if any script fails; the last result is in
`%TEMP%\PapyrusCompileCheck\last-result.txt`.

Import folders are found by themselves: the script's own folder, every source folder in the repository, SKSE's
sources (the `Form.psc` that declares `SendModEvent`), the vanilla sources, then any other script the file names
(HiggsVR, planck, SKI_ConfigBase, PO3_SKSEFunctions, MiscUtil, UIExtensions ...) looked up in Vortex staging, the
game's Data and the MantellaTyping stubs. That index is cached; run with `-Reindex` after installing a mod that
brings new script sources. Override any guess with `-Compiler`, `-Vanilla` or `-SearchRoots`.
