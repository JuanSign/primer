<#
Builds the primer PDFs with LuaLaTeX.

  .\build.ps1                              build every topic
  .\build.ps1 -Tex "<path>\main.tex"       build one topic

A topic is any folder holding main.tex, at any depth under _latex:
    _latex\Data Structures\Segment Trees\00_Segment Tree\main.tex
Its PDF is published to the mirrored path outside _latex:
    Data Structures\Segment Trees\00_Segment Tree.pdf

_latex is put on LaTeX's search path, so every topic loads the shared style
with \input{preamble} no matter how deep it sits.

Auxiliary files go to a temp folder (outside OneDrive, which can lock them
mid-build). VS Code's LaTeX Workshop calls this script with -OutDir so its
PDF preview finds the output.
#>
param(
    [string]$Tex,
    [string]$OutDir
)
$ErrorActionPreference = 'Stop'

# The nearest folder named _latex above a topic holds preamble.tex; its parent
# is where the PDFs are published.
function Find-LatexRoot([string]$dir) {
    $d = $dir
    while ($d) {
        if ((Split-Path $d -Leaf) -eq '_latex') { return $d }
        $d = Split-Path $d -Parent
    }
    throw "No _latex folder above $dir"
}

function Build-Topic([string]$texPath, [string]$outDir) {
    $texPath   = [IO.Path]::GetFullPath((Resolve-Path -LiteralPath $texPath).ProviderPath)
    $topicDir  = Split-Path $texPath -Parent
    $latexRoot = Find-LatexRoot $topicDir
    $rel       = $topicDir.Substring($latexRoot.Length + 1)   # Data Structures\Segment Trees\...
    $target    = Join-Path (Split-Path $latexRoot -Parent) "$rel.pdf"

    if (-not $outDir) {
        $safe   = ($rel -replace '[^A-Za-z0-9]+', '-').Trim('-')
        $outDir = Join-Path $env:TEMP "primer-build\$safe"
    }
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null

    # The trailing ';' keeps LaTeX's normal search path after ours.
    $env:TEXINPUTS = ($latexRoot -replace '\\', '/') + ';'

    # latexmk writes routine messages to stderr; Windows PowerShell 5.1 would
    # treat those as errors, so pass them through as plain text instead.
    Push-Location -LiteralPath $topicDir
    $ErrorActionPreference = 'Continue'
    try {
        & latexmk -lualatex -synctex=1 -interaction=nonstopmode -file-line-error `
            "-outdir=$outDir" (Split-Path $texPath -Leaf) 2>&1 | ForEach-Object { "$_" }
        if ($LASTEXITCODE -ne 0) { throw "Build failed: $rel" }
    } finally {
        $ErrorActionPreference = 'Stop'
        Pop-Location
    }

    $pdf = Join-Path $outDir ([IO.Path]::GetFileNameWithoutExtension($texPath) + '.pdf')
    New-Item -ItemType Directory -Force -Path (Split-Path $target -Parent) | Out-Null
    Copy-Item -LiteralPath $pdf -Destination $target -Force
    Write-Host "Published: $target"
}

if ($Tex) {
    Build-Topic $Tex $OutDir
} else {
    Get-ChildItem -LiteralPath $PSScriptRoot -Recurse -Filter main.tex |
        ForEach-Object { Build-Topic $_.FullName $null }
}
