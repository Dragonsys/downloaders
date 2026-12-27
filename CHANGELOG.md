# Changelog

All notable changes to this project are listed here. The format follows Keep a Changelog, and versions follow Semantic Versioning; the current version is in `VERSION`.

## [Unreleased] - 2.1.1

## 2.1.0 - 2026-12-27

### Added

- GitHub Actions checks (syntax for bash, JavaScript and PowerShell; ShellCheck; PSScriptAnalyzer) and SonarQube Cloud analysis (#1).
- A `dev` branch with pull requests, `VERSION` and this changelog (#9).
- MyMiniFactory `99_mmf_extract_all_zips.ps1`: `$LOCAL_STAGING` (extract on a local disk, move with robocopy) and `$DELETE_AFTER_EXTRACT`.

### Changed

- Bash scripts: cleared the ShellCheck warnings (unused variables, bare redirections, a declaration that could hide an exit code) (#18).
- Windows scripts: renamed four internal functions to PowerShell's naming rules and documented two ignored errors; CI no longer warns about Write-Host, which the scripts use on purpose (#19).

### Fixed

- MyMiniFactory `99_mmf_extract_all_zips.ps1`: multi-part rars numbered `part01`/`part001` were skipped entirely; they are now extracted once, from the first part, into `<name>_extracted`.
- MakerWorld browser downloader: file names in zips without the UTF-8 flag are decoded as CP437 instead of UTF-8, so accented names from older zip tools are no longer garbled (#4).
- All bash downloaders: curl only follows redirects to HTTPS (`--proto =https --proto-redir =https`), so a redirect can't switch to plain HTTP and expose a cookie (#8).
- Browser scripts: an unexpected error now shows in the status panel and the Console instead of only as "Uncaught (in promise)" (#3).
- Browser scripts: 10 regular expressions rewritten so long page text can't make them backtrack for a long time (#2).
- Console reset snippets (Heroes Infinite, Loot Studios, Patreon): after clearing, they now print "Collector data cleared." with `console.log` instead of ending on a bare text value (#5).
- MakerWorld browser downloader: text from the site (such as model titles) can no longer inject line breaks or control characters into the Console log (#7).
- Heroes Infinite, Loot Studios and MyMiniFactory READMEs: they now say to type `allow pasting` only when Chrome's paste warning asks for it. Typed at any other time, the Console reads it as code and answers with a SyntaxError (#22).

## 2.0.0

Earlier versions: see the git history.
