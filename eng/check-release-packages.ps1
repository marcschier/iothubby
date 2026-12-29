param(
    [Parameter(Mandatory)]
    [string] $PackageDirectory,
    [Parameter(Mandatory)]
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string] $Version
)

$ErrorActionPreference = 'Stop'
$packageIds = 'IoTHubby', 'IoTHubby.Edge'
$frameworks = 'netstandard2.0', 'netstandard2.1', 'net8.0', 'net9.0', 'net10.0', 'net11.0'
$packages = Get-ChildItem -LiteralPath $PackageDirectory -File -Filter '*.nupkg'
$expected = foreach ($id in $packageIds) { "$id.$Version.nupkg" }
if (Compare-Object $expected @($packages | ForEach-Object Name)) {
    throw "Expected packages: $($expected -join ', '); found: $($packages.Name -join ', ')."
}

foreach ($id in $packageIds) {
    $path = Join-Path $PackageDirectory "$id.$Version.nupkg"
    $archive = [System.IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $path).Path)
    try {
        $nuspec = $archive.GetEntry("$id.nuspec")
        if ($null -eq $nuspec) {
            throw "$path is missing $id.nuspec."
        }
        $reader = [System.IO.StreamReader]::new($nuspec.Open())
        try {
            $metadata = ([xml] $reader.ReadToEnd()).package.metadata
            if ($metadata.id -cne $id -or $metadata.version -cne $Version) {
                throw "$path declares $($metadata.id) $($metadata.version); expected $id $Version."
            }
        } finally {
            $reader.Dispose()
        }

        $assemblies = @($archive.Entries.FullName | Where-Object { $_ -clike "lib/*/$id.dll" })
        $expectedAssemblies = foreach ($framework in $frameworks) { "lib/$framework/$id.dll" }
        if (Compare-Object $expectedAssemblies $assemblies -CaseSensitive) {
            throw "$path should contain $($expectedAssemblies -join ', '); found $($assemblies -join ', ')."
        }
        Write-Host "Verified $id $Version`: $($frameworks -join ', ')"
    } finally {
        $archive.Dispose()
    }
}
