package externs;

// class from another fnf mod that i made, bringing this here because my eyes burn
// anyway some code from
// https://learn.microsoft.com/en-us/windows/apps/desktop/modernize/apply-windows-themes

#if (windows && cpp)
@:buildXml('
<target id="haxe">
	<lib name="dwmapi.lib" if="windows" />
</target>
')

@:cppFileCode('
#include "dwmapi.h"
#include <windows.h>
#include <stdio.h>

#define WM_SETICON 0x0080

HICON hWindowIcon = NULL;
HICON hWindowIconBig = NULL;
')
#end
class WinAPI {
	#if (windows && cpp)
    @:functionCode('
    HWND window = FindWindowA(NULL, title.c_str());
	if (window == NULL) 
        window = FindWindowExA(GetActiveWindow(), NULL, NULL, title.c_str());

    int value = enabled ? 1 : 0;

    if (window != NULL) {
        DwmSetWindowAttribute(window, 20, &value, sizeof(value));

        ShowWindow(window, 0);
        ShowWindow(window, 1);
        SetFocus(window);
    }
    ')
    #end
    public static function setDarkMode(title:String, enabled:Bool):Void {}

	#if (windows && cpp)
    @:functionCode('
    HWND window = FindWindowA(NULL, title.c_str());
	if (window == NULL)
        window = FindWindowExA(GetActiveWindow(), NULL, NULL, title.c_str());

	if (window == NULL)
        return;

    if (hWindowIcon != NULL)
        DestroyIcon(hWindowIcon);
    if (hWindowIconBig != NULL)
        DestroyIcon(hWindowIconBig);

    if (stricon.c_str() == "")
    {
        SendMessage( window, WM_SETICON, ICON_SMALL, (LPARAM)NULL );
        SendMessage( window, WM_SETICON, ICON_BIG, (LPARAM)NULL );
    }
    else
    {
        hWindowIcon = (HICON)LoadImage(NULL, stricon.c_str(), IMAGE_ICON, 16, 16, LR_LOADFROMFILE);
        hWindowIconBig =(HICON)LoadImage(NULL, stricon.c_str(), IMAGE_ICON, 32, 32, LR_LOADFROMFILE);
        SendMessage( window, WM_SETICON, ICON_SMALL, (LPARAM)hWindowIcon );
        SendMessage( window, WM_SETICON, ICON_BIG, (LPARAM)hWindowIconBig );
    }
    ')
    #end
	public static function setIcon(title:String, stricon:String):Void {}

    // TaskDialog doesn't work on haxe for some reason
	#if (windows && cpp)
	@:functionCode('
    int msgboxID = MessageBox(NULL, content.c_str(), title.c_str(), MB_ICONERROR | MB_OKCANCEL | MB_DEFBUTTON2);
    switch (msgboxID) {
    	case IDOK:
            yesCallback();
    		break;
    	case IDCANCEL:
    		break;
    }
    ')
	#end
	public static function alert(title:String, content:String, yesCallback:Void->Void):Void {}

    #if (windows && cpp)
	@:functionCode('
    int msgboxID = MessageBox(NULL, content.c_str(), title.c_str(), MB_ICONERROR | MB_YESNOCANCEL | MB_DEFBUTTON3);
    switch (msgboxID) {
    	case IDYES:
            yesCallback();
    		break;
        case IDNO:
            noCallback();
    		break;
    	case IDCANCEL:
    		break;
    }
    ')
	#end
	public static function ask(title:String, content:String, yesCallback:Void->Void, noCallback:Void->Void):Void {}

    #if (windows && cpp)
	@:functionCode('
    if (!AllocConsole()) {
        return;
    }

    FILE* fp;
    freopen_s(&fp, "CONOUT$", "w", stdout);
    freopen_s(&fp, "CONOUT$", "w", stderr);
    freopen_s(&fp, "CONIN$", "r", stdin);

    HANDLE hOut = GetStdHandle(STD_OUTPUT_HANDLE);
    if (hOut != INVALID_HANDLE_VALUE) {
        DWORD dwMode = 0;
        if (GetConsoleMode(hOut, &dwMode)) {
            dwMode |= ENABLE_VIRTUAL_TERMINAL_PROCESSING;
            SetConsoleMode(hOut, dwMode);
        }
    }
    ')
	#end
	public static function openConsole():Void {}

    #if (windows && cpp)
	@:functionCode('
    FILE* fp;
    freopen_s(&fp, "NUL", "w", stdout);
    freopen_s(&fp, "NUL", "w", stderr);
    freopen_s(&fp, "NUL", "r", stdin);

    HWND hwnd = GetConsoleWindow();
    FreeConsole();

    if (hwnd != NULL) {
        ShowWindow(hwnd, SW_HIDE);
        PostMessage(hwnd, WM_CLOSE, 0, 0);
    }
    ')
	#end
    public static function closeConsole():Void {}

    public static function hasConsole():Bool {
        #if (windows && cpp)
        return untyped __cpp__('
            GetConsoleWindow() != NULL;
        ');
        #else
        return false;
        #end
    }
}