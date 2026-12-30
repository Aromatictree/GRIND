@echo off
rem Builds the dock helper with the C# compiler that comes with Windows:  build.cmd appdock.exe  (close GRIND first, it holds the file)
"%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /optimize+ /target:winexe /out:"%~dp0%~1" "%~dp0appdock.cs"
