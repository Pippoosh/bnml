#include "bnml.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static void usage(void)
{
	fprintf(stderr, "Usage:\n");
	fprintf(stderr, "  bnml_c validate <path>\n");
	fprintf(stderr, "  bnml_c parse <path>\n");
	fprintf(stderr, "  bnml_c find <path> <key>\n");
}

int main(int argc, char **argv)
{
	if (argc < 3) {
		usage();
		return 1;
	}

	const char *cmd = argv[1];
	const char *path = argv[2];

	if (strcmp(cmd, "validate") == 0) {
		BnmlError err = bnml_validate_file(path);
		if (err != BNML_OK) {
			fprintf(stderr, "Error in '%s': %s\n", path, bnml_error_string(err));
			return 1;
		}
		printf("Success: '%s' is valid.\n", path);
		return 0;
	}

	if (strcmp(cmd, "parse") == 0) {
		BnmlTree *tree = NULL;
		BnmlError err = bnml_parse_file(path, &tree);
		if (err != BNML_OK) {
			fprintf(stderr, "Error in '%s': %s\n", path, bnml_error_string(err));
			return 1;
		}
		bnml_print_tree(tree);
		bnml_tree_destroy(tree);
		return 0;
	}

	if (strcmp(cmd, "find") == 0) {
		if (argc < 4) {
			usage();
			return 1;
		}

		BnmlTree *tree = NULL;
		BnmlError err = bnml_parse_file(path, &tree);
		if (err != BNML_OK) {
			fprintf(stderr, "Error in '%s': %s\n", path, bnml_error_string(err));
			return 1;
		}

		size_t n = bnml_find(tree, argv[3], NULL, 0);
		if (n == 0) {
			fprintf(stderr, "No nodes found with key '%s'.\n", argv[3]);
			bnml_tree_destroy(tree);
			return 1;
		}

		BnmlNode **hits = malloc(n * sizeof(*hits));
		if (hits == NULL) {
			fprintf(stderr, "Out of memory.\n");
			bnml_tree_destroy(tree);
			return 1;
		}
		bnml_find(tree, argv[3], hits, n);
		for (size_t i = 0; i < n; i++) {
			bnml_print_node(hits[i]);
		}
		free(hits);
		bnml_tree_destroy(tree);
		return 0;
	}

	fprintf(stderr, "Unknown subcommand: %s\n", cmd);
	usage();
	return 1;
}
