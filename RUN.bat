@echo off
setlocal EnableExtensions DisableDelayedExpansion
goto :MAIN

:Log
>>"%LOGFILE%" echo [%DATE% %TIME%] %~1
exit /b 0

:GetDate
set "DATEFOLDER=%DATE%"
if not defined DATEFOLDER exit /b 1

set "FIRST=%DATEFOLDER:~0,1%"
echo(%FIRST%| findstr /r "^[0-9]$" >nul
if errorlevel 1 set "DATEFOLDER=%DATEFOLDER:~4%"

set "DATEFOLDER=%DATEFOLDER:/=-%"
set "DATEFOLDER=%DATEFOLDER:\=-%"
set "DATEFOLDER=%DATEFOLDER: =%"
set "DATEFOLDER=%DATEFOLDER:,=%"
set "DATEFOLDER=%DATEFOLDER:.=-%"
set "DATEFOLDER=%DATEFOLDER::=-%"

if not defined DATEFOLDER exit /b 1
exit /b 0

:ReadSection
set "TARGET=%~1"
set "SRC="
set "DST="
set "PATTERN=*"
set "COMPRESS=0"
set "IN=0"

for /f "usebackq delims=" %%L in ("%CONFIGFILE%") do (
    set "LINE=%%L"
    call :ReadLine
)
exit /b 0

:ReadLine
if "%LINE%"=="[%TARGET%]" set "IN=1"
if "%LINE:~0,1%"=="[" if not "%LINE%"=="[%TARGET%]" set "IN=0"
if not "%IN%"=="1" exit /b 0

for /f "tokens=1,* delims==" %%A in ("%LINE%") do (
    set "KEY=%%A"
    set "VALUE=%%B"
)

if /i "%TARGET%"=="GLOBAL" if /i "%KEY%"=="ROOT" set "GLOBALROOT=%VALUE%"

if /i not "%TARGET%"=="GLOBAL" if /i "%KEY%"=="SOURCE" set "SRC=%VALUE%"
if /i not "%TARGET%"=="GLOBAL" if /i "%KEY%"=="DESTINATION" set "DST=%VALUE%"
if /i not "%TARGET%"=="GLOBAL" if /i "%KEY%"=="PATTERN" set "PATTERN=%VALUE%"
if /i not "%TARGET%"=="GLOBAL" if /i "%KEY%"=="COMPRESS" set "COMPRESS=%VALUE%"

exit /b 0

:EnsureDir
if not exist "%~1\" mkdir "%~1" >nul 2>&1
if not exist "%~1\" exit /b 1
exit /b 0

:IsDirectory
set "ITEMATTR="
for %%F in ("%~1") do set "ITEMATTR=%%~aF"

if "%ITEMATTR:~0,1%"=="d" (
    exit /b 0
)

exit /b 1

:RunBlock
set "BLOCK=%~1"
call :ReadSection "%BLOCK%"

echo.
echo INFO: Processing [%BLOCK%]
call :Log "Processing block: %BLOCK%"

if not defined SRC goto :BadSource
if not defined DST goto :BadDestination
if /i not "%COMPRESS%"=="0" if /i not "%COMPRESS%"=="1" goto :BadCompress
if not exist "%SRC%" goto :NoSource

set "LASTDIR=%TEMPROOT%\%BLOCK%"

call :EnsureDir "%LASTDIR%"
if errorlevel 1 goto :NoTempDir

pushd "%GLOBALROOT%" >nul 2>&1
if errorlevel 1 goto :NoRoot

set "OUTDIR=%CD%\%DST%\%DATEFOLDER%"

call :IsDirectory "%SRC%"
if not errorlevel 1 goto :FolderBlock
goto :FileBlock

:FileBlock
for %%F in ("%SRC%") do (
    set "BASENAME=%%~nxF"
    set "SOURCEDIR=%%~dpF"
)

set "LASTFILE=%LASTDIR%\%BASENAME%"

if exist "%LASTFILE%" (
    fc /b "%SRC%" "%LASTFILE%" >nul
    if not errorlevel 1 (
        popd
        echo INFO: No changes in file [%BLOCK%]; backup skipped.
        call :Log "INFO: No changes in file [%BLOCK%]; backup skipped."
        exit /b 0
    )
)

call :EnsureDir "%OUTDIR%"
if errorlevel 1 (
    popd
    goto :NoOutDir
)

if "%COMPRESS%"=="1" goto :ZipFile

echo INFO: Copying changed file to backup.
copy /y "%SRC%" "%OUTDIR%\%BASENAME%" >nul
set "RC=%ERRORLEVEL%"

if not "%RC%"=="0" (
    popd
    goto :CopyFail
)

echo INFO: Updating TEMP comparison copy.
copy /y "%SRC%" "%LASTFILE%" >nul
set "RC=%ERRORLEVEL%"
popd

if not "%RC%"=="0" goto :TempUpdateFail
goto :BlockOK

:ZipFile
set "ZIPFILE=%OUTDIR%\%BASENAME%.zip"

echo INFO: Creating ZIP: "%ZIPFILE%"
call :MakeZip "%SRC%" "%ZIPFILE%"
set "RC=%ERRORLEVEL%"

if not "%RC%"=="0" (
    popd
    goto :ZipFail
)

echo INFO: Updating uncompressed TEMP comparison copy.
copy /y "%SRC%" "%LASTFILE%" >nul
set "RC=%ERRORLEVEL%"
popd

if not "%RC%"=="0" goto :TempUpdateFail
goto :BlockOK

:FolderBlock
echo INFO: Comparing folder with TEMP snapshot.
echo INFO: Source: "%SRC%"
echo INFO: TEMP:   "%LASTDIR%"
call :Log "Comparing folder [%BLOCK%]. Source=[%SRC%] TEMP=[%LASTDIR%]"

rem /L compares only and never copies, deletes, or modifies files.
robocopy "%SRC%" "%LASTDIR%" "%PATTERN%" /E /L /COPY:DAT /DCOPY:DAT /R:1 /W:1 /NP /TEE /LOG+:"%LOGFILE%"
set "RC=%ERRORLEVEL%"

if %RC% GEQ 8 (
    popd
    goto :CopyFail
)

if "%RC%"=="0" (
    popd
    echo INFO: No changes in folder [%BLOCK%]; backup skipped.
    call :Log "INFO: No changes in folder [%BLOCK%]; backup skipped."
    exit /b 0
)

call :EnsureDir "%OUTDIR%"
if errorlevel 1 (
    popd
    goto :NoOutDir
)

if "%COMPRESS%"=="1" goto :ZipFolder

echo INFO: Copying changed folder to backup.
robocopy "%SRC%" "%OUTDIR%" "%PATTERN%" /E /COPY:DAT /DCOPY:DAT /R:1 /W:1 /NP /TEE /LOG+:"%LOGFILE%"
set "RC=%ERRORLEVEL%"

if %RC% GEQ 8 (
    popd
    goto :CopyFail
)

echo INFO: Updating TEMP snapshot.
rem /MIR keeps only the last uncompressed snapshot and removes deleted source files.
robocopy "%SRC%" "%LASTDIR%" "%PATTERN%" /MIR /COPY:DAT /DCOPY:DAT /R:1 /W:1 /NP /TEE /LOG+:"%LOGFILE%"
set "RC=%ERRORLEVEL%"
popd

if %RC% GEQ 8 goto :TempUpdateFail
goto :BlockOK

:ZipFolder
for %%F in ("%SRC%") do set "FOLDERNAME=%%~nxF"
set "ZIPFILE=%OUTDIR%\%FOLDERNAME%.zip"

echo INFO: Creating ZIP: "%ZIPFILE%"
call :MakeZip "%SRC%" "%ZIPFILE%"
set "RC=%ERRORLEVEL%"

if not "%RC%"=="0" (
    popd
    goto :ZipFail
)

echo INFO: Updating uncompressed TEMP snapshot.
rem /MIR keeps only the last uncompressed snapshot and removes deleted source files.
robocopy "%SRC%" "%LASTDIR%" "%PATTERN%" /MIR /COPY:DAT /DCOPY:DAT /R:1 /W:1 /NP /TEE /LOG+:"%LOGFILE%"
set "RC=%ERRORLEVEL%"
popd

if %RC% GEQ 8 goto :TempUpdateFail
goto :BlockOK

:MakeZip
setlocal DisableDelayedExpansion

set "ZIPSRC=%~1"
set "ZIPOUT=%~2"

for %%F in ("%ZIPSRC%") do (
    set "ZIPDIR=%%~dpF"
    set "ZIPNAME=%%~nxF"
)

if exist "%ZIPOUT%" del /q "%ZIPOUT%" >nul 2>&1

pushd "%ZIPDIR%" >nul 2>&1
if errorlevel 1 (
    endlocal
    exit /b 1
)

tar -a -c -f "%ZIPOUT%" "%ZIPNAME%"
set "ZRC=%ERRORLEVEL%"

popd
endlocal & exit /b %ZRC%

:BlockOK
echo INFO: Block [%BLOCK%] completed.
call :Log "OK: Block [%BLOCK%] completed."
exit /b 0

:BadSource
set "ERRMSG=SOURCE missing in [%BLOCK%]."
goto :BlockErr

:BadDestination
set "ERRMSG=DESTINATION missing in [%BLOCK%]."
goto :BlockErr

:BadCompress
set "ERRMSG=COMPRESS must be 0 or 1 in [%BLOCK%]. Current value=[%COMPRESS%]."
goto :BlockErr

:NoSource
set "ERRMSG=Source unavailable: [%SRC%]."
goto :BlockErr

:NoRoot
set "ERRMSG=Cannot access destination root: [%GLOBALROOT%]."
goto :BlockErr

:NoOutDir
set "ERRMSG=Cannot create backup destination: [%OUTDIR%]."
goto :BlockErr

:NoTempDir
set "ERRMSG=Cannot create TEMP comparison folder: [%LASTDIR%]."
goto :BlockErr

:CopyFail
set "ERRMSG=Copy or comparison failed in [%BLOCK%], code=[%RC%]. Source=[%SRC%]."
goto :BlockErr

:ZipFail
set "ERRMSG=ZIP creation failed in [%BLOCK%], code=[%RC%]. ZIP=[%ZIPFILE%]."
goto :BlockErr

:TempUpdateFail
set "ERRMSG=Backup succeeded but TEMP update failed in [%BLOCK%], code=[%RC%]. TEMP=[%LASTDIR%]."
goto :BlockErr

:BlockErr
set "HASERRORS=1"
echo ERROR: %ERRMSG%
call :Log "ERROR: %ERRMSG%"
exit /b 0

:MAIN
set "SCRIPTDIR=%~dp0"
set "CONFIGFILE=%SCRIPTDIR%CONFIG"
set "LOGFILE=%SCRIPTDIR%backup.log"
set "TEMPROOT=%SCRIPTDIR%temp"
set "GLOBALROOT="
set "HASERRORS=0"

echo INFO: BackupManager v22.2 starting.
echo INFO: Script folder: "%SCRIPTDIR%"

if not exist "%CONFIGFILE%" (
    echo FATAL: CONFIG missing: "%CONFIGFILE%"
    exit /b 2
)

call :EnsureDir "%TEMPROOT%"
if errorlevel 1 (
    echo FATAL: Cannot create TEMP root: "%TEMPROOT%"
    exit /b 2
)

call :GetDate
if errorlevel 1 (
    echo FATAL: Cannot create date folder name.
    exit /b 2
)

>"%LOGFILE%" echo [%DATE% %TIME%] BackupManager v22.2 started

echo INFO: Date folder: %DATEFOLDER%
echo INFO: Log file: "%LOGFILE%"
echo INFO: Reading section [GLOBAL]

call :ReadSection "GLOBAL"

echo INFO: Global root: "%GLOBALROOT%"

if not defined GLOBALROOT (
    echo FATAL: GLOBAL ROOT missing.
    exit /b 2
)

call :RunBlock "Documents"
call :RunBlock "ImportantFiles"

if "%HASERRORS%"=="1" (
    call :Log "Completed with errors."
    echo ERROR: Completed with errors. See "%LOGFILE%"
    exit /b 1
)

call :Log "Completed successfully."
echo OK: Completed successfully. See "%LOGFILE%"
exit /b 0
