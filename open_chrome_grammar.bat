@echo off
echo ========================================================
echo Dang khoi dong Google Chrome voi Remote Debugging Port 9222...
echo Profile luu tai: C:\BC_TotNghiep\StudyDeckAI\scratch\chrome_grammar_profile
echo ========================================================

start "" "C:\Program Files\Google\Chrome\Application\chrome.exe" --remote-debugging-port=9222 --user-data-dir="C:\BC_TotNghiep\StudyDeckAI\scratch\chrome_grammar_profile" --no-first-run --no-default-browser-check "https://theieltsdictionary.com/practice/grammar"

echo.
echo Da bat Chrome thanh cong! Hay dang nhap tai khoan tren cua so Chrome vua hien len.
timeout /t 3 >nul
exit

