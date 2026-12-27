package bnml_tests

import bnml ".."
import "core:os"
import "core:strings"
import "core:testing"

lines_from :: proc(src: string) -> [dynamic]string {
	lines: [dynamic]string
	file_str := src
	for line in strings.split_lines_iterator(&file_str) {
		append(&lines, line)
	}
	return lines
}

expect_ok :: proc(t: ^testing.T, err: bnml.Error, name: string) -> bool {
	return testing.expectf(
		t,
		err.kind == .None,
		"%s: unexpected error %v line %d: %s",
		name,
		err.kind,
		err.line,
		err.desc,
	)
}

expect_err :: proc(
	t: ^testing.T,
	err: bnml.Error,
	kind: bnml.Error_Kind,
	line: int,
	name: string,
) {
	testing.expectf(
		t,
		err.kind == kind,
		"%s: got %v, want %v (%s)",
		name,
		err.kind,
		kind,
		err.desc,
	)
	testing.expectf(t, err.line == line, "%s: got line %d, want %d", name, err.line, line)
}

expect_key :: proc(t: ^testing.T, node: ^bnml.Node, key: string, children: int) -> bool {
	if !testing.expect(t, node != nil, "expected a node") {
		return false
	}
	ok := testing.expect_value(t, node.key, key)
	ok &= testing.expect_value(t, len(node.children), children)
	return ok
}

expect_string :: proc(t: ^testing.T, node: ^bnml.Node, key, value: string, children: int) -> bool {
	if !expect_key(t, node, key, children) {
		return false
	}
	got, ok := node.value.(string)
	if !testing.expectf(t, ok, "%s: value is not a string", key) {
		return false
	}
	return testing.expect_value(t, got, value)
}

expect_int :: proc(
	t: ^testing.T,
	node: ^bnml.Node,
	key: string,
	value: int,
	children: int,
) -> bool {
	if !expect_key(t, node, key, children) {
		return false
	}
	got, ok := node.value.(int)
	if !testing.expectf(t, ok, "%s: value is not an int", key) {
		return false
	}
	return testing.expect_value(t, got, value)
}

expect_float :: proc(
	t: ^testing.T,
	node: ^bnml.Node,
	key: string,
	value: f32,
	children: int,
) -> bool {
	if !expect_key(t, node, key, children) {
		return false
	}
	got, ok := node.value.(f32)
	if !testing.expectf(t, ok, "%s: value is not a float", key) {
		return false
	}
	return testing.expect_value(t, got, value)
}

expect_bool :: proc(
	t: ^testing.T,
	node: ^bnml.Node,
	key: string,
	value: bool,
	children: int,
) -> bool {
	if !expect_key(t, node, key, children) {
		return false
	}
	got, ok := node.value.(bool)
	if !testing.expectf(t, ok, "%s: value is not a bool", key) {
		return false
	}
	return testing.expect_value(t, got, value)
}

@(test)
validate_depths_accepts_valid_trees :: proc(t: ^testing.T) {
	cases := []struct {
		name:  string,
		lines: []string,
	} {
		{"empty", {}},
		{"blank lines", {"", "   ", "\t"}},
		{"comments", {"; comment", "  ; indented"}},
		{"single root", {"0 a"}},
		{"multiple roots", {"0 a", "0 b"}},
		{"nested", {"0 a", "1 b", "2 c", "1 d", "0 e"}},
		{"spaces around prefix", {"  0 a", "\t1 b"}},
		{"typed line", {"0 age@int: 10"}},
		{"bad type still validates", {"0 n@nope: 1"}},
	}

	for c in cases {
		err := bnml.validate_depths(c.lines)
		expect_ok(t, err, c.name)
	}
}

