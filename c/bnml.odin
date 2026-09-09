#+private
package bnml_c

import bnml ".."
import "base:runtime"
import "core:c"
import "core:c/libc"
import "core:os"
import "core:strings"
import "core:sync"

Bnml_Node :: struct {
	key :         cstring,
	value :       cstring,
	children :    [^]^Bnml_Node,
	child_count : c.size_t,
}

Bnml_Tree :: struct {
	roots :      [^]^Bnml_Node,
	root_count : c.size_t,
}

Error_C :: enum i32 {
	Ok = 0,
	File_Read_Failed = 1,
	Invalid_Indent_Sequence = 2,
	Malformed_Line = 3,
	Null_Argument = 4,
	Out_Of_Memory = 5,
	Output_Not_Null = 6,
	Argument_Too_Large = 7,
}

#assert(size_of(Error_C) == 4)
#assert(size_of(Error_C) == size_of(i32))
#assert(i32(Error_C.Ok) == 0)
#assert(i32(Error_C.File_Read_Failed) == 1)
#assert(i32(Error_C.Invalid_Indent_Sequence) == 2)
#assert(i32(Error_C.Malformed_Line) == 3)
#assert(i32(Error_C.Null_Argument) == 4)
#assert(i32(Error_C.Out_Of_Memory) == 5)
#assert(i32(Error_C.Output_Not_Null) == 6)
#assert(i32(Error_C.Argument_Too_Large) == 7)

startup_once : sync.Once

// DllMain starts the runtime then calls __entry_point. Keep this empty and
// Windows-DLL-only so static libs do not define main for the C program.
when ODIN_OS == .Windows && ODIN_BUILD_MODE == .Dynamic {
	main :: proc() {}
}

startup_runtime :: proc() {
	// Windows DLLs run _startup_runtime from DllMain. Calling it again
	// would re-run @(init). Unix shared builds do not use .init, so the
	// first C call starts the runtime here.
	when ODIN_OS == .Windows && ODIN_BUILD_MODE == .Dynamic {
		return
	}
	runtime._startup_runtime()
}

c_context :: proc() -> runtime.Context {
	context = runtime.default_context()
	sync.once_do(&startup_once, startup_runtime)
	return runtime.default_context()
}

to_c_error :: proc(err : bnml.Error) -> Error_C {
	switch err {
	case .None:
		return .Ok
	case .File_Read_Failed:
		return .File_Read_Failed
	case .Invalid_Indent_Sequence:
		return .Invalid_Indent_Sequence
	case .Malformed_Line:
		return .Malformed_Line
	case .Out_Of_Memory:
		return .Out_Of_Memory
	}
	return Error_C(-1)
}

os_read_to_c_error :: proc(os_err : os.Error) -> Error_C {
	if os_err == nil {
		return .Ok
	}
	if _, is_alloc := os_err.(runtime.Allocator_Error); is_alloc {
		return .Out_Of_Memory
	}
	return .File_Read_Failed
}

check_out_tree :: proc(out_tree : ^^Bnml_Tree) -> Error_C {
	if out_tree == nil {
		return .Null_Argument
	}
	if out_tree^ != nil {
		return .Output_Not_Null
	}
	return .Ok
}

text_from_buffer :: proc(text : [^]u8, len : c.size_t) -> (s : string, err : Error_C) {
	if len == 0 {
		return "", .Ok
	}
	if text == nil {
		return "", .Null_Argument
	}
	if len > c.size_t(max(int)) {
		return "", .Argument_Too_Large
	}
	return strings.string_from_ptr(text, int(len)), .Ok
}

lines_from_text :: proc(text : string, allocator := context.allocator) -> (lines : [dynamic]string, err : bnml.Error) {
	made, make_err := make([dynamic]string, allocator)
	if make_err != nil {
		return nil, .Out_Of_Memory
	}
	lines = made

	src := text
	for line in strings.split_lines_iterator(&src) {
		if _, append_err := append(&lines, line); append_err != nil {
			delete(lines)
			return nil, .Out_Of_Memory
		}
	}
	bnml.strip(&lines)
	return lines, .None
}

clone_node :: proc(node : ^bnml.Node, allocator := context.allocator) -> (cnode : ^Bnml_Node, err : bnml.Error) {
	made, node_err := new(Bnml_Node, allocator)
	if node_err != nil {
		return nil, .Out_Of_Memory
	}
	cnode = made

	key, key_err := strings.clone_to_cstring(node.key, allocator)
	if key_err != nil {
		free(cnode, allocator)
		return nil, .Out_Of_Memory
	}
	cnode.key = key

	value, value_err := strings.clone_to_cstring(node.value, allocator)
	if value_err != nil {
		delete(cnode.key, allocator)
		free(cnode, allocator)
		return nil, .Out_Of_Memory
	}
	cnode.value = value

	cnode.child_count = c.size_t(len(node.children))
	if cnode.child_count == 0 {
		return cnode, .None
	}

	kids, kids_err := make([]^Bnml_Node, int(cnode.child_count), allocator)
	if kids_err != nil {
		destroy_node(cnode, allocator)
		return nil, .Out_Of_Memory
	}

	for child, i in node.children {
		cloned, clone_err := clone_node(child, allocator)
		if clone_err != .None {
			for j in 0 ..< i {
				destroy_node(kids[j], allocator)
			}
			delete(kids, allocator)
			cnode.children = nil
			cnode.child_count = 0
			destroy_node(cnode, allocator)
			return nil, clone_err
		}
		kids[i] = cloned
	}
	cnode.children = raw_data(kids)
	return cnode, .None
}

