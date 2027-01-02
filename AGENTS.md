# Workspace Instructions — QuiZapp (`d:\dizi-film-quiz`)

## RepoMap MCP Usage (Every Prompt)

This repository includes a local build of **RepoMap MCP** at `output/repomap-mcp/dist/index.js` (restorable via `./tool/install_repomap.ps1`). Use its structural maps to guide exploration and edits on every task that touches code:

1. **Start with `repo_map`**: Before broadly reading files or grepping, call the `repomap` MCP tool `repo_map` with `projectRoot: "D:/dizi-film-quiz"` and a focused `tokenLimit` (e.g., `4096`–`8192`).
2. **Focus iteratively**: Once key files are read, pass them in `focusFiles` so PageRank surfaces related callers, dependents, and types without duplicating already-read files.
3. **Prioritize named symbols**: Whenever the user mentions specific classes, functions, RPCs, or services, pass them in `priorityIdentifiers` and use `search_identifiers` to locate exact definition and reference sites.
4. **CLI fallback**: If the `repomap` MCP server has not yet been loaded into the active session, run:
   ```powershell
   node output/repomap-mcp/dist/index.js --root D:/dizi-film-quiz --map-tokens 4096
   ```
   (Add `--focus-files ...` or `--priority-idents ...` as needed.)
5. **Respect scope**: RepoMap AST/PageRank maps cover source files and skip ignored/heavy generated outputs automatically; use `read_file` to inspect exact lines before editing.
