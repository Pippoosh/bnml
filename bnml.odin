package bnml

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:unicode"

Error :: enum {
	None = 0,
	File_Read_Failed,
	Invalid_Indent_Sequence,
	Malformed_Line,
}

Node :: struct {
	key :      string,
	value :    string,
	children : [dynamic]^Node,
}

read_lines :: proc(
	path : string,
	allocator := context.allocator,
) -> (
	lines : [dynamic]string,
	file_data : []byte,
	err : Error,
) {
	file, read_err := os.read_entire_file(path, allocator)
	if read_err != nil {
		return nil, nil, .File_Read_Failed
	}

	lines = make([dynamic]string, allocator)

	file_str := string(file)
	for line in strings.split_lines_iterator(&file_str) {
		append(&lines, line)
	}

	return lines, file, .None
}

strip :: proc(lines : ^[dynamic]string) {
	write_idx := 0
	for line in lines^ {
		trimmed := strings.trim_space(line)
		if trimmed == "" || strings.has_prefix(trimmed, ";") {
			continue
		}
		lines[write_idx] = trimmed
		write_idx += 1
	}
	resize(lines, write_idx)
}

split_digits_prefix :: proc(line : string) -> (prefix : string, rest : string) {
	split_idx := len(line)
	for r, idx in line {
		if !unicode.is_digit(r) {
			split_idx = idx
			break
		}
	}
	return line[:split_idx], strings.trim_left_space(line[split_idx:])
}

split_at_colon :: proc(s : string) -> (left : string, right : string, ok : bool) {
	for idx := 0; idx < len(s); idx += 1 {
		if s[idx] == ':' {
			bs_count := 0
			check_idx := idx - 1
			for check_idx >= 0 && s[check_idx] == '\\' {
				bs_count += 1
				check_idx -= 1
			}

			if bs_count % 2 == 0 {
				return strings.trim_space(s[:idx]), strings.trim_space(s[idx + 1:]), true
			}
		}
	}
	return strings.trim_space(s), "", false
}

validate :: proc(lines : []string) -> Error {
	last := -1
	for line in lines {
		prefix, _ := split_digits_prefix(line)
		if prefix == "" {
			return .Malformed_Line
		}
		prefix_num, ok := strconv.parse_int(prefix)
		if !ok {
			return .Malformed_Line
		}
		if prefix_num > last + 1 {
			return .Invalid_Indent_Sequence
		}
		last = prefix_num
	}
	return .None
}

unescape :: proc(line : string, allocator := context.allocator) -> string {
	sb : strings.Builder
	strings.builder_init(&sb, allocator)

	escaped := false
	for r in line {
		if escaped {
			strings.write_rune(&sb, r)
			escaped = false
		} else if r == '\\' {
			escaped = true
		} else {
			strings.write_rune(&sb, r)
		}
	}
	return strings.to_string(sb)
}

parse_unchecked :: proc(
	lines : []string,
	allocator := context.allocator,
) -> (
	roots : [dynamic]^Node,
	err : Error,
) {
	roots = make([dynamic]^Node, allocator)
	stack := make([dynamic]^Node, context.temp_allocator)

	for line in lines {
		prefix, rest := split_digits_prefix(line)
		depth, _ := strconv.parse_int(prefix)
		key, val, _ := split_at_colon(rest)

		node := new(Node, allocator)
		node.key = unescape(key, allocator)
		node.value = strings.clone(val, allocator)
		node.children = make([dynamic]^Node, allocator)

		if depth == 0 {
			append(&roots, node)
		} else {
			if depth - 1 >= len(stack) {
				return nil, .Invalid_Indent_Sequence
			}
			append(&stack[depth - 1].children, node)
		}

		resize(&stack, depth + 1)
		stack[depth] = node
	}

	return roots, .None
}

parse :: proc(
	lines : []string,
	allocator := context.allocator,
) -> (
	roots : [dynamic]^Node,
	err : Error,
) {
	if err := validate(lines); err != .None {
		return nil, err
	}

	return parse_unchecked(lines, allocator)
}

print_node :: proc(node : ^Node, indent := 0) {
	if node == nil do return

	for _ in 0 ..< indent {
		fmt.print("  ")
	}

	if node.value != "" {
		fmt.printf("%s: %s\n", node.key, node.value)
	} else {
		fmt.printf("%s\n", node.key)
	}

	for child in node.children {
		print_node(child, indent + 1)
	}
}

print_tree :: proc(roots : []^Node) {
	for root in roots {
		print_node(root, 0)
	}
}

destroy_node :: proc(node : ^Node, allocator := context.allocator) {
	if node == nil do return
	for child in node.children {
		destroy_node(child, allocator)
	}
	delete(node.children)

	delete(node.key, allocator)
	delete(node.value, allocator)

	free(node, allocator)
}

destroy_tree :: proc(roots : ^[dynamic]^Node, allocator := context.allocator) {
	for root in roots {
		destroy_node(root, allocator)
	}
	delete(roots^)
}

_traverse :: proc(node : ^Node, target_key : string, results : ^[dynamic]^Node) {
	if node == nil do return

	if node.key == target_key {
		append(results, node)
	}

	for child in node.children {
		_traverse(child, target_key, results)
	}
}

find_nodes :: proc(
	roots : []^Node,
	target_key : string,
	allocator := context.allocator,
) -> [dynamic]^Node {
	results := make([dynamic]^Node, allocator)
	for root in roots {
		_traverse(root, target_key, &results)
	}
	return results
}
