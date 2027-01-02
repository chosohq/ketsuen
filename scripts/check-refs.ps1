$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
foreach ($cluster in 4096, 65536) {
    $base = Join-Path $env:RUNNER_TEMP ([guid]::NewGuid().ToString())
    $image = "$base.vhdx"
    $script = "$base.txt"
    try {
        "create vdisk file=`"$image`" maximum=4096 type=expandable" | Set-Content -Encoding ascii $script
        diskpart.exe /s $script
        $mount = Mount-DiskImage -ImagePath $image -NoDriveLetter -PassThru
        $disk = $mount | Get-Disk
        if (@($disk).Count -ne 1 -or $disk.IsBoot -or $disk.IsSystem -or $disk.PartitionStyle -ne 'RAW' -or
            $disk.Size -ne 4GB -or $mount.ImagePath -ne $image -or $disk.BusType -ne 'File Backed Virtual') {
            throw 'Expected a new, empty file-backed test disk'
        }
        $part = $disk | Initialize-Disk -PartitionStyle GPT -PassThru | New-Partition -UseMaximumSize -AssignDriveLetter
        $volume = $part | Format-Volume -FileSystem ReFS -AllocationUnitSize $cluster -Confirm:$false
        if ($volume.FileSystem -ne 'ReFS' -or $volume.AllocationUnitSize -ne $cluster -or !$part.DriveLetter) {
            throw 'Unexpected ReFS geometry'
        }
        $volume | Format-List DriveLetter,FileSystem,AllocationUnitSize
        $env:KETSUEN_TEST_DIR = "$($part.DriveLetter):\"
        & "$env:RUNNER_TEMP\refs-runner.exe" --refs
    } finally {
        Remove-Item Env:KETSUEN_TEST_DIR -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $image) {
            if ((Get-DiskImage -ImagePath $image).Attached) { Dismount-DiskImage -ImagePath $image }
            Remove-Item -LiteralPath $image
        }
        Remove-Item -LiteralPath $script -ErrorAction SilentlyContinue
    }
}