@(test)
validate_depths_rejects_bad_prefixes_and_jumps :: proc(t: ^testing.T) {
	cases := []struct {
		name:  string,
		lines: []string,
		kind:  bnml.Error_Kind,
		line:  int,
	} {
		{"missing prefix", {"name: ada"}, .Failed_Conversion, 1},
		{"later missing prefix", {"0 a", "missing"}, .Failed_Conversion, 2},
		{"first line not zero", {"1 a"}, .Invalid_Depth_Jump, 1},
		{"jump from 0 to 2", {"0 a", "2 b"}, .Invalid_Depth_Jump, 2},
		{"jump after a child", {"0 a", "1 b", "3 c"}, .Invalid_Depth_Jump, 3},
		{"jump after blanks and comments", {"; hi", "", "0 a", "2 b"}, .Invalid_Depth_Jump, 4},
	}

	for c in cases {
		err := bnml.validate_depths(c.lines)
		expect_err(t, err, c.kind, c.line, c.name)
	}
}

@(test)
parse_empty_and_comments :: proc(t: ^testing.T) {
	lines := lines_from("; header\n\n  ; indented\n")
	defer delete(lines)

	nodes, err := bnml.parse(lines[:])
	defer bnml.destroy_tree(nodes)
	if !expect_ok(t, err, "comments only") {
		return
	}
	testing.expect_value(t, len(nodes), 0)
}

@(test)
parse_nested_tree_with_types :: proc(t: ^testing.T) {
	lines := lines_from(
		`; This is an example of BNML

0 cat: Pippin
1 age@int: 10
1 weight@float: 4.5
1 indoor@bool: true
1 nick@string: Pip
`,
	)
	defer delete(lines)

	nodes, err := bnml.parse(lines[:])
	defer bnml.destroy_tree(nodes)
	if !expect_ok(t, err, "typed tree") {
		return
	}
	if !testing.expect_value(t, len(nodes), 1) {
		return
	}

	cat := nodes[0]
	if !expect_string(t, cat, "cat", "Pippin", 4) {
		return
	}
	expect_int(t, cat.children[0], "age", 10, 0)
	expect_float(t, cat.children[1], "weight", 4.5, 0)
	expect_bool(t, cat.children[2], "indoor", true, 0)
	expect_string(t, cat.children[3], "nick", "Pip", 0)
}

@(test)
parse_siblings_after_deeper_block_and_multiple_roots :: proc(t: ^testing.T) {
	nodes, err := bnml.parse({"0 a", "1 b", "2 c", "1 d", "0 e", "1 f: x"})
	defer bnml.destroy_tree(nodes)
	if !expect_ok(t, err, "siblings and roots") {
		return
	}
	if !testing.expect_value(t, len(nodes), 2) {
		return
	}
	if !expect_string(t, nodes[0], "a", "", 2) {
		return
	}
	expect_string(t, nodes[0].children[0], "b", "", 1)
	expect_string(t, nodes[0].children[0].children[0], "c", "", 0)
	expect_string(t, nodes[0].children[1], "d", "", 0)
	if !expect_string(t, nodes[1], "e", "", 1) {
		return
	}
	expect_string(t, nodes[1].children[0], "f", "x", 0)
}

@(test)
parse_trims_and_allows_empty_pairs :: proc(t: ^testing.T) {
	cases := []struct {
		name:  string,
		line:  string,
		key:   string,
		value: string,
	} {
		{"spaces around sections", "0  name  :  Ada  ", "name", "Ada"},
		{"spaces around type", "0 age @ int : 10", "age", ""},
		{"key only", "0 person", "person", ""},
		{"empty value after colon", "0 name:", "name", ""},
		{"empty kv", "0", "", ""},
		{"colon in value", "0 note: see section 3: extras", "note", "see section 3: extras"},
		{"at sign after colon is value", "0 mail: a@b", "mail", "a@b"},
		{"semicolon in value", "0 note: a; b", "note", "a; b"},
	}

	for c in cases {
		nodes, err := bnml.parse({c.line})
		if !expect_ok(t, err, c.name) {
			bnml.destroy_tree(nodes)
			continue
		}
		if testing.expectf(t, len(nodes) == 1, "%s: want one root", c.name) {
			if c.line == "0 age @ int : 10" {
				expect_int(t, nodes[0], "age", 10, 0)
			} else {
				expect_string(t, nodes[0], c.key, c.value, 0)
			}
		}
		bnml.destroy_tree(nodes)
	}
}

