// odin test tests
package bnml_tests

import bnml ".."
import "core:testing"

make_lines :: proc(items : []string) -> [dynamic]string {
	lines : [dynamic]string
	for item in items {
		append(&lines, item)
	}
	return lines
}

expect_node :: proc(t : ^testing.T, node : ^bnml.Node, key, value : string, children : int) -> bool {
	if !testing.expect(t, node != nil, "expected a node") {
		return false
	}
	ok := testing.expect_value(t, node.key, key)
	ok &= testing.expect_value(t, node.value, value)
	ok &= testing.expect_value(t, len(node.children), children)
	return ok
}

@(test)
strip_drops_blanks_and_whole_line_comments :: proc(t : ^testing.T) {
	lines := make_lines({
		"0 person",
		"",
		"   ",
		"; comment",
		"  ; indented comment",
		"1 name: Ada",
		"0 note: a; b",
	})
	defer delete(lines)

	bnml.strip(&lines)

	testing.expect_value(t, len(lines), 3)
	testing.expect_value(t, lines[0], "0 person")
	testing.expect_value(t, lines[1], "1 name: Ada")
	testing.expect_value(t, lines[2], "0 note: a; b")
}

@(test)
strip_trims_surrounding_space :: proc(t : ^testing.T) {
	lines := make_lines({"  0 person  ", "\t1 name: Ada\t"})
	defer delete(lines)

	bnml.strip(&lines)

	testing.expect_value(t, len(lines), 2)
	testing.expect_value(t, lines[0], "0 person")
	testing.expect_value(t, lines[1], "1 name: Ada")
}

@(test)
validate_indent_rules :: proc(t : ^testing.T) {
	cases := []struct {
		name  : string,
		lines : []string,
		err   : bnml.Error,
	}{
		{"empty", {}, .None},
		{"single root", {"0 a"}, .None},
		{"multiple roots", {"0 a", "0 b"}, .None},
		{"stay at depth", {"0 a", "1 b", "1 c"}, .None},
		{"down by more than one", {"0 a", "1 b", "2 c", "3 d", "1 e"}, .None},
		{"deep then new root", {"0 a", "1 b", "2 c", "0 d"}, .None},
		{"first line not zero", {"1 a"}, .Invalid_Indent_Sequence},
		{"jump from 0 to 2", {"0 a", "2 b"}, .Invalid_Indent_Sequence},
		{"jump after a child", {"0 a", "1 b", "3 c"}, .Invalid_Indent_Sequence},
		{"no digit prefix", {"no prefix"}, .Malformed_Line},
		{"later line without prefix", {"0 a", "missing"}, .Malformed_Line},
		{"blank without strip", {""}, .Malformed_Line},
		{"comment without strip", {"; comment"}, .Malformed_Line},
	}

	for c in cases {
		got := bnml.validate(c.lines)
		testing.expectf(t, got == c.err, "%s: got %v, want %v", c.name, got, c.err)
	}
}

@(test)
parse_nested_tree :: proc(t : ^testing.T) {
	roots, err := bnml.parse({
		"0 person",
		"1 name: Ada",
		"1 address",
		"2 city: London",
		"2 note: see section 3: extras",
	})
	testing.expect_value(t, err, bnml.Error.None)
	defer bnml.destroy_tree(&roots)

	if !testing.expect_value(t, len(roots), 1) {
		return
	}
	person := roots[0]
	if !expect_node(t, person, "person", "", 2) {
		return
	}
	expect_node(t, person.children[0], "name", "Ada", 0)

	address := person.children[1]
	if !expect_node(t, address, "address", "", 2) {
		return
	}
	expect_node(t, address.children[0], "city", "London", 0)
	expect_node(t, address.children[1], "note", "see section 3: extras", 0)
}

@(test)
parse_siblings_after_deeper_block_and_multiple_roots :: proc(t : ^testing.T) {
	roots, err := bnml.parse({
		"0 a",
		"1 b",
		"2 c",
		"1 d",
		"0 e",
		"1 f: x",
	})
	testing.expect_value(t, err, bnml.Error.None)
	defer bnml.destroy_tree(&roots)

	if !testing.expect_value(t, len(roots), 2) {
		return
	}
	if !expect_node(t, roots[0], "a", "", 2) {
		return
	}
	expect_node(t, roots[0].children[0], "b", "", 1)
	expect_node(t, roots[0].children[0].children[0], "c", "", 0)
	expect_node(t, roots[0].children[1], "d", "", 0)
	if !expect_node(t, roots[1], "e", "", 1) {
		return
	}
	expect_node(t, roots[1].children[0], "f", "x", 0)
}

