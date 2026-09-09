#include "bnml.h"

#include <stdint.h>
#include <stdio.h>
#include <string.h>

#if defined(_WIN32)
#include <fcntl.h>
#include <io.h>
#ifndef STDOUT_FILENO
#define STDOUT_FILENO 1
#endif
#define bnml_dup _dup
#define bnml_dup2 _dup2
#define bnml_close _close
#define bnml_open _open
#define BNML_DEVNULL "NUL"
#define BNML_OPEN_FLAGS (_O_WRONLY | _O_BINARY)
#else
#include <fcntl.h>
#include <unistd.h>
#define bnml_dup dup
#define bnml_dup2 dup2
#define bnml_close close
#define bnml_open open
#define BNML_DEVNULL "/dev/null"
#define BNML_OPEN_FLAGS O_WRONLY
#endif

static int failures;

static void expect(int cond, const char *msg)
{
	if (!cond) {
		fprintf(stderr, "FAIL: %s\n", msg);
		failures++;
	}
}

static void expect_err(BnmlError got, BnmlError want, const char *msg)
{
	if (got != want) {
		fprintf(stderr, "FAIL: %s: got %s (%d), want %s (%d)\n", msg,
			bnml_error_string(got), (int)got, bnml_error_string(want),
			(int)want);
		failures++;
	}
}

static int silence_stdout(void)
{
	int saved;

	fflush(stdout);
	saved = bnml_dup(STDOUT_FILENO);
	if (saved < 0) {
		return -1;
	}
	{
		int devnull = bnml_open(BNML_DEVNULL, BNML_OPEN_FLAGS);
		if (devnull < 0) {
			bnml_close(saved);
			return -1;
		}
		bnml_dup2(devnull, STDOUT_FILENO);
		bnml_close(devnull);
	}
	return saved;
}

static void restore_stdout(int saved)
{
	if (saved < 0) {
		return;
	}
	fflush(stdout);
	bnml_dup2(saved, STDOUT_FILENO);
	bnml_close(saved);
}

