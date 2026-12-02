@echo off
rem asm.cmd <file.asm> : assembles ca65 output from retrodisasm into <script dir>\<file>-edit.nes
rem
rem The linker config is derived from the iNES header bytes and the segment
rem names in the .asm file. Only ROMs with a single PRG bank are supported.
setlocal EnableDelayedExpansion

if "%~1"=="" (
    echo usage: asm.cmd ^<file.asm^>
    exit /b 1
)
if not exist "%~1" (
    echo asm.cmd: input file not found: %~1
    exit /b 1
)

set "ASM=%~1"

rem --- all generated files go next to this script
set "NES=%~dp0%~n1-edit.nes"
set "CFG=%~dp0%~n1-edit.cfg"
set "OBJ=%~dp0%~n1-edit.o"

where ca65 >nul 2>&1 || (
    echo asm.cmd: ca65 is not installed or not in PATH
    exit /b 1
)
where ld65 >nul 2>&1 || (
    echo asm.cmd: ld65 is not installed or not in PATH
    exit /b 1
)

rem --- iNES header: the first .byte line is the magic string, followed by PRG banks, CHR banks, control bits
set "count=0"
set "prg="
set "chr="
for /f "usebackq tokens=1-3 delims= " %%a in (`findstr /r /c:"^\.byte" "%ASM%"`) do (
    if !count!==0 (
        if /i not "%%c"=="$1a" goto :badheader
        set "count=1"
    ) else if !count!==1 (
        set "prg=%%b"
        set "count=2"
    ) else if !count!==2 (
        set "chr=%%b"
        set "count=3"
        goto :headerdone
    )
)
:headerdone
if not %count%==3 goto :badheader

rem --- code base address from the disassembler comment line
set "base=$8000"
for /f "tokens=5" %%a in ('findstr /c:"Code base address:" "%ASM%"') do set "base=%%a"

rem --- segment names used by the assembly file
set "codeseg="
set "ncode=0"
set "hashdr=0"
set "hastiles=0"
set "hasvec=0"
for /f "tokens=2 delims= " %%a in ('findstr /r /c:"^\.segment" "%ASM%"') do (
    set "name=%%~a"
    if /i "!name!"=="HEADER" (
        set "hashdr=1"
    ) else if /i "!name!"=="TILES" (
        set "hastiles=1"
    ) else if /i "!name!"=="VECTORS" (
        set "hasvec=1"
    ) else (
        set /a "ncode+=1"
        set "codeseg=!name!"
    )
)
if not %ncode%==1 (
    echo asm.cmd: expected a single PRG bank segment but found %ncode%, banked ROMs are not supported
    exit /b 1
)

rem --- sizes and addresses
set /a "prgsize=%prg:$=0x%*16384"
set /a "chrsize=%chr:$=0x%*8192"
set /a "vec=%base:$=0x%+prgsize-6"

set "v=%base:$=0x%"
call :tohex
set "hbase=%h%"
set "v=%prgsize%"
call :tohex
set "hprg=%h%"
set "v=%chrsize%"
call :tohex
set "hchr=%h%"
set "v=%vec%"
call :tohex
set "hvec=%h%"

rem --- write linker config
> "%CFG%" echo MEMORY {
>>"%CFG%" echo     HDR:  start = $0000, size = $0010, type = ro, file = %%O, fill = yes;
>>"%CFG%" echo     PRG:  start = $%hbase%, size = $%hprg%, type = ro, file = %%O, fill = yes;
if %chrsize% gtr 0 >>"%CFG%" echo     CHR:  start = $0000, size = $%hchr%, type = ro, file = %%O, fill = yes;
>>"%CFG%" echo }
>>"%CFG%" echo.
>>"%CFG%" echo SEGMENTS {
if %hashdr%==1 >>"%CFG%" echo     HEADER:  load = HDR, type = ro;
>>"%CFG%" echo     %codeseg%:  load = PRG, type = ro;
if %hasvec%==1 >>"%CFG%" echo     VECTORS: load = PRG, type = ro, start = $%hvec%;
if %hastiles%==1 >>"%CFG%" echo     TILES:   load = CHR, type = ro;
>>"%CFG%" echo }

rem --- assemble and link
ca65 "%ASM%" -o "%OBJ%"
if errorlevel 1 goto :failed

ld65 -C "%CFG%" -o "%NES%" "%OBJ%"
if errorlevel 1 goto :failed

del /q "%CFG%" "%OBJ%" >nul 2>&1
echo wrote %NES%
exit /b 0

:failed
del /q "%OBJ%" >nul 2>&1
    echo asm.cmd: failed, linker config kept as %CFG%
exit /b 1

:badheader
echo asm.cmd: could not find the iNES header in %ASM%
exit /b 1

rem converts the number in %v% to a 4 digit hex string in %h%
:tohex
set "h="
set "digits=0123456789ABCDEF"
:tohexloop
set /a "d=v & 15"
set "c=!digits:~%d%,1!"
set "h=%c%%h%"
set /a "shifted=v>>4"
if not %shifted%==%v% (
    set "v=%shifted%"
    goto :tohexloop
)
rem pad to at least 4 digits
set "h=0000%h%"
if "%h:~5,1%"=="" set "h=%h:~-4%"
exit /b 0
