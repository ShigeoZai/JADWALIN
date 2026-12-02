@echo off
setlocal
cd /d "%~dp0"

echo ==========================================
echo        JADWALIN - RELEASE BUILD
echo ==========================================
echo.
echo [1/3] Cleaning previous build...
call flutter clean
if errorlevel 1 goto :failed

echo.
echo [2/3] Resolving dependencies...
call flutter pub get
if errorlevel 1 goto :failed

echo.
echo [3/3] Building split APKs...
call flutter build apk --release --split-per-abi
if errorlevel 1 goto :failed

echo.
echo Build selesai. File APK:
echo build\app\outputs\flutter-apk\
explorer "build\app\outputs\flutter-apk"
goto :done

:failed
echo.
echo Build gagal. Periksa pesan error di atas.
pause
exit /b 1

:done
pause
endlocal
