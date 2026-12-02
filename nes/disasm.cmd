@echo off
rem disasm.cmd <file.nes> [/chr] : disassembles a NES ROM to ca65 assembly (<script dir>\<file>.asm)
rem
rem /chr : write CHR-ROM to a separate <file>.chr and .incbin it (default: inline .byte tiles)
setlocal

set "ROM="
set "CHR="
for %%a in (%*) do (
    if /i "%%~a"=="/chr" (
        set "CHR=1"
    ) else if /i "%%~a"=="-chr" (
        set "CHR=1"
    ) else if not defined ROM (
        set "ROM=%%~a"
    )
)

if not defined ROM (
    echo usage: disasm.cmd ^<file.nes^> [/chr]
    echo   /chr  write CHR-ROM to ^<file^>.chr and .incbin it instead of inline tiles
    exit /b 1
)
if not exist "%ROM%" (
    echo disasm.cmd: input file not found: %ROM%
    exit /b 1
)

rem pass the ROM as %1 so %~dpn1 expands even when it was not the first argument
call :run "%ROM%"
exit /b %errorlevel%

:run
setlocal
rem --- all generated files go next to this script
set "ASM=%~dp0%~n1.asm"
set "RDARGS=-nohexcomments -i "%~1" -o "%ASM%""
if defined CHR set "RDARGS=%RDARGS% -chr "%~dp0%~n1.chr""

retrodisasm %RDARGS%
if errorlevel 1 exit /b %errorlevel%

if not exist "%ASM%" (
    echo disasm.cmd: no assembly output was written: %ASM%
    exit /b 1
)

rem --- 2nd pass: strip every comment from the .asm and rewrite it in place.
rem The "Code base address:" line is kept because asm.cmd reads it.
set "RDA_IN=%ASM%"
set "RDA_OUT=%~dp0%~n1.tmp.asm"
powershell -NoProfile -Command "$lines = Get-Content -LiteralPath $env:RDA_IN | ForEach-Object { if ($_ -match 'Code base address:') { $_ } else { ($_ -replace '\s*;.*$', '').TrimEnd() } }; [IO.File]::WriteAllLines($env:RDA_OUT, $lines)"
if errorlevel 1 (
    echo disasm.cmd: failed to strip comments from %ASM%
    del /q "%RDA_OUT%" >nul 2>&1
    exit /b 1
)

move /y "%RDA_OUT%" "%ASM%" >nul
echo stripped comments from %ASM%
exit /b 0
