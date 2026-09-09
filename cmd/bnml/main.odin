package main

import bnml "../.."
import "core:fmt"
import "core:os"

main :: proc() {
	args := os.args
	if len(args) < 3 {
		fmt.println("Usage:")
		fmt.println("  bnml validate <path>")
		fmt.println("  bnml parse <path>")
		fmt.println("  bnml find <path> <key>")
		os.exit(1)
	}

	flag := args[1]
	filepath := args[2]

	lines, data, err := bnml.read_lines(filepath)
	if err != .None {
		fmt.printf("Error reading file '%s': %v\n", filepath, err)
		os.exit(1)
	}
	defer delete(data)
	defer delete(lines)

	bnml.strip(&lines)

	switch flag {
	case "validate": if parse_err := bnml.validate(lines[:]); parse_err != .None {
				fmt.printf("Error in '%s': %v\n", filepath, parse_err)
				os.exit(1)
			} else {
				fmt.printf("Success: '%s' is valid.\n", filepath)
			}

	case "parse":
		roots, parse_err := bnml.parse(lines[:])
		if parse_err != .None {
			fmt.printf("Error in '%s': %v\n", filepath, parse_err)
			os.exit(1)
		}
		defer bnml.destroy_tree(&roots)
		bnml.print_tree(roots[:])

	case "find":
		if len(args) < 4 {
			fmt.println("Usage:")
			fmt.println("  bnml find <path> <key>")
			os.exit(1)
		}

		roots, parse_err := bnml.parse(lines[:])
		if parse_err != .None {
			fmt.printf("Error in '%s': %v\n", filepath, parse_err)
			os.exit(1)
		}
		defer bnml.destroy_tree(&roots)

		results, find_err := bnml.find_nodes(roots[:], args[3])
		if find_err != .None {
			fmt.printf("Error in '%s': %v\n", filepath, find_err)
			os.exit(1)
		}
		defer delete(results)

		if len(results) == 0 {
			fmt.printf("No nodes found with key '%s'.\n", args[3])
			os.exit(1)
		}

		for node in results {
			bnml.print_node(node)
		}

	case:
		fmt.printf("Unknown subcommand: %s\n", flag)
		fmt.println("Use validate, parse or find")
		os.exit(1)
	}
}