clone_tree :: proc(roots : []^bnml.Node, allocator := context.allocator) -> (tree : ^Bnml_Tree, err : bnml.Error) {
	made, tree_err := new(Bnml_Tree, allocator)
	if tree_err != nil {
		return nil, .Out_Of_Memory
	}
	tree = made

	tree.root_count = c.size_t(len(roots))
	if len(roots) == 0 {
		return tree, .None
	}

	arr, arr_err := make([]^Bnml_Node, len(roots), allocator)
	if arr_err != nil {
		free(tree, allocator)
		return nil, .Out_Of_Memory
	}

	for root, i in roots {
		cloned, clone_err := clone_node(root, allocator)
		if clone_err != .None {
			for j in 0 ..< i {
				destroy_node(arr[j], allocator)
			}
			delete(arr, allocator)
			free(tree, allocator)
			return nil, clone_err
		}
		arr[i] = cloned
	}
	tree.roots = raw_data(arr)
	return tree, .None
}

destroy_node :: proc(node : ^Bnml_Node, allocator := context.allocator) {
	if node == nil do return

	if node.child_count > 0 && node.children != nil {
		for i in 0 ..< int(node.child_count) {
			destroy_node(node.children[i], allocator)
		}
		delete(node.children[:int(node.child_count)], allocator)
	}

	delete(node.key, allocator)
	delete(node.value, allocator)
	free(node, allocator)
}

destroy_tree :: proc(tree : ^Bnml_Tree, allocator := context.allocator) {
	if tree == nil do return

	if tree.root_count > 0 && tree.roots != nil {
		for i in 0 ..< int(tree.root_count) {
			destroy_node(tree.roots[i], allocator)
		}
		delete(tree.roots[:int(tree.root_count)], allocator)
	}

	free(tree, allocator)
}

parse_text :: proc(text : string, allocator := context.allocator) -> (tree : ^Bnml_Tree, err : bnml.Error) {
	lines, lines_err := lines_from_text(text, context.temp_allocator)
	if lines_err != .None {
		return nil, lines_err
	}

	roots, parse_err := bnml.parse(lines[:], context.temp_allocator)
	if parse_err != .None {
		return nil, parse_err
	}

	return clone_tree(roots[:], allocator)
}

validate_text :: proc(text : string) -> bnml.Error {
	lines, lines_err := lines_from_text(text, context.temp_allocator)
	if lines_err != .None {
		return lines_err
	}
	return bnml.validate(lines[:])
}

print_c_node :: proc "contextless" (node : ^Bnml_Node, indent := 0) {
	if node == nil do return

	for _ in 0 ..< indent {
		libc.printf("  ")
	}

	value := string(node.value)
	if value != "" {
		libc.printf("%s: %s\n", node.key, node.value)
	} else {
		libc.printf("%s\n", node.key)
	}

	if node.children == nil do return
	for i in 0 ..< int(node.child_count) {
		print_c_node(node.children[i], indent + 1)
	}
}

collect_find :: proc "contextless" (node : ^Bnml_Node, key : string, out : [^]^Bnml_Node, cap : c.size_t, count : ^c.size_t) {
	if node == nil do return

	if string(node.key) == key {
		if out != nil && count^ < cap {
			out[count^] = node
		}
		count^ += 1
	}

	if node.children == nil do return
	for i in 0 ..< int(node.child_count) {
		collect_find(node.children[i], key, out, cap, count)
	}
}

parse_into :: proc(text : string, out_tree : ^^Bnml_Tree) -> Error_C {
	tree, err := parse_text(text)
	if err != .None {
		return to_c_error(err)
	}
	out_tree^ = tree
	return .Ok
}

@(export, link_name = "bnml_parse_file")
bnml_parse_file :: proc "c" (path : cstring, out_tree : ^^Bnml_Tree) -> Error_C {
	context = c_context()
	runtime.DEFAULT_TEMP_ALLOCATOR_TEMP_GUARD()
	if out_err := check_out_tree(out_tree); out_err != .Ok {
		return out_err
	}
	if path == nil {
		return .Null_Argument
	}

	data, os_err := os.read_entire_file(string(path), context.temp_allocator)
	if os_err != nil {
		return os_read_to_c_error(os_err)
	}
	return parse_into(string(data), out_tree)
}

@(export, link_name = "bnml_parse_string")
bnml_parse_string :: proc "c" (text : cstring, out_tree : ^^Bnml_Tree) -> Error_C {
	context = c_context()
	runtime.DEFAULT_TEMP_ALLOCATOR_TEMP_GUARD()
	if out_err := check_out_tree(out_tree); out_err != .Ok {
		return out_err
	}
	if text == nil {
		return .Null_Argument
	}
	return parse_into(string(text), out_tree)
}

