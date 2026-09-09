#ifndef BNML_H
#define BNML_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifndef BNML_API
#  if defined(_WIN32) || defined(__CYGWIN__)
#    ifdef BNML_EXPORTS
#      define BNML_API __declspec(dllexport)
#    elif defined(BNML_DLL)
#      define BNML_API __declspec(dllimport)
#    else
#      define BNML_API
#    endif
#  else
#    define BNML_API
#  endif
#endif

typedef int32_t BnmlError;

enum {
	BNML_OK = 0,
	BNML_FILE_READ_FAILED = 1,
	BNML_INVALID_INDENT_SEQUENCE = 2,
	BNML_MALFORMED_LINE = 3,
	BNML_NULL_ARGUMENT = 4,
	BNML_OUT_OF_MEMORY = 5,
	BNML_OUTPUT_NOT_NULL = 6,
	BNML_ARGUMENT_TOO_LARGE = 7,
};

typedef struct BnmlNode BnmlNode;
typedef struct BnmlTree BnmlTree;

/* Parse and validate always strip blank lines and whole-line ';' comments.
   out_tree must point to NULL. A non-NULL *out_tree returns
   BNML_OUTPUT_NOT_NULL and leaves the pointer unchanged (it is not
   destroyed). On success *out_tree is owned by the caller and must be
   passed to bnml_tree_destroy. On any other error *out_tree stays NULL. */
BNML_API BnmlError bnml_parse_file(const char *path, BnmlTree **out_tree);

/* Parse a NUL-terminated BNML document in memory. Same ownership as
   bnml_parse_file. */
BNML_API BnmlError bnml_parse_string(const char *text, BnmlTree **out_tree);

/* Parse `len` bytes at `text`. Does not require a terminating NUL. text may be
   NULL only when len is 0. len must fit in a signed pointer-sized int or the
   result is BNML_ARGUMENT_TOO_LARGE. Same ownership as bnml_parse_file. */
BNML_API BnmlError bnml_parse_buffer(const char *text, size_t len, BnmlTree **out_tree);

BNML_API BnmlError bnml_validate_file(const char *path);
BNML_API BnmlError bnml_validate_string(const char *text);
/* Same buffer rules as bnml_parse_buffer: text may be NULL only when len is 0;
   oversized len is BNML_ARGUMENT_TOO_LARGE. */
BNML_API BnmlError bnml_validate_buffer(const char *text, size_t len);

/* Free a tree from parse. NULL is a no-op. */
BNML_API void bnml_tree_destroy(BnmlTree *tree);

BNML_API size_t bnml_tree_root_count(const BnmlTree *tree);
BNML_API BnmlNode *bnml_tree_root(const BnmlTree *tree, size_t index);

/* For a non-NULL node, these are never NULL. A missing value is "".
   They are NUL-terminated C strings; an interior NUL in the document is not
   representable. Pointers are valid until bnml_tree_destroy. */
BNML_API const char *bnml_node_key(const BnmlNode *node);
BNML_API const char *bnml_node_value(const BnmlNode *node);
BNML_API size_t bnml_node_child_count(const BnmlNode *node);
BNML_API BnmlNode *bnml_node_child(const BnmlNode *node, size_t index);

BNML_API void bnml_print_tree(const BnmlTree *tree);
BNML_API void bnml_print_node(const BnmlNode *node);

/* Writes matching node pointers into `out` (up to `cap`). Returns the total
   number of matches, which may be larger than cap. Nodes are borrowed from
   the tree and valid until bnml_tree_destroy. If out is NULL, only the count
   is returned. A NULL tree or key returns 0. */
BNML_API size_t bnml_find(const BnmlTree *tree, const char *key, BnmlNode **out, size_t cap);

BNML_API const char *bnml_error_string(BnmlError err);

#ifdef __cplusplus
}
#endif

#endif