@(test)
parse_trims_key_and_value :: proc(t : ^testing.T) {
	roots, err := bnml.parse({"0  name  :  Ada  "})
	testing.expect_value(t, err, bnml.Error.None)
	defer bnml.destroy_tree(&roots)

	if testing.expect_value(t, len(roots), 1) {
		expect_node(t, roots[0], "name", "Ada", 0)
	}
}

@(test)
parse_key_unescape :: proc(t : ^testing.T) {
	cases := []struct {
		name  : string,
		line  : string,
		key   : string,
		value : string,
	}{
		{"escaped colon in key", `0 colon\:name: v`, "colon:name", "v"},
		{"backslash in key", `0 a\\b`, `a\b`, ""},
		{"backslash-n is n", `0 a\nb`, "anb", ""},
		{"trailing backslash dropped", `0 foo\`, "foo", ""},
		{"key only", "0 person", "person", ""},
		{"empty value after colon", "0 name:", "name", ""},
	}

	for c in cases {
		roots, err := bnml.parse({c.line})
		if !testing.expectf(t, err == .None, "%s: parse: %v", c.name, err) {
			continue
		}
		if testing.expectf(t, len(roots) == 1, "%s: want one root", c.name) {
			testing.expectf(t, roots[0].key == c.key, "%s: key got %q want %q", c.name, roots[0].key, c.key)
			testing.expectf(t, roots[0].value == c.value, "%s: value got %q want %q", c.name, roots[0].value, c.value)
		}
		bnml.destroy_tree(&roots)
	}
}

@(test)
parse_value_is_not_unescaped :: proc(t : ^testing.T) {
	roots, err := bnml.parse({`0 k: a\:b\\c`})
	testing.expect_value(t, err, bnml.Error.None)
	defer bnml.destroy_tree(&roots)

	if testing.expect_value(t, len(roots), 1) {
		expect_node(t, roots[0], "k", `a\:b\\c`, 0)
	}
}

@(test)
parse_rejects_invalid_input :: proc(t : ^testing.T) {
	roots, err := bnml.parse({"0 a", "2 b"})
	testing.expect_value(t, err, bnml.Error.Invalid_Indent_Sequence)
	testing.expect_value(t, len(roots), 0)
	bnml.destroy_tree(&roots)

	roots, err = bnml.parse({"not-a-line"})
	testing.expect_value(t, err, bnml.Error.Malformed_Line)
	testing.expect_value(t, len(roots), 0)
	bnml.destroy_tree(&roots)
}

@(test)
parse_unchecked_no_prefix_is_depth_zero :: proc(t : ^testing.T) {
	roots, err := bnml.parse_unchecked({"person", "1 name: Ada"})
	testing.expect_value(t, err, bnml.Error.None)
	defer bnml.destroy_tree(&roots)

	if !testing.expect_value(t, len(roots), 1) {
		return
	}
	if !expect_node(t, roots[0], "person", "", 1) {
		return
	}
	expect_node(t, roots[0].children[0], "name", "Ada", 0)
}

@(test)
parse_unchecked_still_rejects_indent_jumps :: proc(t : ^testing.T) {
	roots, err := bnml.parse_unchecked({"0 a", "2 b"})
	testing.expect_value(t, err, bnml.Error.Invalid_Indent_Sequence)
	testing.expect_value(t, len(roots), 0)
	bnml.destroy_tree(&roots)
}

@(test)
find_nodes_exact_key :: proc(t : ^testing.T) {
	roots, err := bnml.parse({
		"0 a",
		"1 name: x",
		"1 nested",
		"2 name: z",
		"0 b",
		"1 name: y",
		"1 names: no",
		"1 other: name",
	})
	testing.expect_value(t, err, bnml.Error.None)
	defer bnml.destroy_tree(&roots)

	hits, find_err := bnml.find_nodes(roots[:], "name")
	testing.expect_value(t, find_err, bnml.Error.None)
	defer delete(hits)
	if testing.expect_value(t, len(hits), 3) {
		testing.expect_value(t, hits[0].value, "x")
		testing.expect_value(t, hits[1].value, "z")
		testing.expect_value(t, hits[2].value, "y")
		testing.expect(t, hits[0] == roots[0].children[0])
		testing.expect(t, hits[1] == roots[0].children[1].children[0])
		testing.expect(t, hits[2] == roots[1].children[0])
	}

	none, none_err := bnml.find_nodes(roots[:], "missing")
	testing.expect_value(t, none_err, bnml.Error.None)
	defer delete(none)
	testing.expect_value(t, len(none), 0)
}
