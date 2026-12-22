# Photographs a place on this machine's graphics card without taking the focus or the mouse.
#   pwsh tools/scenery/look/look.ps1 <godot.exe> <place id> <tag> [view,view|all] [period:sky]
# Ten views take about 100 s. PNGs go to builds/captures/<date>-<place>-<tag>/, frame times to look.log beside them.
param([Parameter(Mandatory)][string]$Godot,[Parameter(Mandatory)][string]$Place,[Parameter(Mandatory)][string]$Tag,[string]$Views='all',[string]$Weather='')
$project=(Resolve-Path "$PSScriptRoot/../../..").Path
$out=Join-Path (Split-Path $project) "builds/captures/$(Get-Date -Format yyyy-MM-dd)-$Place-$Tag"
New-Item -ItemType Directory -Force $out | Out-Null
$log=Join-Path $out 'look.log'
$rest=@('--path',$project,'--rendering-method','forward_plus','--audio-driver','Dummy','--resolution','1920x1080','--script','res://tools/scenery/look/look.gd','++',$out.Replace('\','/'),$Tag,$Place,$Views)
if($Weather){$rest+=$Weather}
& pwsh -NoProfile -File "$project/tools/hidden.ps1" 115 $log $Godot @rest
Select-String -Path $log -Pattern '^LOOK|ERROR' | ForEach-Object Line
