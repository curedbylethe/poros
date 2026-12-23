# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [1.1.0] - 2026-12-23

### Added

- Maintainers can preview a release and prepare a versioned pull request from GitHub Actions. ([#22](https://github.com/curedbylethe/poros/pull/22)) by @curedbylethe
- - `poros add --stdin --name NAME` stages standard input as one entry. The name is required and checked before Poros reads any input. - Input goes through the existing copy path into a locked private spool directory. The 128 MiB cap applies while reading. Oversized and empty input fail with exit `7`, add no entry and leave no staged data. - The CLI reference explains upstream failures: Poros stages whatever the command wrote, because a pipe carries no exit status. It covers `pipefail`, `SIGPIPE`, and how to stage only after success. - Help text and the Bash, Zsh and Fish completions include the new form. The local IPC protocol is unchanged. ([#26](https://github.com/curedbylethe/poros/pull/26)) by @curedbylethe
- add drag-and-drop staging for local and promised files ([#24](https://github.com/curedbylethe/poros/pull/24)) by @curedbylethe

### Fixed

- repin Poros release workflows ([#27](https://github.com/curedbylethe/poros/pull/27)) by @curedbylethe

### Other Changes

- credit clip-scylf and link Poros GitHub history (`1cb5663`) by Parsa
- update projectmem files (`3b634d3`) by Parsa
- add chinese readme translation (`3fe5f7f`) by Parsa
- run engentic project-init for workflow data (`1691d51`) by Parsa
