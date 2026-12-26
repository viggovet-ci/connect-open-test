param([Parameter(Mandatory)][string[]]$Files)
$ErrorActionPreference = 'Stop'
foreach ($file in $Files) {
    $signature = Get-AuthenticodeSignature -LiteralPath $file
    if ($signature.Status -ne 'Valid' -or
        $signature.SignerCertificate.GetNameInfo('SimpleName', $false) -cne 'viggoVet Inc.') {
        throw "Invalid Connect signature on $file"
    }
    Write-Output "Valid Connect Authenticode signature on $file"
}
