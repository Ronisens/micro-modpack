// Micro Modpack - Modrinth pre-launch hook:  wscript //nologo sync.js
// Runs sync.bat with no console window and hands its exit code back to
// Modrinth, so a failed sync still stops the launch.
var shell = new ActiveXObject("WScript.Shell");
var fso = new ActiveXObject("Scripting.FileSystemObject");
shell.CurrentDirectory = fso.GetParentFolderName(WScript.ScriptFullName);
var code = shell.Run("cmd /c sync.bat", 0, true); // 0 = hidden, true = wait
WScript.Quit(code);