@(test)
parse_typed_defaults_without_colon :: proc(t: ^testing.T) {
	nodes, err := bnml.parse({"0 s@string", "0 i@int", "0 f@float", "0 b@bool"})
	defer bnml.destroy_tree(nodes)
	if !expect_ok(t, err, "typed defaults") {
		return
	}
	if !testing.expect_value(t, len(nodes), 4) {
		return
	}
	expect_string(t, nodes[0], "s", "", 0)
	expect_int(t, nodes[1], "i", 0, 0)
	expect_float(t, nodes[2], "f", 0, 0)
	expect_bool(t, nodes[3], "b", false, 0)
}

@(test)
parse_rejects_invalid_input :: proc(t: ^testing.T) {
	cases := []struct {
		name:  string,
		lines: []string,
		kind:  bnml.Error_Kind,
		line:  int,
	} {
		{"missing prefix", {"name: ada"}, .Failed_Conversion, 1},
		{"depth jump", {"0 a", "2 b"}, .Invalid_Depth_Jump, 2},
		{"orphan child", {"1 a"}, .Invalid_Depth_Jump, 1},
		{"unknown type", {"0 n@nope: 1"}, .Invalid_Type_Annotation, 1},
		{"annotation without key", {"0@int: 1"}, .Invalid_Syntax, 1},
		{"bad int", {"0 n@int: nope"}, .Failed_Conversion, 1},
		{"bad float", {"0 n@float: nope"}, .Failed_Conversion, 1},
		{"bad bool", {"0 n@bool: nope"}, .Failed_Conversion, 1},
		{"nested conversion", {"0 root", "1 child@int: nope"}, .Failed_Conversion, 2},
		{
			"grandchild conversion",
			{"; c", "0 root", "1 child", "2 grand@int: nope"},
			.Failed_Conversion,
			4,
		},
		{"nested depth jump", {"0 root", "1 child", "3 grand"}, .Invalid_Depth_Jump, 3},
	}

	for c in cases {
		nodes, err := bnml.parse(c.lines)
		expect_err(t, err, c.kind, c.line, c.name)
		testing.expectf(t, nodes == nil, "%s: expected nil tree on error", c.name)
		bnml.destroy_tree(nodes)
	}
}

@(test)
read_lines_loads_file :: proc(t: ^testing.T) {
	path := "tests/tmp_read_lines.bnml"
	src := "0 cat: Pippin\n1 age@int: 10\n"
	write_err := os.write_entire_file(path, transmute([]byte)src)
	if !testing.expect(t, write_err == nil, "failed to write temp file") {
		return
	}
	defer os.remove(path)

	lines, file_data, err := bnml.read_lines(path)
	defer {
		delete(lines)
		delete(file_data)
	}
	if !testing.expect(t, err == nil, "read_lines failed") {
		return
	}
	if !testing.expect_value(t, len(lines), 2) {
		return
	}
	testing.expect_value(t, lines[0], "0 cat: Pippin")
	testing.expect_value(t, lines[1], "1 age@int: 10")

	nodes, parse_err := bnml.parse(lines[:])
	defer bnml.destroy_tree(nodes)
	if !expect_ok(t, parse_err, "parse read_lines output") {
		return
	}
	if testing.expect_value(t, len(nodes), 1) {
		expect_string(t, nodes[0], "cat", "Pippin", 1)
		expect_int(t, nodes[0].children[0], "age", 10, 0)
	}
}

@(test)
read_lines_missing_file :: proc(t: ^testing.T) {
	lines, file_data, err := bnml.read_lines("tests/does-not-exist.bnml")
	defer {
		delete(lines)
		delete(file_data)
	}
	testing.expect(t, err != nil, "expected a file error")
}

@(test)
destroy_node_nil_is_noop :: proc(t: ^testing.T) {
	bnml.destroy_node(nil)
}
