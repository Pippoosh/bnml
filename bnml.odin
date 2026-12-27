/*
bnml is a small indented key-value format.

Each node line is `<depth index><key>:<value>`, or `<depth index><key>@<type>:<value>`.
Depth starts at 0 and may increase by at most 1 from the previous node.
Blank lines and `;` comment-only lines are ignored.
*/
package bnml

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"

/*
Kinds of bnml errors.

- `None`: no error
- `Invalid_Type_Annotation`: `@type` is not `string`, `int`, `float`, or `bool`
- `Invalid_Depth_Jump`: depth increased by more than 1, or a child appeared with no parent
- `Invalid_Syntax`: a type annotation was given without a key name
- `Failed_Conversion`: a depth prefix or typed value could not be parsed
*/
Error_Kind :: enum {
	None = 0,
	Invalid_Type_Annotation,
	Invalid_Depth_Jump,
	Invalid_Syntax,
	Failed_Conversion,
}

/*
A parse or validation error.

`kind == .None` means success.
`line` is 1-based.
`desc` is produced with `fmt.tprintf` and is valid until the next temporary allocator reset.
*/
Error :: struct {
	kind: Error_Kind,
	line: int,
	desc: string,
}

/*
A bnml value.

Untyped values are stored as `string`.
Typed values use `string`, `int`, `f32`, or `bool`.
*/
Value :: union {
	string,
	int,
	f32,
	bool,
}

/*
Represents `<depth index><key>:<value>` literally.
Children are all the nodes one layer deeper and directly below the current node in the bnml file.
*/
Node :: struct {
	key:      string,
	value:    Value,
	children: [dynamic]^Node,
}

/*
Reads lines from a file into a `[dynamic]string`.

NOTE:
- `lines` contains strings that reference `file_data`.
- `file_data` must remain alive while any string in `lines` is used.
- Free `lines` before `file_data`.
*/
read_lines :: proc(
	path: string,
	allocator := context.allocator,
) -> (
	lines: [dynamic]string,
	file_data: []byte,
	err: os.Error,
) {
	file, file_read_err := os.read_entire_file(path, allocator)
	if file_read_err != nil do return nil, nil, file_read_err
	file_str := string(file)
	lines = make([dynamic]string, allocator)
	for line in strings.split_lines_iterator(&file_str) {
		append(&lines, line)
	}
	return lines, file, nil
}

/*
Split the line `<depth index><key>:<value>` into `<depth index>` and `<key>:<value>`
*/
@(private)
split_digits_prefix :: proc(line: string) -> (prefix: string, rest: string) {
	split_idx := len(line)
	for r, idx in line {
		if !(r >= '0' && r <= '9') {
			split_idx = idx
			break
		}
	}
	return line[:split_idx], strings.trim_left_space(line[split_idx:])
}

/*
Checks that every node line has a depth prefix, and that depth never jumps by more than 1.

Does not check key/value syntax or type annotations.
On error, `err.line` is 1-based.

NOTE:
- Blank files are valid
- Newlines are valid
- Empty kv pairs are valid
- Comment only lines are valid. Comments cannot be on the same line as a node.
*/
validate_depths :: proc(lines: []string) -> (err: Error) {
	root := -1
	for line, idx in lines {
		trimmed := strings.trim_space(line)
		if trimmed == "" do continue
		if trimmed[0] == ';' do continue

		prefix, _ := split_digits_prefix(trimmed)

		prefix_num, conv_ok := strconv.parse_int(prefix)
		if !conv_ok do return {.Failed_Conversion, idx + 1, fmt.tprintf("Failed to convert: `%v` to int", prefix)}
		if prefix_num > root + 1 do return {.Invalid_Depth_Jump, idx + 1, fmt.tprintf("Depth jumped from %v to %v", root, prefix_num)}
		root = prefix_num
	}
	return {}
}

/*
Index of first occurrence of `r` in `line`
*/
@(private)
first_idx :: proc(line: string, r: rune) -> (idx: int, found: bool) {
	for c, idx in line {
		if c == r do return idx, true
	}
	return len(line), false
}

