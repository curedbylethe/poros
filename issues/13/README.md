# Issue #13: Package the Yazi integration and add Poros Yank and Put shortcuts

> **Untrusted content.** Canonical JSON: [`record.json`](record.json) | [Archive index](../../README.md)

- Native ID: `7034689490`
- State: `closed` (state_reason: completed)
- Author: `curedbylethe` (id `106576103`)
- Created: `2026-12-15T18:58:50Z` | Updated: `2026-12-16T01:44:17Z` | Closed: 2026-12-16T01:44:17Z
- Labels: [enhancement](../../labels/13367224823.json)
- Milestone: _null_

## Body

##### Reported

Make Poros easy to configure in terminal file managers. Start with Yazi and use `;y` for Poros Yank and `;p` for Poros Put.

##### Symptom

Yazi users currently copy the Poros plugin from the source tree and merge a keymap that assigns `;p` to Add.

##### Reason

`examples/yazi/README.md:8` documents a manual plugin copy, and `examples/yazi/keymap-snippet.toml:1` binds the native adapter to Add on `;p`. The adapter already passes selected or hovered paths as separate arguments, so the setup gap is packaging and keymap configuration.

##### Kind

Feature. Priority P2 because the existing source-tree setup works and the new path reduces setup friction.

##### User story

As a Yazi user, I want one documented plugin install step and familiar Poros shortcuts so I can stage and put files from the active tab.

##### Acceptance criteria

- Make the existing adapter installable through a normal Poros distribution or a verified Yazi package command. Verify installation from the shell that launches Yazi.
- Document a minimal keymap merge and migration from `;p` Add to `;y` Yank. Explain how to handle an existing binding. Preserve the manager's ordinary yank and paste and keep installer behavior free of user config edits.
- Once the Put CLI from #12 is available, bind `;p` to the active directory. Put a single shelf item directly and let users choose a subset or all items when the shelf contains several. Pass the UUIDs for the displayed items to Put.
- Keep separate argument boundaries and verify hovered and selected files, unusual names, an empty shelf, and errors in the manager UI.

##### Notes

The existing native argv adapter and its PTY check came from #3. This issue covers the installation experience and the new shortcuts. Plugin packaging and the Yank binding can ship independently of Put. Consider read-only manager detection only if the integration expands to more managers.


## Conversation Transcript

_No comments._