int main(void)
{
	const char *ok = "0 person\n"
			 "1 name: Ada\n"
			 "1 address\n"
			 "2 city: London\n"
			 "2 note: see section 3: extras\n";
	const char *bad = "0 person\n2 city: London\n";
	const char *comments_only = "; just a comment\n\n";

	bnml_tree_destroy(NULL);

	expect_err(bnml_parse_file(NULL, NULL), BNML_NULL_ARGUMENT, "parse_file both null");
	expect_err(bnml_parse_string(NULL, NULL), BNML_NULL_ARGUMENT, "parse_string both null");
	expect_err(bnml_validate_file(NULL), BNML_NULL_ARGUMENT, "validate_file null");
	expect_err(bnml_validate_string(NULL), BNML_NULL_ARGUMENT, "validate_string null");
	expect_err(bnml_validate_buffer(NULL, 0), BNML_OK, "validate empty buffer");

	{
		BnmlTree *garbage = (BnmlTree *)(uintptr_t)1;
		expect_err(bnml_parse_file("examples/ok.bnml", &garbage), BNML_OUTPUT_NOT_NULL,
			   "parse_file live out_tree");
		expect(garbage == (BnmlTree *)(uintptr_t)1, "parse_file live out_tree unchanged");
		expect_err(bnml_parse_file(NULL, &garbage), BNML_OUTPUT_NOT_NULL,
			   "parse_file null path after live out_tree");
		expect(garbage == (BnmlTree *)(uintptr_t)1,
		       "null path does not clear live out_tree");
	}

	{
		BnmlTree *tree = NULL;
		expect_err(bnml_parse_file(NULL, &tree), BNML_NULL_ARGUMENT, "parse_file null path");
		expect(tree == NULL, "parse_file null path leaves out_tree null");

		expect_err(bnml_parse_file("examples/c/test.c", &tree), BNML_MALFORMED_LINE,
			   "parse non-bnml file");
		expect(tree == NULL, "malformed parse leaves out_tree null");
	}

	expect_err(bnml_validate_file("does-not-exist.bnml"), BNML_FILE_READ_FAILED,
		   "missing file");
	expect_err(bnml_validate_file("examples/bad.bnml"), BNML_INVALID_INDENT_SEQUENCE,
		   "bad indent");
	expect_err(bnml_validate_string(ok), BNML_OK, "validate ok string");
	expect_err(bnml_validate_string(bad), BNML_INVALID_INDENT_SEQUENCE,
		   "validate bad string");
	expect_err(bnml_validate_string(""), BNML_OK, "validate empty");
	expect_err(bnml_validate_string(comments_only), BNML_OK,
		   "validate comments only");

	{
		BnmlTree *tree = NULL;
		expect_err(bnml_parse_string(ok, &tree), BNML_OK, "parse ok string");
		expect(tree != NULL, "parse ok tree");
		expect(bnml_tree_root_count(tree) == 1, "one root");

		{
			BnmlTree *live = tree;
			expect_err(bnml_parse_string(ok, &tree), BNML_OUTPUT_NOT_NULL,
				   "parse reuse");
			expect(tree == live, "parse reuse leaves pointer");
		}

		BnmlNode *person = bnml_tree_root(tree, 0);
		expect(person != NULL, "root 0");
		expect(strcmp(bnml_node_key(person), "person") == 0, "root key");
		expect(strcmp(bnml_node_value(person), "") == 0, "root value empty");
		expect(bnml_node_child_count(person) == 2, "person children");
		expect(bnml_tree_root(tree, 1) == NULL, "root oob");
		expect(bnml_node_child(person, 9) == NULL, "child oob");
		expect(bnml_node_key(NULL) == NULL, "nil node key");
		expect(bnml_node_value(NULL) == NULL, "nil node value");
		expect(bnml_node_child_count(NULL) == 0, "nil child count");

		BnmlNode *name = bnml_node_child(person, 0);
		expect(name != NULL, "name child");
		expect(strcmp(bnml_node_key(name), "name") == 0, "name key");
		expect(strcmp(bnml_node_value(name), "Ada") == 0, "name value");

		BnmlNode *address = bnml_node_child(person, 1);
		expect(address != NULL, "address child");
		BnmlNode *note = bnml_node_child(address, 1);
		expect(note != NULL, "note child");
		expect(strcmp(bnml_node_key(note), "note") == 0, "note key");
		expect(strcmp(bnml_node_value(note), "see section 3: extras") == 0,
		       "colon in value");

		{
			size_t n = bnml_find(tree, "name", NULL, 0);
			expect(n == 1, "find count");
			BnmlNode *hit = NULL;
			expect(bnml_find(tree, "name", &hit, 1) == 1, "find write");
			expect(hit == name, "find pointer is tree node");
			expect(bnml_find(NULL, "name", NULL, 0) == 0, "find null tree");
			expect(bnml_find(tree, NULL, NULL, 0) == 0, "find null key");
			{
				int saved = silence_stdout();
				bnml_print_node(hit);
				restore_stdout(saved);
			}
		}

		bnml_tree_destroy(tree);
	}

	{
		BnmlTree *tree = NULL;
		expect_err(bnml_parse_string("", &tree), BNML_OK, "empty string");
		expect(bnml_tree_root_count(tree) == 0, "empty tree roots");
		expect(bnml_find(tree, "x", NULL, 0) == 0, "find empty tree");
		bnml_tree_destroy(tree);
	}

	{
		BnmlTree *tree = NULL;
		expect_err(bnml_parse_string(comments_only, &tree), BNML_OK, "comments only");
		expect(bnml_tree_root_count(tree) == 0, "comments stripped");
		bnml_tree_destroy(tree);
	}

	{
		BnmlTree *tree = NULL;
		char padded[] = "0 a\n1 b: xGARBAGE";
		size_t keep = sizeof("0 a\n1 b: x") - 1;
		expect_err(bnml_parse_buffer(padded, keep, &tree), BNML_OK, "parse buffer");
		expect(bnml_tree_root_count(tree) == 1, "buffer one root");
		BnmlNode *a = bnml_tree_root(tree, 0);
		expect(strcmp(bnml_node_key(a), "a") == 0, "buffer root key");
		expect(bnml_node_child_count(a) == 1, "buffer child");
		expect(strcmp(bnml_node_value(bnml_node_child(a, 0)), "x") == 0, "buffer value");
		bnml_tree_destroy(tree);
	}

	{
		BnmlTree *tree = NULL;
		expect_err(bnml_parse_buffer(NULL, 0, &tree), BNML_OK, "empty buffer");
		expect(bnml_tree_root_count(tree) == 0, "empty buffer roots");
		bnml_tree_destroy(tree);
	}

	{
		BnmlTree *tree = NULL;
		const char *two_names = "0 a\n1 name: x\n0 b\n1 name: y\n";
		expect_err(bnml_parse_string(two_names, &tree), BNML_OK, "two names");
		expect(bnml_find(tree, "name", NULL, 0) == 2, "find two");
		BnmlNode *first = NULL;
		expect(bnml_find(tree, "name", &first, 1) == 2, "find cap 1 returns 2");
		expect(first != NULL, "find cap 1 wrote first");
		bnml_tree_destroy(tree);
	}

	{
		BnmlTree *tree = NULL;
		expect_err(bnml_parse_buffer(NULL, 4, &tree), BNML_NULL_ARGUMENT, "buffer null+len");
		expect(tree == NULL, "buffer null+len leaves out_tree null");
		expect_err(bnml_parse_buffer("x", (size_t)-1, &tree), BNML_ARGUMENT_TOO_LARGE,
			   "buffer too large");
		expect(tree == NULL, "buffer too large leaves out_tree null");
		expect_err(bnml_validate_buffer("x", (size_t)-1), BNML_ARGUMENT_TOO_LARGE,
			   "validate buffer too large");
		expect_err(bnml_validate_buffer((const char *)bad, strlen(bad)),
			   BNML_INVALID_INDENT_SEQUENCE, "validate buffer");
	}

	expect(strcmp(bnml_error_string(BNML_OK), "OK") == 0, "err OK");
	expect(strcmp(bnml_error_string(BNML_FILE_READ_FAILED), "failed to read file") == 0,
	       "err file");
	expect(strcmp(bnml_error_string(BNML_NULL_ARGUMENT), "null argument") == 0, "err null");
	expect(strcmp(bnml_error_string(BNML_OUTPUT_NOT_NULL), "output tree is not null") == 0,
	       "err output");
	expect(strcmp(bnml_error_string(BNML_ARGUMENT_TOO_LARGE), "argument too large") == 0,
	       "err too large");
	expect(strcmp(bnml_error_string(99), "unknown error") == 0, "err unknown");

	{
		BnmlTree *tree = NULL;
		expect_err(bnml_parse_file("examples/ok.bnml", &tree), BNML_OK, "parse file");
		{
			int saved = silence_stdout();
			bnml_print_tree(tree);
			restore_stdout(saved);
		}
		bnml_tree_destroy(tree);
	}

	if (failures != 0) {
		fprintf(stderr, "%d failure(s)\n", failures);
		return 1;
	}
	printf("ok\n");
	return 0;
}
