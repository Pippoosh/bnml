# BNML

A small number-indented markup language and an Odin parser for it

Trees without significant whitespace: depth is a number at the start of the line.

## Format

```bnml
; This is an example of BNML

0 cat: Pippin
1 age@int: 10
```

There are currently 4 valid types in BNML.

| Type | Odin Equivalent|
| --- | --- |
| string | string |
| int | int |
| float | f32 |
| bool | bool |

Types are optional. When not present, the value is parsed as a string.

A BNML line is a single node.
Each line follows the structure `<depth index><key>@<type>:<value>`

- depth index: A number indicating the node's depth in the tree. 0 represents a root node.
- key: The node's name or identifier.
- type: An optional type annotation.
- value: The node's data.

Whitespace is allowed between all sections of the line.
Leading and trailing spaces are trimmed from the key and value.

See `examples/ok.bnml` for a valid file and `examples/bad.bnml` for common errors.

## Usage

```odin
package main

import bnml "path/to/bnml"
import "core:fmt"

main :: proc() {
	lines, file_data, read_err := bnml.read_lines("examples/ok.bnml")
	if read_err != nil do return
	defer {
		delete(lines)
		delete(file_data)
	}
	val_err := bnml.validate_depths(lines[:])
	if val_err.kind != .None do return
	nodes, parse_err := bnml.parse(lines[:])
	defer {
		bnml.destroy_tree(nodes)
	}
	if parse_err.kind != .None do return
	fmt.println(nodes[0].children[0].value)
}
```

| Procedure | Description |
| --- | ---|
| read_lines | Load a file into lines |
| validate_depths | Validate the depth index of each line |
| parse | Build the node tree |
| destroy_node | Free one node and its children |
| destroy_tree | Free the tree |

| Error | Description |
| --- | --- |
| Invalid_Type_Annotation | Type annotation is not string, int, float, or bool |
| Invalid_Depth_Jump | Depth increased by more than 1, or a child appeared with no parent |
| Invalid_Syntax | Type annotation given without a key name |
| Failed_Conversion | Depth prefix or typed value could not be parsed |

## Tests

Tests are found in `tests/`

## Changelog

The CLI and C API have been removed from BNML.
Type annotations have now been added.

## Status

v0.2.0
The format may change.
