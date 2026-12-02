Set fso = CreateObject("Scripting.FileSystemObject")
Set shell = CreateObject("WScript.Shell")

scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
psScript = scriptDir & "\CambiarFormato-Win7Lite.ps1"

If WScript.Arguments.Count > 0 Then
    tempFile = fso.GetSpecialFolder(2) & "\cf_win7_args_" & Replace(CStr(Timer()), ",", ".") & "_" & Int(Rnd() * 10000) & ".txt"
    Set stream = CreateObject("ADODB.Stream")
    stream.Type = 2
    stream.Charset = "utf-8"
    stream.Open
    For i = 0 To WScript.Arguments.Count - 1
        stream.WriteText WScript.Arguments(i), 1
    Next
    stream.SaveToFile tempFile, 2
    stream.Close

    cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & psScript & """ -ArgsFile """ & tempFile & """"
Else
    cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & psScript & """"
End If

shell.Run cmd, 0, False