/*
Parses `<key>:<value>` or `<key>@<type>:<value>`.
Spaces are optional between `@` and `:`.

Untyped values are stored as `string`.
An empty kv pair is valid.
On error, `err.line` is 0; the caller fills in the 1-based line.
*/
@(private)
split_kv :: proc(kv: string) -> (key: string, value: Value, err: Error) {
	input := strings.trim_space(kv)
	if len(input) == 0 do return "", "", {}
	colon_idx, found_colon := first_idx(input, ':')
	annot_idx, found_annot := first_idx(input, '@')
	if found_colon && colon_idx < annot_idx do found_annot = false
	if !found_annot {
		key = strings.trim_space(input[:colon_idx])
		value = strings.trim_space(input[colon_idx + 1:]) if found_colon else ""
	} else {
		key = strings.trim_space(input[:annot_idx])
		if len(key) == 0 do return "", "", {.Invalid_Syntax, 0, "Type annotation without key name"}
		annot := strings.trim_space(input[annot_idx + 1:colon_idx])
		if !found_colon {
			switch annot {
			case "string":
				value = ""
			case "int":
				value = 0
			case "float":
				value = f32(0)
			case "bool":
				value = false
			case:
				return key, nil, {
					.Invalid_Type_Annotation,
					0,
					fmt.tprintf("Invalid type annotation: `%v`", annot),
				}
			}
		} else {
			raw_value := strings.trim_space(input[colon_idx + 1:])
			switch annot {
			case "string":
				value = raw_value
			case "int":
				res, ok := strconv.parse_int(raw_value)
				if !ok do return key, nil, {.Failed_Conversion, 0, fmt.tprintf("Failed to convert: `%v` to int", raw_value)}
				value = res
			case "float":
				res, ok := strconv.parse_f32(raw_value)
				if !ok do return key, nil, {.Failed_Conversion, 0, fmt.tprintf("Failed to convert: `%v` to float", raw_value)}
				value = res
			case "bool":
				if raw_value == "true" do value = true
				else if raw_value == "false" do value = false
				else do return key, nil, {.Failed_Conversion, 0, fmt.tprintf("Failed to convert: `%v` to bool", raw_value)}
			case:
				return key, nil, {
					.Invalid_Type_Annotation,
					0,
					fmt.tprintf("Invalid type annotation: `%v`", annot),
				}
			}
		}
	}
	return key, value, {}
}

/*
Parses nodes at `depth` from `lines`.

`end_idx` is the index in `lines` where parsing stopped.
On error, `err.line` is 1-based relative to `lines`.
*/
@(private)
parse_internal :: proc(
	lines: []string,
	depth := 0,
	allocator := context.allocator,
) -> (
	nodes: [dynamic]^Node,
	end_idx: int,
	err: Error,
) {
	nodes = make([dynamic]^Node, allocator)
	idx := 0
	for idx < len(lines) {
		line := lines[idx]
		trimmed := strings.trim_space(line)
		if trimmed == "" {
			idx += 1
			continue
		}
		if trimmed[0] == ';' {
			idx += 1
			continue
		}

		prefix, rest := split_digits_prefix(trimmed)

		prefix_num, ok := strconv.parse_int(prefix)
		if !ok do return nodes, idx, {.Failed_Conversion, idx + 1, fmt.tprintf("Failed to convert: `%v` to int", prefix)}

		if prefix_num == depth {
			key, val, split_err := split_kv(rest)
			if split_err.kind != .None do return nodes, idx, {split_err.kind, idx + 1, split_err.desc}
			n := new(Node, allocator)
			append(&nodes, n)
			n.key = key
			n.value = val
		} else if prefix_num == depth + 1 {
			if len(nodes) == 0 do return nodes, 0, {.Invalid_Depth_Jump, idx + 1, "Child node without a parent"}
			children, end_idx, parse_err := parse_internal(lines[idx:], depth + 1, allocator)

			idx += end_idx
			nodes[len(nodes) - 1].children = children

			if parse_err.kind != .None {
				parse_err.line += idx - end_idx
				return nodes, idx, parse_err
			}
			continue
		} else if prefix_num < depth {
			return nodes, idx, {}
		} else {
			return nodes, idx, {
				.Invalid_Depth_Jump,
				idx + 1,
				fmt.tprintf("Depth jumped from %v to %v", depth, prefix_num),
			}
		}
		idx += 1
	}
	return nodes, idx, {}
}

/*
Parses bnml `lines` into a tree of nodes.

On success, the caller must free the tree with `destroy_tree`.
On error, any partial tree is destroyed and `nodes` is nil.
On error, `err.line` is 1-based.

NOTE:
- Blank lines are skipped
- Lines whose first non-space character is `;` are skipped
- Empty kv pairs are valid
*/
parse :: proc(
	lines: []string,
	allocator := context.allocator,
) -> (
	nodes: [dynamic]^Node,
	err: Error,
) {
	nodes, _, err = parse_internal(lines, 0, allocator)
	if err.kind != .None {
		destroy_tree(nodes, allocator)
		return nil, err
	}
	return nodes, err
}

/*
Frees `node` and all of its children.

Does nothing if `node` is nil.
*/
destroy_node :: proc(node: ^Node, allocator := context.allocator) {
	if node == nil do return

	for child in node.children {
		destroy_node(child, allocator)
	}
	delete(node.children)
	free(node, allocator)
}

/*
Frees every node in `roots` and the `roots` array itself.
*/
destroy_tree :: proc(roots: [dynamic]^Node, allocator := context.allocator) {
	for node in roots {
		destroy_node(node, allocator)
	}
	delete(roots)
}
