---
name: ast-grep
description: Structural code search by syntax, including declarations, method calls, unsafe blocks, and refactoring previews.
---

# Structural search with AST-grep

- Use `ast-grep` when syntax or nesting determines the match. Use `rg` for literals, regex, logs, and configuration text. Use Rust Code MCP when available for resolved definitions, references, types, and dependency graphs.
- Search the relevant directory or file. Return matches with paths and line numbers, and read nearby source only when needed.
- Use the command name `ast-grep`. On Linux, `sg` can be the system group command.

```bash
ast-grep run --lang rust --pattern '$VALUE.unwrap()' crates/
ast-grep run --lang rust --pattern '$VALUE.expect($$$ARGS)' crates/
```

Use `--json=stream` for complete structured results when a hook wraps the command with RTK. JSON includes zero-based line coordinates. For complete human-readable output with RTK installed, use `rtk proxy ast-grep run …`. RTK can cap the ordinary text preview.
For a large exact result, project the JSON to file and start line before returning it.

Keep searches read-only. Apply rewrites only when explicitly requested, after narrowing the scope and reviewing the matches.

For a complex rule or an unexpected match, consult the [official workflow](references/upstream.md) and its [rule reference](references/rule_reference.md) as needed.
