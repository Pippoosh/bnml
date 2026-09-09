@echo off
setlocal EnableExtensions
cd /d "%~dp0\.."

rem Import lib from the DLL is bnml.lib. Static must use another name.
odin build c -build-mode:shared -out:bnml.dll
if errorlevel 1 exit /b 1

where cl >nul 2>&1
if %errorlevel%==0 (
	if exist bnml.lib (
		cl /nologo /I c /DBNML_DLL examples\c\main.c /Fe:bnml_c.exe bnml.lib
		if errorlevel 1 exit /b 1
		cl /nologo /I c /DBNML_DLL examples\c\test.c /Fe:bnml_c_test.exe bnml.lib
		if errorlevel 1 exit /b 1
	) else (
		cl /nologo /I c /DBNML_DLL examples\c\main.c /Fe:bnml_c.exe bnml.dll
		if errorlevel 1 exit /b 1
		cl /nologo /I c /DBNML_DLL examples\c\test.c /Fe:bnml_c_test.exe bnml.dll
		if errorlevel 1 exit /b 1
	)
) else (
	where gcc >nul 2>&1
	if errorlevel 1 (
		echo No C compiler found. Install MSVC ^(cl^) or MinGW ^(gcc^).
		exit /b 1
	)
	gcc -I c -DBNML_DLL examples\c\main.c bnml.dll -o bnml_c.exe
	if errorlevel 1 exit /b 1
	gcc -I c -DBNML_DLL examples\c\test.c bnml.dll -o bnml_c_test.exe
	if errorlevel 1 exit /b 1
)

bnml_c_test.exe
if errorlevel 1 exit /b 1

odin build c -build-mode:static -no-entry-point -out:bnml_static.lib
if errorlevel 1 exit /b 1
echo ok
