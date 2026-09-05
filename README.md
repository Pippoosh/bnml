# BNML

A small numbered-indent markup language and an Odin parser for it.

Trees without significant whitespace: depth is a number at the start of the line.

## Format

```
0 person
1 name: Ada
1 address
2 city: London
2 note: see section 3: extras
```

See `examples/ok.bnml` for a valid file and `examples/bad.bnml` for an indent jump that fails validation.

- After `strip`, every remaining line starts with a **digit prefix** (`0`, `1`, `2`, …). That number is the depth. A line with no leading digits is `Malformed_Line`.
- After the number: `key` or `key: value`.
- Depth may stay the same, go down by any amount, or go up by **exactly 1**. A jump like `0` then `2` is `Invalid_Indent_Sequence`. The first line must be depth `0`.
- `strip` drops blank lines and lines whose first non-space character is `;`. Inline `;` is not a comment.
- The first unescaped `:` splits key from value. Both sides are trimmed. In the key, `\:` is a literal colon and `\\` is a literal backslash. The value is not unescaped — `:`, `\`, and everything else can be written as-is.

## Build

Requires [Odin](https://odin-lang.org/).

```sh
odin build cmd/bnml -out:bnml
```

## CLI

```
bnml validate <path>
bnml parse <path>
bnml find <path> <key>
```

```sh
./bnml validate examples/ok.bnml
./bnml parse examples/ok.bnml
./bnml find examples/ok.bnml name
./bnml validate examples/bad.bnml
```

- `validate` — exit 0 if the file is valid
- `parse` — print the tree
- `find` — print each matching node and its descendants (exact key)

## Library

```odin
package main

import bnml "path/to/bnml"
import "core:fmt"

main :: proc() {
	lines, data, err := bnml.read_lines("file.bnml")
	if err != .None {
		fmt.println(err)
		return
	}
	defer delete(data)
	defer delete(lines)

	bnml.strip(&lines)

	roots, parse_err := bnml.parse(lines[:])
	if parse_err != .None {
		fmt.println(parse_err)
		return
	}
	defer bnml.destroy_tree(&roots)

	bnml.print_tree(roots[:])

	hits := bnml.find_nodes(roots[:], "name")
	defer delete(hits)
}
```

`Node` has `key`, `value`, and `children`. Errors are `File_Read_Failed`, `Invalid_Indent_Sequence`, and `Malformed_Line`.

`read_lines` and `strip` are separate from `parse`. Without `strip`, blank and comment lines are `Malformed_Line`.

| Proc | What it does |
| --- | --- |
| `read_lines` | Load a file into lines |
| `strip` | Trim lines; drop blanks and whole-line `;` comments |
| `validate` | Check prefixes / indent sequence |
| `parse` | Validate + build the tree |
| `parse_unchecked` | Build the tree without the `Malformed_Line` pass; indent jumps still fail |
| `find_nodes` | Collect every node with that exact key |
| `print_tree` / `print_node` | Dump a node and its descendants to stdout |
| `destroy_node` | Free one node and its children |
| `destroy_tree` | Free the tree |

## Status

v0 — the format may change.
