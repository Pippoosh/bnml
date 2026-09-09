#!/bin/sh
# Build the C library and tests for the host OS. Run from anywhere; paths
# are relative to the repository root.
set -eu
cd "$(dirname "$0")/.."

cc_link_shared() {
	src=$1
	out=$2
	lib=$3
	rpath=$4
	cc -I c "$src" "$lib" -Wl,-rpath,"$rpath" -o "$out"
}

case "$(uname -s)" in
Linux)
	odin build c -build-mode:shared -no-entry-point -out:libbnml.so \
		-extra-linker-flags:"-Wl,--version-script=c/libbnml.version,-soname,libbnml.so"
	odin build c -build-mode:static -no-entry-point -out:libbnml.a
	cc_link_shared examples/c/main.c bnml_c ./libbnml.so '$ORIGIN'
	cc_link_shared examples/c/test.c bnml_c_test ./libbnml.so '$ORIGIN'
	./bnml_c_test
	cc -I c examples/c/test.c libbnml.a -lpthread -ldl -lm -o bnml_c_test_static
	./bnml_c_test_static
	;;
Darwin)
	# Odin 2026-09 passes -Wl,-init,'__odin_entry_point'. Apple ld treats
	# the quotes as part of the symbol. lld ignores -init; the C API
	# starts the runtime on the first call. Expect:
	#   ld64.lld: warning: Option '-init' is not yet implemented
	odin build c -build-mode:shared -no-entry-point -linker:lld -out:libbnml.dylib \
		-extra-linker-flags:"-Wl,-exported_symbols_list,c/libbnml.exports,-install_name,@rpath/libbnml.dylib"
	odin build c -build-mode:static -no-entry-point -out:libbnml.a
	cc_link_shared examples/c/main.c bnml_c ./libbnml.dylib '@loader_path'
	cc_link_shared examples/c/test.c bnml_c_test ./libbnml.dylib '@loader_path'
	./bnml_c_test
	cc -I c examples/c/test.c libbnml.a -o bnml_c_test_static
	./bnml_c_test_static
	;;
MINGW*|MSYS*|CYGWIN*)
	# Git Bash / MSYS: Odin is still targeting Windows, so the DLL has main.
	# bnml.lib from the DLL is the import library; static goes elsewhere.
	odin build c -build-mode:shared -out:bnml.dll
	odin build c -build-mode:static -no-entry-point -out:bnml_static.lib
	cc -I c -DBNML_DLL examples/c/main.c bnml.dll -o bnml_c.exe
	cc -I c -DBNML_DLL examples/c/test.c bnml.dll -o bnml_c_test.exe
	./bnml_c_test.exe
	;;
*)
	echo "unsupported host: $(uname -s)" >&2
	echo "build natively: see README.md" >&2
	exit 1
	;;
esac
