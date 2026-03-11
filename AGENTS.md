# AGENTS.md

## Overview
This is mono repository which contains multiple source code files separated into different directories and their respective responsibilities.
- apps
|- server (golang server)
|- web (vite+react web)
|- mobile (flutter mobile)

- Server: @apps/server
- Client: have 2 directories
    - @apps/web
    - @apps/mobile

## Token Efficiency
- Never re-read files you just wrote or edited. You know the contents.
- Never re-run commands to "verify" unless the outcome was uncertain.
- Don't echo back large blocks of code or file contents unless asked.
- Batch related edits into single operations. Don't make 5 edits when 1 handles it.
- Skip confirmations like "I'll continue..."  Lust do it.
- If a task needs 1 tool call, don't use 3. Plan before acting.
- Do not summarize what you just did unless the result is ambiguous or you need additional input.

## Core Principles
- **Simplify first**: Make everything every changes as simple as possible. Impact minimal code.
- **No Laziness**: Always do the right thing, find the right way find the root cause, and no temporaty fixes. Senior developers standards.
- **Minimalism**: Keep things simple focus only on the essential aspects and avoid unnecessary complexity, avoid introducing bugs.

## Git Rules
= Don't commit any message to the master branch without testing all changes and functionality.
= Don't commit any message to the prod branch without prior approval.
- Don't push any changes to the prod branch without prior approval.
