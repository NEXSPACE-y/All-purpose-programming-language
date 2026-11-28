@{
    Name = 'PHP'
    CliContextCapabilities = @('source-body-v1','script-arguments-v1','initial-ini-v1','source-tags-v1')
    Run = {
        # -PhpDiagnostics: report an uncaught PHP exception the way the PHP CLI does (text on the
        # output stream) instead of surfacing it as a PowerShell error. Default behaviour is unchanged.
        param([string]$Code, [switch]$PhpDiagnostics, [System.Collections.IDictionary]$CliContext = $null, [object]$NativeContext = $null)
        $isCli = $null -ne $CliContext
        if ($isCli) {
            $CliContext['ExitCode'] = [long]0
            $CliContext['Terminated'] = $false
            $CliContext['TerminationReason'] = $null
            [void]$CliContext.Remove('CompileError')
        }
        $ErrorActionPreference = 'Stop'
        $allPhpSelfRunBlock = if ($MyInvocation.MyCommand.PSObject.Properties['ScriptBlock']) { $MyInvocation.MyCommand.ScriptBlock } else { $MyInvocation.MyCommand }
        $phpAdapterDir = ''
        if ($null -ne $allPhpSelfRunBlock -and $allPhpSelfRunBlock.PSObject.Properties['File'] -and -not [string]::IsNullOrEmpty([string]$allPhpSelfRunBlock.File)) {
            $phpAdapterDir = [System.IO.Path]::GetDirectoryName([string]$allPhpSelfRunBlock.File)
        } elseif (-not [string]::IsNullOrEmpty([string]$PSScriptRoot)) {
            $phpAdapterDir = [string]$PSScriptRoot
        }
        $modDir = if (-not [string]::IsNullOrEmpty($phpAdapterDir)) { [System.IO.Path]::Combine($phpAdapterDir, 'php_adapter') } else { '' }
        if ([string]::IsNullOrEmpty($modDir) -or -not [System.IO.Directory]::Exists($modDir)) {
            $altParent = if (-not [string]::IsNullOrEmpty($phpAdapterDir)) { [System.IO.Path]::GetDirectoryName($phpAdapterDir) } else { '' }
            $altDir = if (-not [string]::IsNullOrEmpty($altParent)) { [System.IO.Path]::Combine([System.IO.Path]::Combine($altParent, 'package'), 'php_adapter') } else { '' }
            if (-not [string]::IsNullOrEmpty($altDir) -and [System.IO.Directory]::Exists($altDir)) {
                $modDir = $altDir
            }
        }
        if ([string]::IsNullOrEmpty($modDir) -or -not [System.IO.Directory]::Exists($modDir)) {
            throw ("ALL PHP: missing php_adapter module directory under " + $phpAdapterDir)
        }
        if ($null -eq $script:ALLPhpModuleCacheV1) {
            $script:ALLPhpModuleCacheV1 = @{}
        }
        if (-not $script:ALLPhpModuleCacheV1.ContainsKey($modDir)) {
            $modFiles = [System.IO.Directory]::GetFiles($modDir, '*.ps1')
            [System.Array]::Sort($modFiles, [System.StringComparer]::Ordinal)
            if ($modFiles.Length -eq 0) {
                throw ("ALL PHP: no modules found in " + $modDir)
            }
            $compiledMods = [System.Collections.Generic.List[scriptblock]]::new($modFiles.Length)
            foreach ($mf in $modFiles) {
                $rawModText = [System.IO.File]::ReadAllText($mf, [System.Text.Encoding]::UTF8).TrimStart([char]0xFEFF)
                [void]$compiledMods.Add([scriptblock]::Create($rawModText))
            }
            $script:ALLPhpModuleCacheV1[$modDir] = $compiledMods.ToArray()
        }
        foreach ($allPhpModBlock in $script:ALLPhpModuleCacheV1[$modDir]) {
            . $allPhpModBlock
        }
    }
}
