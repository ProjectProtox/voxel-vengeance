# Reproduzierbarer Windows-Build

Benötigt werden die Standardversion von Godot 4.7.2 für Windows und die dazu passenden offiziellen Export-Templates.

```powershell
Godot_v4.7.2-stable_win64_console.exe --headless --path . --editor --quit
Godot_v4.7.2-stable_win64_console.exe --headless --path . --export-release "Windows Desktop" "build/VOXEL VENGEANCE.exe"
```

Die Engine-Version ist absichtlich festgeschrieben. Dadurch bleiben Controller-Mapping, Rendering und Export reproduzierbar.