@(export, link_name = "bnml_parse_buffer")
bnml_parse_buffer :: proc "c" (text : [^]u8, len : c.size_t, out_tree : ^^Bnml_Tree) -> Error_C {
	context = c_context()
	runtime.DEFAULT_TEMP_ALLOCATOR_TEMP_GUARD()
	if out_err := check_out_tree(out_tree); out_err != .Ok {
		return out_err
	}
	s, buf_err := text_from_buffer(text, len)
	if buf_err != .Ok {
		return buf_err
	}
	return parse_into(s, out_tree)
}

@(export, link_name = "bnml_validate_file")
bnml_validate_file :: proc "c" (path : cstring) -> Error_C {
	context = c_context()
	runtime.DEFAULT_TEMP_ALLOCATOR_TEMP_GUARD()
	if path == nil {
		return .Null_Argument
	}

	data, os_err := os.read_entire_file(string(path), context.temp_allocator)
	if os_err != nil {
		return os_read_to_c_error(os_err)
	}
	return to_c_error(validate_text(string(data)))
}

@(export, link_name = "bnml_validate_string")
bnml_validate_string :: proc "c" (text : cstring) -> Error_C {
	context = c_context()
	runtime.DEFAULT_TEMP_ALLOCATOR_TEMP_GUARD()
	if text == nil {
		return .Null_Argument
	}
	return to_c_error(validate_text(string(text)))
}

@(export, link_name = "bnml_validate_buffer")
bnml_validate_buffer :: proc "c" (text : [^]u8, len : c.size_t) -> Error_C {
	context = c_context()
	runtime.DEFAULT_TEMP_ALLOCATOR_TEMP_GUARD()
	s, buf_err := text_from_buffer(text, len)
	if buf_err != .Ok {
		return buf_err
	}
	return to_c_error(validate_text(s))
}

@(export, link_name = "bnml_tree_destroy")
bnml_tree_destroy :: proc "c" (tree : ^Bnml_Tree) {
	if tree == nil do return
	context = c_context()
	destroy_tree(tree)
}

@(export, link_name = "bnml_tree_root_count")
bnml_tree_root_count :: proc "c" (tree : ^Bnml_Tree) -> c.size_t {
	if tree == nil do return 0
	return tree.root_count
}

@(export, link_name = "bnml_tree_root")
bnml_tree_root :: proc "c" (tree : ^Bnml_Tree, index : c.size_t) -> ^Bnml_Node {
	if tree == nil || tree.roots == nil || index >= tree.root_count {
		return nil
	}
	return tree.roots[index]
}

@(export, link_name = "bnml_node_key")
bnml_node_key :: proc "c" (node : ^Bnml_Node) -> cstring {
	if node == nil do return nil
	return node.key
}

@(export, link_name = "bnml_node_value")
bnml_node_value :: proc "c" (node : ^Bnml_Node) -> cstring {
	if node == nil do return nil
	return node.value
}

@(export, link_name = "bnml_node_child_count")
bnml_node_child_count :: proc "c" (node : ^Bnml_Node) -> c.size_t {
	if node == nil do return 0
	return node.child_count
}

@(export, link_name = "bnml_node_child")
bnml_node_child :: proc "c" (node : ^Bnml_Node, index : c.size_t) -> ^Bnml_Node {
	if node == nil || node.children == nil || index >= node.child_count {
		return nil
	}
	return node.children[index]
}

@(export, link_name = "bnml_print_tree")
bnml_print_tree :: proc "c" (tree : ^Bnml_Tree) {
	if tree == nil || tree.roots == nil do return
	for i in 0 ..< int(tree.root_count) {
		print_c_node(tree.roots[i], 0)
	}
}

@(export, link_name = "bnml_print_node")
bnml_print_node :: proc "c" (node : ^Bnml_Node) {
	print_c_node(node, 0)
}

@(export, link_name = "bnml_find")
bnml_find :: proc "c" (tree : ^Bnml_Tree, key : cstring, out : [^]^Bnml_Node, cap : c.size_t) -> c.size_t {
	if tree == nil || key == nil || tree.roots == nil {
		return 0
	}

	count : c.size_t = 0
	target := string(key)
	for i in 0 ..< int(tree.root_count) {
		collect_find(tree.roots[i], target, out, cap, &count)
	}
	return count
}

@(export, link_name = "bnml_error_string")
bnml_error_string :: proc "c" (err : Error_C) -> cstring {
	switch err {
	case .Ok:
		return "OK"
	case .File_Read_Failed:
		return "failed to read file"
	case .Invalid_Indent_Sequence:
		return "invalid indent sequence"
	case .Malformed_Line:
		return "malformed line"
	case .Null_Argument:
		return "null argument"
	case .Out_Of_Memory:
		return "out of memory"
	case .Output_Not_Null:
		return "output tree is not null"
	case .Argument_Too_Large:
		return "argument too large"
	}
	return "unknown error"
}
