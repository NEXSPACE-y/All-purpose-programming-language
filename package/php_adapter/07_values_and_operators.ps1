        function Get-AllLanguageAdapter {
            $ctx = Ensure-AllPolyglotContext
            if ($null -ne $ctx.AllAdapter) { return $ctx.AllAdapter }
            $candidates = @(
                $(if (-not [string]::IsNullOrEmpty($phpAdapterDir)) { Join-Path $phpAdapterDir 'ALL_v1_0_adapter.ps1' } else { $null }),
                $(if (-not [string]::IsNullOrEmpty($phpAdapterDir)) { Join-Path $phpAdapterDir 'all.ps1' } else { $null }),
                'D:\ALL\package\ALL_v1_0_adapter.ps1',
                'D:\ALL\languages\all.ps1',
                'C:\Users\rinpa\ALL\languages\all.ps1'
            )
            foreach ($c in $candidates) {
                if (-not [string]::IsNullOrEmpty($c) -and [IO.File]::Exists($c)) {
                    $ctx.AllAdapter = (& $c)
                    return $ctx.AllAdapter
                }
            }
            throw 'ALL PHP Polyglot Error: ALL language adapter (ALL_v1_0_adapter.ps1) not found'
        }
        function Invoke-PhpPolyglotAllCode([string]$allSource, [string]$sourceFilePath = '') {
            Sync-PhpStateToPolyglot
            $adapter = Get-AllLanguageAdapter
            $oldSourceEnv = [Environment]::GetEnvironmentVariable('ALL_SOURCE_FILE', 'Process')
            $oldRootEnv = [Environment]::GetEnvironmentVariable('ALL_MODULE_ROOT', 'Process')
            try {
                if (-not [string]::IsNullOrEmpty($sourceFilePath)) {
                    [Environment]::SetEnvironmentVariable('ALL_SOURCE_FILE', $sourceFilePath, 'Process')
                    $dir = [IO.Path]::GetDirectoryName($sourceFilePath)
                    if (-not [string]::IsNullOrEmpty($dir)) {
                        [Environment]::SetEnvironmentVariable('ALL_MODULE_ROOT', $dir, 'Process')
                    }
                }
                $sw = [System.IO.StringWriter]::new()
                $oldOut = [Console]::Out
                $errSw = [System.IO.StringWriter]::new()
                $oldErr = [Console]::Error
                try {
                    [Console]::SetOut($sw)
                    [Console]::SetError($errSw)
                    [void](& $adapter.Run $allSource)
                } finally {
                    [Console]::SetOut($oldOut)
                    [Console]::SetError($oldErr)
                }
                $capturedText = $sw.ToString()
                if ($capturedText.Length -gt 0) {
                    Write-PhpBytes (To-PhpBytes $capturedText)
                }
                $capturedErr = $errSw.ToString()
                if ($capturedErr.Length -gt 0) {
                    Write-PhpBytes (To-PhpBytes $capturedErr) $true
                }
            } finally {
                [Environment]::SetEnvironmentVariable('ALL_SOURCE_FILE', $oldSourceEnv, 'Process')
                [Environment]::SetEnvironmentVariable('ALL_MODULE_ROOT', $oldRootEnv, 'Process')
            }
            Sync-PolyglotToPhpState
            return [long]1
        }
        function Test-PhpPolyglotAllFunction([string]$name) {
            if ($name -in @('sql_query','sql_exec','sql_migrate','sql_transaction','kv_put','kv_get','kv_delete','kv_keys')) { return $true }
            if ($null -eq $global:AllPolyglotContext) { return $false }
            $ctx = $global:AllPolyglotContext
            $normalized = $name.TrimStart('\').Replace('\', '::')
            if ($ctx.AllFunctions.ContainsKey($normalized) -or $ctx.AllFunctions.ContainsKey($name)) { return $true }
            return $false
        }
        function Invoke-PhpPolyglotAllFunction([string]$name, $callArgs) {
            $ctx = Ensure-AllPolyglotContext
            Sync-PhpStateToPolyglot
            $normalized = $name.TrimStart('\').Replace('\', '::')
            $allArgs = [System.Collections.Generic.List[object]]::new()
            foreach ($a in @($callArgs)) {
                [void]$allArgs.Add((Convert-PhpValueToAllPolyglot $a))
            }
            $targetName = if ($ctx.AllFunctions.ContainsKey($normalized)) { $normalized } else { $name }
            $ctx.PendingAllCall = [pscustomobject]@{
                Name = $targetName
                Args = @($allArgs.ToArray())
            }
            $ctx.PendingAllResult = $null
            [void](Invoke-PhpPolyglotAllCode '')
            $res = $ctx.PendingAllResult
            $ctx.PendingAllResult = $null
            return (Convert-AllPolyglotValueToPhp $res)
        }
        function Get-PhpDiagnosticStringLimit {
            $limit=[long]15
            if ($state.Ini.ContainsKey('zend.exception_string_param_max_len')) {
                $configured=Get-PhpHostText (To-PhpBytes $state.Ini['zend.exception_string_param_max_len'])
                $parsed=[long]0
                if ([long]::TryParse($configured,[Globalization.NumberStyles]::Integer,[Globalization.CultureInfo]::InvariantCulture,[ref]$parsed) -and $parsed -ge 0) { $limit=$parsed }
            }
            return $limit
        }
        function Format-PhpDiagnosticString($value,[long]$limit) {
            $bytes=To-PhpBytes $value
            $take=[Math]::Min($bytes.LongLength,$limit)
            $text=[Text.StringBuilder]::new()
            [void]$text.Append("'")
            for($offset=[long]0;$offset-lt$take;$offset++) {
                $byte=$bytes.GetByte($offset)
                switch([int]$byte) {
                    9 { [void]$text.Append('\t') }
                    10 { [void]$text.Append('\n') }
                    11 { [void]$text.Append('\v') }
                    12 { [void]$text.Append('\f') }
                    13 { [void]$text.Append('\r') }
                    27 { [void]$text.Append('\e') }
                    92 { [void]$text.Append('\\') }
                    default {
                        if($byte-lt32-or$byte-ge127) { [void]$text.Append('\x'+$byte.ToString('X2',[Globalization.CultureInfo]::InvariantCulture)) }
                        else { [void]$text.Append([char]$byte) }
                    }
                }
            }
            if($bytes.LongLength-gt$take) { [void]$text.Append('...') }
            [void]$text.Append("'")
            return $text.ToString()
        }
        function Format-PhpTraceArgument($value) {
            if ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and
                $value.PhpType -ceq 'named_argument') {
                return ([string]$value.Name + ': ' + (Format-PhpTraceArgument $value.Value))
            }
            if ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and
                $value.PhpType -ceq 'refargument') {
                $value = $value.Cell
            }
            if (Is-PhpRefCell $value) { $value = $value.Value }
            if ($null -eq $value) { return 'NULL' }
            if ($value -is [bool]) { if ($value) { return 'true' }; return 'false' }
            if ($value -is [long]) { return $value.ToString([System.Globalization.CultureInfo]::InvariantCulture) }
            if ($value -is [double]) {
                $ftStr = Format-PhpFloat $value 0
                if ($ftStr -cnotmatch '[\.E]' -and $ftStr -cne 'NAN' -and $ftStr -cnotmatch 'INF$') { $ftStr += '.0' }
                return $ftStr
            }
            if (Is-PhpStringValue $value) { return (Format-PhpDiagnosticString $value (Get-PhpDiagnosticStringLimit)) }
            if (Is-PhpArray $value) { return 'Array' }
            if (Is-PhpObject $value) {
                if ($value.PSObject.Properties['EnumCase'] -and -not [string]::IsNullOrEmpty([string]$value.EnumCase)) {
                    return ((Format-PhpClassDisplayName $value.Class) + '::' + $value.EnumCase)
                }
                return ('Object(' + (Format-PhpClassDisplayName $value.Class) + ')')
            }
            if ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -in @('closure','first_class_callable')) {
                return 'Object(Closure)'
            }
            return 'Object'
        }
        function Test-PhpFrameArgIsSensitive($pDefs, [int]$argIdx) {
            if ($null -eq $pDefs -or $pDefs.Count -eq 0) { return $false }
            $targetParam = $null
            if ($argIdx -lt $pDefs.Count -and -not [bool]$pDefs[$argIdx].Variadic) {
                $targetParam = $pDefs[$argIdx]
            } elseif ($pDefs.Count -ge 1 -and [bool]$pDefs[$pDefs.Count - 1].Variadic -and $argIdx -ge ($pDefs.Count - 1)) {
                $targetParam = $pDefs[$pDefs.Count - 1]
            }
            if ($null -ne $targetParam -and $targetParam.PSObject.Properties['Attributes'] -and $null -ne $targetParam.Attributes) {
                foreach ($pAttr in @($targetParam.Attributes)) {
                    if (Test-PhpNameEqual ([string]$pAttr.Name).TrimStart([char]92) 'SensitiveParameter') { return $true }
                }
            }
            return $false
        }
        function New-PhpSensitiveParameterValueObject($origVal) {
            Ensure-PhpPrelude
            $innerVal = $origVal
            if ($null -ne $innerVal -and $innerVal.PSObject.Properties['PhpType'] -and $innerVal.PhpType -ceq 'refargument') {
                $innerVal = $innerVal.Cell.Value
            }
            if (Is-PhpRefCell $innerVal) { $innerVal = $innerVal.Value }
            if ($null -ne $innerVal -and (Is-PhpArray $innerVal)) {
                $innerVal = Copy-PhpValue $innerVal
            }
            $spObj = [pscustomobject]@{
                PhpType='object'; Id=(New-PhpObjectId); Class='SensitiveParameterValue'
                Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                PrivateProps=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                UnsetProps=[System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            }
            $spObj.Props['value'] = $innerVal
            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($spObj) }
            return $spObj
        }
        function Format-PhpStackTrace {
            $sb = [System.Text.StringBuilder]::new()
            $index = 0
            for ($i = $state.CallStack.Count - 1; $i -ge 0; $i--) {
                $frame = $state.CallStack[$i]
                $parts = [System.Collections.Generic.List[string]]::new()
                $includeArguments=$true
                if($state.Ini.ContainsKey('zend.exception_ignore_args')) {
                    $setting=ConvertTo-PhpAsciiLower (Get-PhpHostText (To-PhpBytes $state.Ini['zend.exception_ignore_args']))
                    $includeArguments=$setting -cin @('','0','off','false','no','none')
                }
                if($includeArguments) {
                    $argIdx = 0
                    $pDefs = if ($frame.PSObject.Properties['ParamDefs'] -and $null -ne $frame.ParamDefs) { @($frame.ParamDefs) } else { @() }
                    foreach ($item in $frame.Args) {
                        $isSens = Test-PhpFrameArgIsSensitive $pDefs $argIdx
                        if ($isSens) {
                            if ($null -ne $item -and $item.PSObject.Properties['PhpType'] -and $item.PhpType -ceq 'named_argument') {
                                [void]$parts.Add(([string]$item.Name + ': Object(SensitiveParameterValue)'))
                            } else {
                                [void]$parts.Add('Object(SensitiveParameterValue)')
                            }
                        } else {
                            [void]$parts.Add((Format-PhpTraceArgument $item))
                        }
                        $argIdx++
                    }
                }
                $frameDispName = [string]$frame.Name
                $nulIdx = $frameDispName.IndexOf([char]0)
                if ($nulIdx -ge 0) {
                    $sepIdx = $frameDispName.IndexOf('->', $nulIdx)
                    $colIdx = $frameDispName.IndexOf('::', $nulIdx)
                    if ($colIdx -ge 0 -and ($sepIdx -lt 0 -or $colIdx -lt $sepIdx)) { $sepIdx = $colIdx }
                    if ($sepIdx -ge 0) { $frameDispName = $frameDispName.Substring(0, $nulIdx) + $frameDispName.Substring($sepIdx) }
                    else { $frameDispName = $frameDispName.Substring(0, $nulIdx) }
                }
                $isInternalFrame=($frame.PSObject.Properties['IsInternalCallback'] -and [bool]$frame.IsInternalCallback)
                if ($isInternalFrame) {
                    [void]$sb.Append('#' + $index + ' [internal function]: ' +
                        $frameDispName + '(' + [string]::Join(', ', $parts.ToArray()) + ")`n")
                } else {
                    $framePath=if($frame.PSObject.Properties['SourcePath']){[string]$frame.SourcePath}else{$state.ScriptName}
                    [void]$sb.Append('#' + $index + ' ' + $framePath + '(' + $frame.Line + '): ' +
                        $frameDispName + '(' + [string]::Join(', ', $parts.ToArray()) + ")`n")
                }
                $index++
            }
            [void]$sb.Append('#' + $index + ' {main}')
            return $sb.ToString()
        }
        function Get-PhpExpandedTraceFrames {
            $expanded = [System.Collections.Generic.List[object]]::new()
            for ($i = $state.CallStack.Count - 1; $i -ge 0; $i--) {
                $frame = $state.CallStack[$i]
                [void]$expanded.Add($frame)
                if ($frame.PSObject.Properties['YieldFromParentChain'] -and $null -ne $frame.YieldFromParentChain) {
                    $pChain = $frame.YieldFromParentChain
                    $endIdx = [int]$frame.YieldFromParentEndIdx
                    for ($pi = $endIdx; $pi -ge 0; $pi--) {
                        $pGen = $pChain[$pi]
                        $pInfo = Get-PhpGeneratorFrameDisplayInfo $pGen
                        if ($pi -eq 0) {
                            $pLine = [long]$frame.YieldFromOuterLine
                            $pSrc = [string]$frame.YieldFromOuterSource
                            $pInternal = [bool]$frame.YieldFromOuterInternal
                        } else {
                            $upGen = $pChain[$pi - 1]
                            $upInfo = Get-PhpGeneratorFrameDisplayInfo $upGen
                            $pLine = if ($null -ne $upGen.GeneratorState.Delegate) { [long]$upGen.GeneratorState.Delegate.YieldFromLine } else { [long]$frame.YieldFromOuterLine }
                            $pSrc = $upInfo.SourcePath
                            $pInternal = $false
                        }
                        [void]$expanded.Add([pscustomobject]@{
                            Name = $pInfo.Name; Line = $pLine; SourcePath = $pSrc; Args = $pInfo.Args; Object = $pInfo.Object
                            IsUserFrame = $true; IsInternalCallback = $pInternal; PassedArgs = $pInfo.Args; ParamNames = $pInfo.ParamNames
                        })
                    }
                }
            }
            return ,$expanded
        }
        function Build-PhpStackTraceArray([long]$opts = 1, [long]$lim = 0) {
            $out = New-PhpArray
            $frames = Get-PhpExpandedTraceFrames
            foreach ($frame in $frames) {
                if ($lim -gt 0 -and $out.Items.Count -ge $lim) { break }
                $entry = New-PhpArray
                $isInternalFrame = ($frame.PSObject.Properties['IsInternalCallback'] -and [bool]$frame.IsInternalCallback)
                if (-not $isInternalFrame) {
                    $fPath = if ($frame.PSObject.Properties['SourcePath']) { [string]$frame.SourcePath } else { $state.ScriptName }
                    Set-PhpArrayItem $entry 'file' (To-PhpBytes $fPath) $false
                    Set-PhpArrayItem $entry 'line' ([long]$frame.Line) $false
                }
                $rawName = [string]$frame.Name
                $nulIdx = $rawName.IndexOf([char]0)
                if ($nulIdx -ge 0) {
                    $sepIdx = $rawName.IndexOf('->', $nulIdx)
                    $colIdx = $rawName.IndexOf('::', $nulIdx)
                    if ($colIdx -ge 0 -and ($sepIdx -lt 0 -or $colIdx -lt $sepIdx)) { $sepIdx = $colIdx }
                    if ($sepIdx -ge 0) { $rawName = $rawName.Substring(0, $nulIdx) + $rawName.Substring($sepIdx) }
                    else { $rawName = $rawName.Substring(0, $nulIdx) }
                }
                if ($rawName -cmatch '^(.+?)(->|::)([^:>]+)$') {
                    $btCls = $matches[1]
                    $btType = $matches[2]
                    $btFn = $matches[3]
                    Set-PhpArrayItem $entry 'function' (To-PhpBytes $btFn) $false
                    Set-PhpArrayItem $entry 'class' (To-PhpBytes $btCls) $false
                    if (($opts -band 1) -ne 0 -and $btType -ceq '->' -and $frame.PSObject.Properties['Object'] -and $null -ne $frame.Object) {
                        Set-PhpArrayItem $entry 'object' $frame.Object $false
                    }
                    Set-PhpArrayItem $entry 'type' (To-PhpBytes $btType) $false
                } else {
                    Set-PhpArrayItem $entry 'function' (To-PhpBytes $rawName) $false
                }
                if (($opts -band 2) -eq 0 -and $rawName -cne 'eval') {
                    $argsArr = New-PhpArray
                    $pDefs = if ($frame.PSObject.Properties['ParamDefs'] -and $null -ne $frame.ParamDefs) { @($frame.ParamDefs) } else { @() }
                    $hasLocals = ($frame.PSObject.Properties['LocalVars'] -and $null -ne $frame.LocalVars)
                    $argIdx = 0
                    foreach ($a in @($frame.Args)) {
                        $isSens = Test-PhpFrameArgIsSensitive $pDefs $argIdx
                        if ($null -ne $a -and $a.PSObject.Properties['PhpType'] -and $a.PhpType -ceq 'named_argument') {
                            $av = $a.Value
                            if ($isSens) {
                                Set-PhpArrayItem $argsArr ([string]$a.Name) (New-PhpSensitiveParameterValueObject $av) $false
                            } else {
                                if ($null -ne $av -and $av.PSObject.Properties['PhpType'] -and $av.PhpType -ceq 'refargument') { $av = $av.Cell.Value }
                                if (Is-PhpRefCell $av) { $av = $av.Value }
                                Set-PhpArrayItem $argsArr ([string]$a.Name) (Copy-PhpValue $av) $false
                            }
                            $argIdx++
                            continue
                        }
                        if ($isSens) {
                            Set-PhpArrayItem $argsArr $null (New-PhpSensitiveParameterValueObject $a) $true
                        } elseif ($hasLocals -and $argIdx -lt $pDefs.Count -and -not [bool]$pDefs[$argIdx].Variadic) {
                            $pName = [string]$pDefs[$argIdx].Name
                            if ($frame.LocalVars.ContainsKey($pName)) {
                                $av = $frame.LocalVars[$pName]
                                if ($null -ne $av -and $av.PSObject.Properties['PhpType'] -and $av.PhpType -ceq 'refargument') { $av = $av.Cell.Value }
                                if (Is-PhpRefCell $av) { $av = $av.Value }
                                Set-PhpArrayItem $argsArr $null (Copy-PhpValue $av) $true
                            } else {
                                $av = $a
                                if ($null -ne $av -and $av.PSObject.Properties['PhpType'] -and $av.PhpType -ceq 'refargument') { $av = $av.Cell.Value }
                                if (Is-PhpRefCell $av) { $av = $av.Value }
                                Set-PhpArrayItem $argsArr $null (Copy-PhpValue $av) $true
                            }
                        } else {
                            $av = $a
                            if ($null -ne $av -and $av.PSObject.Properties['PhpType'] -and $av.PhpType -ceq 'refargument') { $av = $av.Cell.Value }
                            if (Is-PhpRefCell $av) { $av = $av.Value }
                            Set-PhpArrayItem $argsArr $null (Copy-PhpValue $av) $true
                        }
                        $argIdx++
                    }
                    Set-PhpArrayItem $entry 'args' $argsArr $false
                }
                Set-PhpArrayItem $out $null $entry $true
            }
            return $out
        }
        function Resolve-PhpAggregateIterator($obj) {
            $curr = $obj
            while ($state.PreludeLoaded -and (Test-PhpInstanceOf $curr.Class 'IteratorAggregate') -and -not (Test-PhpInstanceOf $curr.Class 'Iterator')) {
                $aggClass = [string]$curr.Class
                $curr = Invoke-PhpMethod $curr 'getIterator' @()
                if (-not (Is-PhpObject $curr) -or (-not ($curr.Class -ieq 'Generator') -and -not (Test-PhpInstanceOf $curr.Class 'Traversable'))) {
                    Throw-PhpError 'Exception' ('Objects returned by ' + $aggClass + '::getIterator() must be traversable or implement interface Iterator') 'ALL PHP: Objects returned by IteratorAggregate::getIterator() must be traversable'
                }
            }
            return $curr
        }
        function Get-PhpThrowableRootClass($object) {
            if ($null -eq $object -or -not (Is-PhpObject $object)) { return $null }
            if (Test-PhpInstanceOf $object.Class 'Exception') { return 'Exception' }
            if (Test-PhpInstanceOf $object.Class 'Error') { return 'Error' }
            return $null
        }
        function Get-PhpThrowablePrivateProp($object, [string]$propName) {
            if ($null -eq $object -or -not (Is-PhpObject $object)) { return $null }
            $hasProp = {
                param($dict, [string]$key)
                if ($null -eq $dict) { return $false }
                if ($dict -is [System.Collections.Specialized.OrderedDictionary]) { return $dict.Contains($key) }
                return $dict.ContainsKey($key)
            }
            $rootCls = Get-PhpThrowableRootClass $object
            if ($null -ne $rootCls) {
                $privKey = $rootCls + '::' + $propName
                if ((& $hasProp $object.PrivateProps $privKey)) {
                    $pv = $object.PrivateProps[$privKey]
                    if (Is-PhpRefCell $pv) { return $pv.Value }
                    return $pv
                }
                if ((Test-PhpNameEqual $rootCls $object.Class) -and (& $hasProp $object.Props $propName)) {
                    $pv = $object.Props[$propName]
                    if (Is-PhpRefCell $pv) { return $pv.Value }
                    return $pv
                }
            }
            if ((& $hasProp $object.Props $propName)) {
                $pv = $object.Props[$propName]
                if (Is-PhpRefCell $pv) { return $pv.Value }
                return $pv
            }
            return $null
        }
        function Set-PhpThrowablePrivateProp($object, [string]$propName, $value) {
            if ($null -eq $object -or -not (Is-PhpObject $object)) { return }
            $rootCls = Get-PhpThrowableRootClass $object
            if ($null -ne $rootCls) {
                $privKey = $rootCls + '::' + $propName
                if (-not (Test-PhpNameEqual $rootCls $object.Class) -or ($null -ne $object.PrivateProps -and $object.PrivateProps.ContainsKey($privKey))) {
                    if ($null -ne $object.PrivateProps) {
                        $object.PrivateProps[$privKey] = $value
                        return
                    }
                }
            }
            $object.Props[$propName] = $value
        }
        function Format-PhpTraceArrayToString($traceArr) {
            if (-not (Is-PhpArray $traceArr)) { return '#0 {main}' }
            $includeArguments = $true
            if ($state.Ini.ContainsKey('zend.exception_ignore_args')) {
                $setting = ConvertTo-PhpAsciiLower (Get-PhpHostText (To-PhpBytes $state.Ini['zend.exception_ignore_args']))
                $includeArguments = ($setting -cin @('','0','off','false','no','none'))
            }
            $sb = [System.Text.StringBuilder]::new()
            $index = 0
            $frameNo = 0
            foreach ($tk in $traceArr.Items.Keys) {
                $curFrameNo = $frameNo
                $frameNo++
                $entry = $traceArr.Items[$tk]
                if (Is-PhpRefCell $entry) { $entry = $entry.Value }
                if (-not (Is-PhpArray $entry)) {
                    Write-PhpDiagnostic 2 ('Expected array for frame ' + $curFrameNo)
                    continue
                }
                $eMap = @{}
                foreach ($ek in $entry.Items.Keys) {
                    $eMap[(Get-PhpKeyHostText $ek)] = $entry.Items[$ek]
                }
                $locHeader = '[internal function]'
                if ($eMap.ContainsKey('file')) {
                    $fVal = $eMap['file']; if (Is-PhpRefCell $fVal) { $fVal = $fVal.Value }
                    if (Is-PhpStringValue $fVal) {
                        $fText = Get-PhpHostText $fVal
                        if ($eMap.ContainsKey('line')) {
                            $lVal = $eMap['line']; if (Is-PhpRefCell $lVal) { $lVal = $lVal.Value }
                            if ($lVal -is [long] -or $lVal -is [double]) {
                                $locHeader = $fText + '(' + ([long]$lVal) + ')'
                            } elseif (Is-PhpStringValue $lVal) {
                                $locHeader = $fText + '(' + (Get-PhpHostText $lVal) + ')'
                            } else {
                                $locHeader = $fText
                            }
                        } else {
                            $locHeader = $fText
                        }
                    } else {
                        Write-PhpDiagnostic 2 'File name is not a string'
                        $locHeader = '[unknown file]'
                    }
                }
                $fnDisp = ''
                foreach ($partName in @('class','type','function')) {
                    if ($eMap.ContainsKey($partName)) {
                        $pv = $eMap[$partName]; if (Is-PhpRefCell $pv) { $pv = $pv.Value }
                        if (Is-PhpStringValue $pv) {
                            $fnDisp += Get-PhpHostText $pv
                        } else {
                            Write-PhpDiagnostic 2 ('Value for ' + $partName + ' is not a string')
                            $fnDisp += '[unknown]'
                        }
                    }
                }
                $parts = [System.Collections.Generic.List[string]]::new()
                if ($includeArguments -and $eMap.ContainsKey('args')) {
                    $argsVal = $eMap['args']
                    if (Is-PhpRefCell $argsVal) { $argsVal = $argsVal.Value }
                    if (Is-PhpArray $argsVal) {
                        foreach ($ak in $argsVal.Items.Keys) {
                            $av = $argsVal.Items[$ak]
                            if (Is-PhpRefCell $av) { $av = $av.Value }
                            if ($ak.IsInteger) {
                                [void]$parts.Add((Format-PhpTraceArgument $av))
                            } else {
                                [void]$parts.Add((Get-PhpKeyHostText $ak) + ': ' + (Format-PhpTraceArgument $av))
                            }
                        }
                    } else {
                        Write-PhpDiagnostic 2 'args element is not an array'
                    }
                }
                [void]$sb.Append('#' + $index + ' ' + $locHeader + ': ' + $fnDisp + '(' + [string]::Join(', ', $parts.ToArray()) + ")`n")
                $index++
            }
            [void]$sb.Append('#' + $index + ' {main}')
            return $sb.ToString()
        }
        # Called for every freshly created object: Throwables remember where they were created.
        function Initialize-PhpThrowable($object) {
            $object.Props['file'] = To-PhpBytes $state.ScriptName
            $object.Props['line'] = [long]$state.Line
            Set-PhpThrowablePrivateProp $object 'string' ([AllPhp.ByteValues.PhpBytes]::Empty)
            $traceOpts = if ($object.Class -ceq 'SodiumException' -or ($state.ContainsKey('SodiumIgnoreTraceArgs') -and [bool]$state['SodiumIgnoreTraceArgs'])) { 2 } else { 0 }
            Set-PhpThrowablePrivateProp $object 'trace' (Build-PhpStackTraceArray $traceOpts 0)
        }
        function Get-PhpThrowableString($object) {
            $builder=[AllPhp.ByteValues.PhpByteBuilder]::new()
            $previous = Get-PhpThrowablePrivateProp $object 'previous'
            if (Is-PhpObject $previous) {
                $builder.Append((Get-PhpThrowableString $previous))
                $builder.AppendUtf8("`n`nNext ")
            }
            $msgBytes = To-PhpBytes $object.Props['message']
            if ($msgBytes.Length -gt 0) {
                $builder.AppendUtf8($object.Class+': ')
                $builder.Append($msgBytes)
            } else {
                $builder.AppendUtf8($object.Class)
            }
            $locSep = ' in '
            if ($object.PSObject.Properties['DefinedSite'] -and [bool]$object.DefinedSite) {
                $msgText = $null
                if ($msgBytes.TryDecodeUtf8([ref]$msgText) -and $msgText.Contains(', called in ')) {
                    $locSep = ' and defined in '
                }
            }
            $builder.AppendUtf8($locSep);$builder.Append((To-PhpBytes $object.Props['file']))
            $builder.AppendUtf8(':');$builder.Append((To-PhpBytes $object.Props['line']))
            $builder.AppendUtf8("`nStack trace:`n")
            $traceText = Format-PhpTraceArrayToString (Get-PhpThrowablePrivateProp $object 'trace')
            $builder.AppendUtf8($traceText)
            return $builder.ToPhpBytes()
        }
        # A thrown PHP object travels inside a .NET exception. The message is what a caller that does
        # not understand PHP exceptions sees (and what the legacy regression fixtures match on).
        function Throw-PhpObject($object, [string]$legacyText = '') {
            if ($legacyText.Length -eq 0) {
                $rawCarrierMsg = if ($object.Props.ContainsKey('message')) { $object.Props['message'] } else { '' }
                if (Is-PhpRefCell $rawCarrierMsg) { $rawCarrierMsg = $rawCarrierMsg.Value }
                if ($null -eq $rawCarrierMsg -or (Is-PhpStringValue $rawCarrierMsg) -or (Is-PhpNum $rawCarrierMsg) -or $rawCarrierMsg -is [bool]) {
                    $carrierMessage = To-PhpBytes $rawCarrierMsg
                    $carrierText = $null
                    if ($carrierMessage.TryDecodeUtf8([ref]$carrierText)) {
                        $legacyText = 'ALL PHP: Uncaught ' + $object.Class + ': ' + $carrierText
                    } else {
                        # The raw PHP message is kept on the PHP object. This is
                        # only a host control carrier and never rendered to PHP.
                        $legacyText = 'ALL PHP: Uncaught ' + $object.Class + ' (raw PHP message retained)'
                    }
                } else {
                    $legacyText = 'ALL PHP: Uncaught ' + $object.Class + ' (non-string PHP message retained)'
                }
            }
            $state.ThrownSeq++
            $id = [string]$state.ThrownSeq
            $state.ThrownObjects[$id] = $object
            $signal = [System.Exception]::new($legacyText)
            $signal.Data['PhpThrowableId'] = $id
            throw $signal
        }
        function Get-PhpThrown($errorRecord) {
            $ex = $errorRecord.Exception
            while ($null -ne $ex) {
                if ($ex.Data.Contains('PhpThrowableId')) {
                    $id = [string]$ex.Data['PhpThrowableId']
                    if ($state.ThrownObjects.ContainsKey($id)) { return $state.ThrownObjects[$id] }
                }
                $ex = $ex.InnerException
            }
            return $null
        }
        function Remove-PhpCaughtThrown($errorRecord) {
            $ex = $errorRecord.Exception
            while ($null -ne $ex) {
                if ($ex.Data.Contains('PhpThrowableId')) {
                    $id = [string]$ex.Data['PhpThrowableId']
                    [void]$state.ThrownObjects.Remove($id)
                }
                $ex = $ex.InnerException
            }
        }
        # Raise a built-in PHP error from inside the interpreter.
        function Throw-PhpError([string]$className, $message, [string]$legacyText = '', [long]$errorCode = 0) {
            Ensure-PhpPrelude
            $isFastBuiltinErr = ($className -ceq 'FiberError') -or ((-not [bool]$state['HasDestructibleTracked']) -and (
                $state.Classes.ContainsKey($className) -and
                $state.Classes[$className].PSObject.Properties['IsInternalPrelude'] -and
                [bool]$state.Classes[$className].IsInternalPrelude -and
                $className -cin @(
                    'Error','TypeError','ValueError','ArgumentCountError','ArithmeticError','DivisionByZeroError','UnhandledMatchError',
                    'Exception','RuntimeException','LogicException','InvalidArgumentException','OutOfRangeException','BadMethodCallException',
                    'DomainException','LengthException','OutOfBoundsException','OverflowException','RangeException','UnderflowException','UnexpectedValueException'
                )
            ))
            if ($isFastBuiltinErr) {
                $object = [pscustomobject]@{
                    PhpType='object'; Id=(New-PhpObjectId); Class=$className
                    Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    PrivateProps=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    UnsetProps=[System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                }
                if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($object) }
                $object.Props['message'] = if ($null -eq $message) { [AllPhp.ByteValues.PhpBytes]::Empty } else { To-PhpBytes $message }
                $object.Props['code'] = [long]$errorCode
                Set-PhpThrowablePrivateProp $object 'string' ([AllPhp.ByteValues.PhpBytes]::Empty)
                Set-PhpThrowablePrivateProp $object 'previous' $null
                $pushedFastSodium = $false
                $savedFastSodium = $null
                if (($state.ContainsKey('SodiumIgnoreTraceArgs') -and [bool]$state['SodiumIgnoreTraceArgs']) -and $null -ne $state.ActiveBuiltinFrame) {
                    $savedFastSodium = $state.ActiveBuiltinFrame
                    [void]$state.CallStack.Add($savedFastSodium)
                    $state.ActiveBuiltinFrame = $null
                    $pushedFastSodium = $true
                }
                try {
                    Initialize-PhpThrowable $object
                } finally {
                    if ($pushedFastSodium) {
                        if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                        $state.ActiveBuiltinFrame = $savedFastSodium
                    }
                }
                Throw-PhpObject $object $legacyText
            }
            $errArgs = if ($errorCode -ne 0) {
                @([pscustomobject]@{ Kind='literal'; Value=$message }, [pscustomobject]@{ Kind='literal'; Value=[long]$errorCode })
            } else {
                @([pscustomobject]@{ Kind='literal'; Value=$message })
            }
            $pushedJsonBuiltin = $false
            $savedJsonBuiltin = $null
            if (($className -ceq 'JsonException' -or $className -ceq 'SodiumException' -or ($state.ContainsKey('SodiumIgnoreTraceArgs') -and [bool]$state['SodiumIgnoreTraceArgs'])) -and $null -ne $state.ActiveBuiltinFrame) {
                $savedJsonBuiltin = $state.ActiveBuiltinFrame
                [void]$state.CallStack.Add($savedJsonBuiltin)
                $state.ActiveBuiltinFrame = $null
                $pushedJsonBuiltin = $true
            }
            try {
                $object = Invoke-PhpExpr ([pscustomobject]@{
                    Kind='new'; Name=$className
                    Args=$errArgs
                })
            } finally {
                if ($pushedJsonBuiltin) {
                    if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                    $state.ActiveBuiltinFrame = $savedJsonBuiltin
                }
            }
            Throw-PhpObject $object $legacyText
        }
        function Format-PhpMatchValue($value) {
            if (Is-PhpRefCell $value) { $value = $value.Value }
            $ignoreArgs = $false
            if ($state.Ini.ContainsKey('zend.exception_ignore_args')) {
                $setting = ConvertTo-PhpAsciiLower (Get-PhpHostText (To-PhpBytes $state.Ini['zend.exception_ignore_args']))
                $ignoreArgs = ($setting -cnotin @('','0','off','false','no','none'))
            }
            if ($ignoreArgs) {
                if ($null -eq $value) { return 'of type null' }
                if ($value -is [bool]) { return 'of type bool' }
                if ($value -is [long]) { return 'of type int' }
                if ($value -is [double]) { return 'of type float' }
                if (Is-PhpStringValue $value) { return 'of type string' }
                if (Is-PhpObject $value) { return ('of type ' + (Format-PhpClassDisplayName ([string]$value.Class))) }
                return 'of type array'
            }
            if ($null -eq $value) { return 'NULL' }
            if ($value -is [bool]) { if ($value) { return 'true' }; return 'false' }
            if ($value -is [long]) { return $value.ToString([System.Globalization.CultureInfo]::InvariantCulture) }
            if ($value -is [double]) {
                $fText = Format-PhpFloat $value 0
                if ($fText -cmatch '^-?[0-9]+$') { $fText += '.0' }
                return $fText
            }
            if (Is-PhpStringValue $value) {
                $limit=Get-PhpDiagnosticStringLimit
                if($limit-eq0) { return 'of type string' }
                return (Format-PhpDiagnosticString $value $limit)
            }
            if (Is-PhpObject $value) {
                if ($value.PSObject.Properties['EnumCase'] -and -not [string]::IsNullOrEmpty([string]$value.EnumCase)) {
                    return ((Format-PhpClassDisplayName ([string]$value.Class)) + '::' + [string]$value.EnumCase)
                }
                return ('of type ' + (Format-PhpClassDisplayName ([string]$value.Class)))
            }
            return 'of type array'
        }
        function New-PhpObjectId {
            $state['ObjAllocCount'] = [long]$state['ObjAllocCount'] + 1
            if ($state.ContainsKey('FreeObjectIds') -and $state.FreeObjectIds.Count -gt 0) {
                return [long]$state.FreeObjectIds.Pop()
            }
            $state.ObjectSeq++
            return [long]$state.ObjectSeq
        }
        function Throw-PhpInvalidValueCallable([string]$message, [string]$callbackReason,
            [string]$callbackFunction, [string]$legacyText='ALL PHP: Value is not callable') {
            $script:LastInvalidCallableThrow = $true
            if ($callbackFunction -ceq 'Closure::fromCallable') {
                Throw-PhpError 'TypeError' ('Failed to create closure from callable: ' + $callbackReason) $legacyText
            }
            if ($callbackFunction.Length -gt 0) {
                $nullableSuffix = if ($callbackFunction -cin @('set_exception_handler','set_error_handler','libxml_set_external_entity_loader')) { ' or null' } else { '' }
                $cbArgDesc = if ($callbackFunction -cin @('array_walk','array_walk_recursive','readline_callback_handler_install')) { 'Argument #2 ($callback)' } elseif ($callbackFunction -ceq 'libxml_set_external_entity_loader') { 'Argument #1 ($resolver_function)' } else { 'Argument #1 ($callback)' }
                Throw-PhpError 'TypeError' ($callbackFunction+'(): '+$cbArgDesc+' must be a valid callback'+$nullableSuffix+', '+$callbackReason) $legacyText
            }
            Throw-PhpError 'Error' $message $legacyText
        }
        function Assert-PhpMethodValueCallable([string]$className, [string]$methodName,
            [bool]$staticOnly, [string]$callbackFunction) {
            $script:LastCallableForwardClass = ''
            $script:LastCallableBoundThis = $null
            if ([string]::IsNullOrEmpty($className)) {
                Throw-PhpInvalidValueCallable 'Class "" not found' 'class "" not found' $callbackFunction
            }
            if ($className.StartsWith([string][char]92)) { $className=$className.Substring(1) }
            $relSelfLower = ConvertTo-PhpAsciiLower $className
            if ($relSelfLower -in @('self','parent','static')) {
                if ([string]::IsNullOrEmpty([string]$state.ClassContext)) {
                    Throw-PhpInvalidValueCallable ('Cannot access "' + $relSelfLower + '" when no class scope is active') ('cannot access "' + $relSelfLower + '" when no class scope is active') $callbackFunction
                }
                if ($relSelfLower -ceq 'parent') {
                    $curParentChk = if ($state.Classes.ContainsKey($state.ClassContext)) { $state.Classes[$state.ClassContext] } else { $null }
                    if ($null -eq $curParentChk -or $null -eq $curParentChk.Parent) {
                        Throw-PhpInvalidValueCallable 'Cannot access "parent" when current class scope has no parent' 'cannot access "parent" when current class scope has no parent' $callbackFunction
                    }
                }
                try {
                    Write-PhpDiagnostic 8192 ('Use of "' + $relSelfLower + '" in callables is deprecated')
                } catch {
                    $depCbTh = Get-PhpThrown $_
                    if ($null -ne $depCbTh -and $callbackFunction.Length -gt 0 -and $callbackFunction -cne 'Closure::fromCallable') {
                        Remove-PhpCaughtThrown $_
                        try {
                            Throw-PhpInvalidValueCallable '' '(null)' $callbackFunction
                        } catch {
                            $chainedCbErr = Get-PhpThrown $_
                            if ($null -ne $chainedCbErr) { Link-PhpExceptionPrevious $chainedCbErr $depCbTh }
                            throw
                        }
                    }
                    throw
                }
                if ($relSelfLower -in @('self','parent')) {
                    $fwdSrc = if ($state.ContainsKey('CalledClass') -and -not [string]::IsNullOrEmpty([string]$state['CalledClass'])) { [string]$state['CalledClass'] } elseif (-not [string]::IsNullOrEmpty([string]$state.ClassContext)) { [string]$state.ClassContext } else { '' }
                    if ($fwdSrc.Length -gt 0) { $script:LastCallableForwardClass = $fwdSrc }
                }
            }
            $className=Resolve-PhpClass $className
            if ([string]::IsNullOrEmpty($className)) {
                Throw-PhpInvalidValueCallable 'Class "" not found' 'class "" not found' $callbackFunction
            }
            if ($phpPreludeTriggers.Contains($className)) { Ensure-PhpPrelude }
            if ($className -ieq 'stdClass') {
                $className = 'stdClass'
            } else {
                if (-not $state.Classes.ContainsKey($className)) {
                    [void](Invoke-PhpAutoload $className)
                }
                if (-not $state.Classes.ContainsKey($className)) {
                    Throw-PhpInvalidValueCallable ('Class "'+$className+'" not found') ('class "'+$className+'" not found') $callbackFunction
                }
                $className = [string]$state.Classes[$className].Name
            }
            $lookupClass = $className
            $lookupMethod = $methodName
            $relColon = $methodName.IndexOf('::')
            if ($relColon -gt 0) {
                $relPrefix = $methodName.Substring(0, $relColon)
                $lookupMethod = $methodName.Substring($relColon + 2)
                Write-PhpDiagnostic 8192 ('Callables of the form ["' + $className + '", "' + $methodName + '"] are deprecated')
                if ($relPrefix -ieq 'parent') {
                    $clsObj = $state.Classes[$className]
                    if ($null -eq $clsObj -or $null -eq $clsObj.Parent) {
                        Throw-PhpInvalidValueCallable 'Cannot access "parent" when current class scope has no parent' 'cannot access "parent" when current class scope has no parent' $callbackFunction
                    }
                    $lookupClass = [string]$clsObj.Parent
                } elseif ($relPrefix -ieq 'self' -or $relPrefix -ieq 'static') {
                    $lookupClass = $className
                } else {
                    $cleanRel = $relPrefix.TrimStart('\')
                    if (-not (Test-PhpInstanceOf $className $cleanRel)) {
                        Throw-PhpInvalidValueCallable ('Class "' + $cleanRel + '" is not a parent of "' + $className + '"') ('class "' + $cleanRel + '" is not a relative of "' + $className + '"') $callbackFunction
                    }
                    $lookupClass = $cleanRel
                }
            }
            $magicName = if ($staticOnly) { '__callStatic' } else { '__call' }
            $hasMagic = ($null -ne (Find-OptionalPhpMethod $lookupClass $magicName))
            $method=Find-OptionalPhpMethod $lookupClass $lookupMethod
            if ($null -eq $method -and $staticOnly -and -not $hasMagic -and $null -ne (Find-OptionalPhpMethod $lookupClass '__call')) {
                $curThisMagic = if ($state.Vars.ContainsKey('this')) { Get-PhpVariableValue 'this' } elseif ($state.CallStack.Count -gt 0 -and $state.CallStack[$state.CallStack.Count - 1].PSObject.Properties['Object']) { $state.CallStack[$state.CallStack.Count - 1].Object } else { $null }
                $hasCompatMagicThis = ((Is-PhpObject $curThisMagic) -and (Test-PhpInstanceOf $curThisMagic.Class $lookupClass))
                if ($hasCompatMagicThis -and ($callbackFunction.Length -gt 0 -or ($state.ContainsKey('InIsCallableCheck') -and [bool]$state['InIsCallableCheck']))) {
                    $hasMagic = $true
                    $script:LastCallableBoundThis = $curThisMagic
                } elseif ($callbackFunction.Length -eq 0) {
                    Throw-PhpInvalidValueCallable ('Non-static method ' + $lookupClass + '::' + $lookupMethod + '() cannot be called statically') ('non-static method ' + $lookupClass + '::' + $lookupMethod + '() cannot be called statically') $callbackFunction
                }
            }
            if ($null -eq $method) {
                if ($hasMagic) { return $className }
                Throw-PhpInvalidValueCallable ('Call to undefined method '+$lookupClass+'::'+$lookupMethod+'()') ('class '+$lookupClass+' does not have a method "'+$lookupMethod+'"') $callbackFunction
            }
            if ([bool]$method.Abstract) {
                Throw-PhpInvalidValueCallable ('Cannot call abstract method '+$method.Owner+'::'+$method.Name+'()') ('cannot call abstract method '+$method.Owner+'::'+$method.Name+'()') $callbackFunction
            }
            if (-not (Test-PhpVisibilityAllowed $method.Visibility $method.Owner 'method' $method.Name)) {
                if ($hasMagic) { return $className }
                try { Assert-PhpVisibility $method.Visibility $method.Owner 'method' $method.Name }
                catch {
                    if ($_.Exception.Message -notlike 'ALL PHP: Cannot access*') { throw }
                    $scope=if ($null -eq $state.ClassContext) { 'global scope' } else { 'scope '+$state.ClassContext }
                    Throw-PhpInvalidValueCallable ('Call to '+$method.Visibility+' method '+$method.Owner+'::'+$method.Name+'() from '+$scope) ('cannot access '+$method.Visibility+' method '+$lookupClass+'::'+$method.Name+'()') $callbackFunction
                }
            }
            if ($staticOnly -and -not $method.Static) {
                $curThisVal = if ($state.Vars.ContainsKey('this')) { Get-PhpVariableValue 'this' } elseif ($state.CallStack.Count -gt 0 -and $state.CallStack[$state.CallStack.Count - 1].PSObject.Properties['Object']) { $state.CallStack[$state.CallStack.Count - 1].Object } else { $null }
                $hasCompatThis = ((Is-PhpObject $curThisVal) -and (Test-PhpInstanceOf $curThisVal.Class $method.Owner) -and (Test-PhpInstanceOf $curThisVal.Class $lookupClass))
                if (-not $hasCompatThis) {
                    Throw-PhpInvalidValueCallable ('Non-static method '+$method.Owner+'::'+$method.Name+'() cannot be called statically') ('non-static method '+$method.Owner+'::'+$method.Name+'() cannot be called statically') $callbackFunction
                }
                $script:LastCallableBoundThis = $curThisVal
            }
            return $className
        }
        function Assert-PhpValueCallable($callee, [string]$callbackFunction='') {
            if (Is-PhpBytes $callee) { $callee=Get-PhpHostText $callee }
            if ($null -ne $callee -and $callee.PSObject.Properties['AllPhpValidatedCallable'] -and [bool]$callee.AllPhpValidatedCallable) { return $callee }
            if ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and
                $callee.PhpType -in @('closure','first_class_callable','forwarded_callable')) { return $callee }
            if ($callee -is [string]) {
                $name=$callee
                if ($name.StartsWith([string][char]92)) { $name=$name.Substring(1) }
                $split=$name.IndexOf('::')
                if ($split -ge 0) {
                    $className=Assert-PhpMethodValueCallable $name.Substring(0,$split) $name.Substring($split+2) $true $callbackFunction
                    $fwdClsRes = [string]$script:LastCallableForwardClass
                    $boundThisRes = $script:LastCallableBoundThis
                    $script:LastCallableForwardClass = ''
                    $script:LastCallableBoundThis = $null
                    $resolvedMethodStr = $className+'::'+$name.Substring($split+2)
                    if ($fwdClsRes.Length -gt 0 -or $null -ne $boundThisRes) {
                        return [pscustomobject]@{
                            PhpType='forwarded_callable'
                            Callable=$resolvedMethodStr
                            AllPhpForwardCalledClass=$fwdClsRes
                            AllPhpBoundThis=$boundThisRes
                            AllPhpValidatedCallable=$true
                        }
                    }
                    return $resolvedMethodStr
                }
                if (-not $state.Functions.ContainsKey($name) -and -not $phpBuiltinNames.Contains($name) -and
                    -not (Test-PhpNativeFunction $name) -and -not (Test-PhpPolyglotAllFunction $name)) {
                    Throw-PhpInvalidValueCallable ('Call to undefined function '+$name+'()') ('function "'+$callee+'" not found or invalid function name') $callbackFunction ("ALL PHP: Undefined function '"+$callee+"'")
                }
                return $name
            }
            if (Is-PhpObject $callee) {
                if ($null -eq (Find-OptionalPhpMethod $callee.Class '__invoke')) {
                    Throw-PhpInvalidValueCallable ('Object of type '+$callee.Class+' is not callable') 'no array or string given' $callbackFunction 'ALL PHP: Object is not callable'
                }
                return $callee
            }
            if (Is-PhpArray $callee) {
                if ($callee.Items.Count -ne 2) {
                    Throw-PhpInvalidValueCallable 'Array callback must have exactly two elements' 'array callback must have exactly two members' $callbackFunction 'ALL PHP: Array is not a valid callable'
                }
                if (-not $callee.Items.Contains((New-PhpIntegerKey 0)) -or -not $callee.Items.Contains((New-PhpIntegerKey 1))) {
                    Throw-PhpInvalidValueCallable 'Array callback has to contain indices 0 and 1' 'array callback has to contain indices 0 and 1' $callbackFunction 'ALL PHP: Array is not a valid callable'
                }
                $target=Get-PhpArrayItem $callee ([long]0)
                $member=Get-PhpArrayItem $callee ([long]1)
                if (Is-PhpStringValue $target) { $target=Get-PhpHostText $target }
                if (Is-PhpStringValue $member) { $member=Get-PhpHostText $member }
                $isCallableObjTarget = ($null -ne $target -and $target.PSObject.Properties['PhpType'] -and $target.PhpType -in @('closure','first_class_callable'))
                if ($target -isnot [string] -and -not (Is-PhpObject $target) -and -not $isCallableObjTarget) {
                    Throw-PhpInvalidValueCallable 'First array member is not a valid class name or object' 'first array member is not a valid class name or object' $callbackFunction 'ALL PHP: Array is not a valid callable'
                }
                if ($member -isnot [string]) {
                    Throw-PhpInvalidValueCallable 'Second array member is not a valid method' 'second array member is not a valid method' $callbackFunction 'ALL PHP: Array is not a valid callable'
                }
                $fwdArrClsRes = ''
                $boundArrThisRes = $null
                if ($isCallableObjTarget) {
                    if ($member -ine '__invoke') {
                        Throw-PhpInvalidValueCallable ('Call to undefined method Closure::' + $member + '()') ('class Closure does not have a method "' + $member + '"') $callbackFunction
                    }
                } elseif (Is-PhpObject $target) {
                    [void](Assert-PhpMethodValueCallable $target.Class $member $false $callbackFunction)
                    $script:LastCallableForwardClass = ''
                    $script:LastCallableBoundThis = $null
                } else {
                    $target=Assert-PhpMethodValueCallable $target $member $true $callbackFunction
                    $fwdArrClsRes = [string]$script:LastCallableForwardClass
                    $boundArrThisRes = $script:LastCallableBoundThis
                    $script:LastCallableForwardClass = ''
                    $script:LastCallableBoundThis = $null
                }
                # Bind the selected array target before argument expressions can
                # mutate the source variable. Object identity is preserved.
                $bound=New-PhpArray
                Set-PhpArrayItem $bound $null $target $true
                Set-PhpArrayItem $bound $null $member $true
                $bound | Add-Member -NotePropertyName AllPhpValidatedCallable -NotePropertyValue $true -Force
                if ($fwdArrClsRes.Length -gt 0) {
                    $bound | Add-Member -NotePropertyName AllPhpForwardCalledClass -NotePropertyValue $fwdArrClsRes -Force
                }
                if ($null -ne $boundArrThisRes) {
                    $bound | Add-Member -NotePropertyName AllPhpBoundThis -NotePropertyValue $boundArrThisRes -Force
                }
                return $bound
            }
            $type=if ($null -eq $callee) { 'null' } elseif ($callee -is [bool]) { 'bool' }
                elseif ($callee -is [long]) { 'int' } elseif ($callee -is [double]) { 'float' } else { 'unknown' }
            Throw-PhpInvalidValueCallable ('Value of type '+$type+' is not callable') 'no array or string given' $callbackFunction
        }
        function Get-PhpValueCallableDefinition($callee) {
            if (Is-PhpBytes $callee) { $callee=Get-PhpHostText $callee }
            if ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and $callee.PhpType -ceq 'forwarded_callable') {
                $callee = [string]$callee.Callable
            }
            if ($null -ne $callee -and $callee.PSObject.Properties['PhpType']) {
                if ($callee.PhpType -ceq 'closure') { return $callee.Definition }
                if ($callee.PhpType -ceq 'first_class_callable') {
                    if ($callee.Mode -ceq 'function' -and $state.Functions.ContainsKey($callee.Name)) { return $state.Functions[$callee.Name] }
                    if ($callee.Mode -ceq 'method') { return (Find-OptionalPhpMethod $callee.BoundThis.Class $callee.Name) }
                    if ($callee.Mode -ceq 'static') { return (Find-OptionalPhpMethod $callee.Class $callee.Name) }
                }
            }
            if (Is-PhpObject $callee) { return (Find-OptionalPhpMethod $callee.Class '__invoke') }
            if (Is-PhpArray $callee) {
                $target=Get-PhpArrayItem $callee ([long]0);$member=Get-PhpArrayItem $callee ([long]1)
                if (Is-PhpStringValue $target) { $target=Get-PhpHostText $target }
                if (Is-PhpStringValue $member) { $member=Get-PhpHostText $member }
                if ($null -ne $target -and $target.PSObject.Properties['PhpType'] -and $target.PhpType -in @('closure','first_class_callable')) {
                    if ($member -ieq '__invoke') { return (Get-PhpValueCallableDefinition $target) }
                    return $null
                }
                $className=if (Is-PhpObject $target) { $target.Class } else { [string]$target }
                return (Find-OptionalPhpMethod $className $member)
            }
            if ($callee -is [string]) {
                if ($state.Functions.ContainsKey($callee)) { return $state.Functions[$callee] }
                $split=$callee.IndexOf('::')
                if ($split -gt 0) { return (Find-OptionalPhpMethod $callee.Substring(0,$split) $callee.Substring($split+2)) }
            }
            return $null
        }
        function Get-PhpCallbackArrayArguments($array) {
            $values=[System.Collections.Generic.List[object]]::new()
            $sawNamedKey = $false
            foreach ($key in $array.Items.Keys) {
                $value=$array.Items[$key]
                if (-not $key.IsInteger) {
                    $sawNamedKey = $true
                    [void]$values.Add([pscustomobject]@{ PhpType='named_argument';Name=(Get-PhpHostText $key.BytesValue);Value=$value })
                } else {
                    if ($sawNamedKey) {
                        Throw-PhpError 'Error' 'Cannot use positional argument after named argument' 'ALL PHP: Positional argument after named argument'
                    }
                    [void]$values.Add($value)
                }
            }
            return ,($values.ToArray())
        }
        function Prepare-PhpCallbackValues($callee,$values) {
            $definition=Get-PhpValueCallableDefinition $callee
            if ($null -eq $definition) {
                $builtinCbName = ''
                if ($callee -is [string]) { $builtinCbName = $callee }
                elseif ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and $callee.PhpType -ceq 'first_class_callable' -and $callee.Mode -ceq 'function') {
                    $builtinCbName = [string]$callee.Name
                }
                if ($builtinCbName.Length -gt 0) {
                    $lowCb = ConvertTo-PhpAsciiLower $builtinCbName
                    if ($lowCb -ceq 'array_multisort') {
                        $prepMs = [System.Collections.Generic.List[object]]::new()
                        foreach ($item in $values) {
                            $vItem = if ($null -ne $item -and $item.PSObject.Properties['PhpType'] -and $item.PhpType -ceq 'named_argument') { $item.Value } else { $item }
                            if (Is-PhpRefCell $vItem) { $outItem = $vItem.Value }
                            elseif ($null -ne $vItem -and $vItem.PSObject.Properties['PhpType'] -and $vItem.PhpType -ceq 'refargument') { $outItem = $vItem.Value }
                            elseif (Is-PhpArray $vItem) { $outItem = Copy-PhpValue $vItem }
                            else { $outItem = $vItem }
                            if ($null -ne $item -and $item.PSObject.Properties['PhpType'] -and $item.PhpType -ceq 'named_argument') {
                                $outItem = [pscustomobject]@{ PhpType='named_argument'; Name=$item.Name; Value=$outItem }
                            }
                            [void]$prepMs.Add($outItem)
                        }
                        return ,($prepMs.ToArray())
                    }
                    if ($lowCb -cin @('sort','rsort','asort','arsort','ksort','krsort','usort','uasort','uksort','array_push','array_pop','array_shift','array_unshift','array_splice','next','prev','reset','end','array_walk','array_walk_recursive') -and $values.Count -ge 1) {
                        $v0 = $values[0]
                        $v0Unwrapped = if ($null -ne $v0 -and $v0.PSObject.Properties['PhpType'] -and $v0.PhpType -ceq 'named_argument') { $v0.Value } else { $v0 }
                        if (-not (Is-PhpRefCell $v0Unwrapped) -and -not ($null -ne $v0Unwrapped -and $v0Unwrapped.PSObject.Properties['PhpType'] -and $v0Unwrapped.PhpType -ceq 'refargument')) {
                            Write-PhpDiagnostic 2 ($lowCb + '(): Argument #1 ($array) must be passed by reference, value given')
                            $prepWarn = [System.Collections.Generic.List[object]]::new()
                            for ($wi = 0; $wi -lt $values.Count; $wi++) {
                                $wItem = $values[$wi]
                                if ($wi -eq 0 -and (Is-PhpArray $v0Unwrapped)) {
                                    $cp0 = Copy-PhpValue $v0Unwrapped
                                    if ($null -ne $wItem -and $wItem.PSObject.Properties['PhpType'] -and $wItem.PhpType -ceq 'named_argument') {
                                        $cp0 = [pscustomobject]@{ PhpType='named_argument'; Name=$wItem.Name; Value=$cp0 }
                                    }
                                    [void]$prepWarn.Add($cp0)
                                } else {
                                    [void]$prepWarn.Add($wItem)
                                }
                            }
                            return ,($prepWarn.ToArray())
                        }
                    }
                }
                return ,$values
            }
            $prepared=[System.Collections.Generic.List[object]]::new()
            $position=0;$index=0
            foreach ($item in $values) {
                $name=$null;$value=$item;$parameter=$null
                if ($null -ne $item -and $item.PSObject.Properties['PhpType'] -and $item.PhpType -ceq 'named_argument') {
                    $name=$item.Name;$value=$item.Value
                    foreach ($p in $definition.Params) { if ((Test-PhpRawNameEqual $p.Name $name)) { $parameter=$p;break } }
                } elseif ($position -lt $definition.Params.Count) {
                    $parameter=$definition.Params[$position]
                    if (-not $parameter.Variadic) { $position++ }
                }
                if ($null -ne $parameter -and $parameter.ByRef) {
                    if (Is-PhpRefCell $value) { $cell=$value }
                    elseif ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'refargument') { $cell=$value.Cell }
                    else {
                        $displayName = if ($definition.Name -ceq '(closure)' -and (Is-PhpArray $callee)) {
                            'Closure::__invoke'
                        } elseif ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and $callee.PhpType -ceq 'closure') {
                            Get-PhpClosureDisplayName $callee $definition
                        } else {
                            $dn = [string]$definition.Name
                            if ($definition.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$definition.Owner)) {
                                $dn = (Format-PhpClassDisplayName ([string]$definition.Owner)) + '::' + $dn
                            }
                            $dn
                        }
                        Write-PhpDiagnostic 2 ($displayName+'(): Argument #'+($index+1)+' ($'+$parameter.Name+') must be passed by reference, value given')
                        $cell=[pscustomobject]@{PhpType='refcell';Value=(Copy-PhpValue $value)}
                    }
                    $value=[pscustomobject]@{PhpType='refargument';Cell=$cell;Value=(Copy-PhpValue $cell.Value)}
                } elseif (Is-PhpRefCell $value) { $value=$value.Value }
                if ($null -ne $name) { $value=[pscustomobject]@{PhpType='named_argument';Name=$name;Value=$value} }
                [void]$prepared.Add($value);$index++
            }
            return ,($prepared.ToArray())
        }

        function Assert-PhpNotDynamicScopeFunc([string]$fnName) {
            $low = ConvertTo-PhpAsciiLower ($fnName.TrimStart('\'))
            if ($low -in @('extract','compact','get_defined_vars','func_get_args','func_get_arg','func_num_args')) {
                $pushedIntDyn = $false
                if ($state.ContainsKey('NextCallbackInternalFrame') -and [bool]$state['NextCallbackInternalFrame']) {
                    $dynFrame = [pscustomobject]@{
                        Name = $low; Line = [long]0; SourcePath = ''
                        Args = @(); IsInternalCallback = $true
                    }
                    [void]$state.CallStack.Add($dynFrame)
                    $pushedIntDyn = $true
                }
                try {
                    Throw-PhpError 'Error' ('Cannot call ' + $low + '() dynamically') ('ALL PHP: Cannot call ' + $low + '() dynamically')
                } finally {
                    if ($pushedIntDyn -and $state.CallStack.Count -gt 0) {
                        $state.CallStack.RemoveAt($state.CallStack.Count - 1)
                    }
                }
            }
        }
        # Call a PHP callable value (closure, function name, [object, method], invokable object)
        # with already evaluated arguments.
        function Invoke-PhpValueCallable($callee, $values, [string]$callbackFunction='', $callPolicy=$null, [bool]$skipAssert=$false) {
            if($null-eq$callPolicy){$callPolicy=Get-PhpDirectCallPolicy}
            if (Is-PhpBytes $callee) { $callee=Get-PhpHostText $callee }
            if (-not $skipAssert) { $callee = Assert-PhpValueCallable $callee $callbackFunction }
            $fwdCalledCls = if ($null -ne $callee -and $callee.PSObject.Properties['AllPhpForwardCalledClass']) { [string]$callee.AllPhpForwardCalledClass } else { '' }
            $boundThisCb = if ($null -ne $callee -and $callee.PSObject.Properties['AllPhpBoundThis']) { $callee.AllPhpBoundThis } else { $null }
            if ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and $callee.PhpType -ceq 'forwarded_callable') {
                $callee = [string]$callee.Callable
            }
            if ($null -eq $values) { $values = @() } else { $values = @($values) }
            if ($callbackFunction.Length -gt 0 -and $values.Count -gt 0) { $values=Prepare-PhpCallbackValues $callee $values }
            $savedBuiltin = $state.ActiveBuiltinFrame
            $pushedBuiltin = $false
            if ($null -ne $savedBuiltin) {
                [void]$state.CallStack.Add($savedBuiltin)
                $state.ActiveBuiltinFrame = $null
                $pushedBuiltin = $true
            }
            $prevInternalFlag = $state.NextCallbackInternalFrame
            $state.NextCallbackInternalFrame = ($pushedBuiltin -or ($null -ne $callPolicy -and $callPolicy.PSObject.Properties['InternalFrame'] -and [bool]$callPolicy.InternalFrame))
            try {
            if ($null -ne $callee -and $callee.PSObject.Properties['PhpType']) {
                if ($callee.PhpType -ceq 'closure') {
                    return (Invoke-PhpCallable $callee.Definition $values $callee.BoundThis '' $callee $false $callPolicy)
                }
                if ($callee.PhpType -ceq 'first_class_callable') {
                    $savedFccCtx = $state.ClassContext
                    $savedFccCalled = $state['CalledClass']
                    $hasFccScope = ($callee.PSObject.Properties['ScopeClass'] -and -not [string]::IsNullOrEmpty([string]$callee.ScopeClass))
                    if ($hasFccScope) {
                        $state.ClassContext = [string]$callee.ScopeClass
                        if ($callee.PSObject.Properties['CalledClass'] -and -not [string]::IsNullOrEmpty([string]$callee.CalledClass)) {
                            $state['CalledClass'] = [string]$callee.CalledClass
                        }
                    }
                    try {
                        if ($callee.PSObject.Properties['IsTraitStatic'] -and [bool]$callee.IsTraitStatic -and $null -ne $callee.MethodDef) {
                            return (Invoke-PhpCallable $callee.MethodDef $values $null ([string]$callee.Class) $null $false $callPolicy)
                        }
                        if ($callee.Mode -eq 'function') {
                            if ($state.Functions.ContainsKey($callee.Name)) {
                                return (Invoke-PhpCallable $state.Functions[$callee.Name] $values $null '' $null $false $callPolicy)
                            }
                            return (Invoke-PhpFunction $callee.Name $values $callPolicy)
                        }
                        if ($callee.Mode -eq 'method') { return (Invoke-PhpMethod $callee.BoundThis $callee.Name $values $callPolicy) }
                        return (Invoke-PhpStaticMethod $callee.Class $callee.Name $values $callPolicy)
                    } finally {
                        if ($hasFccScope) {
                            $state.ClassContext = $savedFccCtx
                            $state['CalledClass'] = $savedFccCalled
                        }
                    }
                }
            }
            if (Is-PhpObject $callee) {
                if ($null -eq (Find-OptionalPhpMethod $callee.Class '__invoke')) { throw 'ALL PHP: Object is not callable' }
                return (Invoke-PhpMethod $callee '__invoke' $values $callPolicy)
            }
            $invokeBoundInstanceCallable = {
                param([string]$cName, [string]$mName)
                $mDefB = Find-OptionalPhpMethod $cName $mName
                if ($null -ne $mDefB -and -not $mDefB.Static) {
                    return @{ Handled=$true; Value=(Invoke-PhpCallable $mDefB $values $boundThisCb $mDefB.Owner $null $false $callPolicy 'Only variables should be assigned by reference' $false ([string]$boundThisCb.Class)) }
                }
                if ($null -eq $mDefB -and $null -ne (Find-OptionalPhpMethod $cName '__call')) {
                    $mArgsArr = New-PhpArray
                    foreach ($bv in $values) { Set-PhpArrayItem $mArgsArr $null $bv $true }
                    return @{ Handled=$true; Value=(Invoke-PhpMethod $boundThisCb '__call' @((To-PhpBytes $mName), $mArgsArr) $callPolicy) }
                }
                return @{ Handled=$false; Value=$null }
            }
            if (Is-PhpArray $callee) {
                $pair = @($callee.Items.Values)
                for($i=0;$i-lt$pair.Count;$i++) { if (Is-PhpStringValue $pair[$i]) { $pair[$i]=Get-PhpHostText $pair[$i] } }
                if ($pair.Count -eq 2 -and $pair[1] -is [string]) {
                    $mPart = [string]$pair[1]
                    if ($null -ne $pair[0] -and $pair[0].PSObject.Properties['PhpType'] -and $pair[0].PhpType -in @('closure','first_class_callable') -and $mPart -ieq '__invoke') {
                        $arrInvStrict = ($null -ne $callPolicy -and [bool]$callPolicy.ArgumentStrict)
                        $arrInvInternal = ($null -ne $callPolicy -and $callPolicy.PSObject.Properties['InternalFrame'] -and [bool]$callPolicy.InternalFrame)
                        $arrInvPolicy = New-PhpCallPolicy $arrInvStrict 'InternalCallback' $arrInvInternal
                        $prevDispOv = if ($state.ContainsKey('BuiltinDisplayOverride')) { [string]$state['BuiltinDisplayOverride'] } else { '' }
                        $state['BuiltinDisplayOverride'] = 'Closure::__invoke'
                        try {
                            return (Invoke-PhpValueCallable $pair[0] $values '' $arrInvPolicy $true)
                        } finally {
                            $state['BuiltinDisplayOverride'] = $prevDispOv
                        }
                    }
                    $mCol = $mPart.IndexOf('::')
                    if ($mCol -gt 0) {
                        $relC = $mPart.Substring(0, $mCol).TrimStart('\')
                        $relM = $mPart.Substring($mCol + 2)
                        $baseCls = if (Is-PhpObject $pair[0]) { [string]$pair[0].Class } else { [string]$pair[0] }
                        if ($relC -ieq 'parent') { $relC = [string]$state.Classes[$baseCls].Parent }
                        elseif ($relC -ieq 'self' -or $relC -ieq 'static') { $relC = $baseCls }
                        $mDef = Find-PhpMethod $relC $relM
                        if (Is-PhpObject $pair[0] -and -not $mDef.Static) {
                            return (Invoke-PhpCallable $mDef $values $pair[0] $mDef.Owner $null $false $callPolicy 'Only variables should be assigned by reference' $false $baseCls)
                        }
                        return (Invoke-PhpCallable $mDef $values $null $mDef.Owner $null $false $callPolicy 'Only variables should be assigned by reference' $false $relC)
                    }
                    if (Is-PhpObject $pair[0]) { return (Invoke-PhpMethod $pair[0] $pair[1] $values $callPolicy) }
                    if ($pair[0] -is [string]) {
                        if ($null -ne $boundThisCb) {
                            $bResArr = & $invokeBoundInstanceCallable $pair[0] $pair[1]
                            if ($bResArr.Handled) { return $bResArr.Value }
                        }
                        return (Invoke-PhpStaticMethod $pair[0] $pair[1] $values $callPolicy $fwdCalledCls)
                    }
                }
                throw 'ALL PHP: Array is not a valid callable'
            }
            if ($callee -is [string]) {
                $split = $callee.IndexOf('::')
                if ($split -gt 0) {
                    $sClsPart = $callee.Substring(0, $split)
                    $sMethPart = $callee.Substring($split + 2)
                    if ($null -ne $boundThisCb) {
                        $bResStr = & $invokeBoundInstanceCallable $sClsPart $sMethPart
                        if ($bResStr.Handled) { return $bResStr.Value }
                    }
                    return (Invoke-PhpStaticMethod $sClsPart $sMethPart $values $callPolicy $fwdCalledCls)
                }
                if (-not ($values.Count -gt 0 -and ($callee.TrimStart('\').ToLowerInvariant() -in @('func_get_args', 'func_num_args')))) {
                    Assert-PhpNotDynamicScopeFunc $callee
                }
                if ($state.Functions.ContainsKey($callee)) {
                    return (Invoke-PhpCallable $state.Functions[$callee] $values $null '' $null $false $callPolicy)
                }
                $pushedStrBuiltin = $false
                if ($state.ContainsKey('NextCallbackInternalFrame') -and [bool]$state['NextCallbackInternalFrame']) {
                    $sbFrame = [pscustomobject]@{
                        Name = (ConvertTo-PhpAsciiLower $callee.TrimStart('\'))
                        Line = [long]0; SourcePath = ''
                        Args = @($values); IsInternalCallback = $true
                    }
                    [void]$state.CallStack.Add($sbFrame)
                    $pushedStrBuiltin = $true
                }
                try {
                    return (Invoke-PhpFunction $callee $values $callPolicy)
                } finally {
                    if ($pushedStrBuiltin -and $state.CallStack.Count -gt 0) {
                        $state.CallStack.RemoveAt($state.CallStack.Count - 1)
                    }
                }
            }
            throw 'ALL PHP: Value is not callable'
            } finally {
                $state.NextCallbackInternalFrame = $prevInternalFlag
                if ($pushedBuiltin) {
                    if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                    $state.ActiveBuiltinFrame = $savedBuiltin
                }
            }
        }
        # Number of parameters a user callable declares, or -1 when unknown (builtins, methods).
        function Get-PhpCallableArity($callee) {
            if ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and
                $callee.PhpType -ceq 'closure') { return @($callee.Definition.Params).Count }
            if ($callee -is [string] -and $state.Functions.ContainsKey($callee)) {
                return @($state.Functions[$callee].Params).Count
            }
            return -1
        }
        # Raise a PHP diagnostic (E_WARNING, E_NOTICE, E_DEPRECATED, E_USER_*).
        # A user error handler sees it first. Otherwise it is printed in the PHP CLI format, but only
        # when the adapter runs with -PhpDiagnostics; the default mode stays silent.
        function Test-PhpObjectHasProp($object, [string]$name) {
            if ($object.Props -is [System.Collections.Specialized.OrderedDictionary]) {
                return $object.Props.Contains($name)
            }
            return $object.Props.ContainsKey($name)
        }
        # Instance properties in PHP's order: declared ones (ancestors first), then dynamic ones.
        function Get-PhpObjectDumpEntries($object) {
            $entries = [System.Collections.Generic.List[object]]::new()
            $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            $isUninitLazy = Test-PhpIsUninitializedLazy $object
            if ($object.Class -ne 'stdClass' -and (Test-PhpInstanceOf ([string]$object.Class) 'ZipArchive')) {
                $zaDump = Get-PhpZipArchiveState $object
                $zProps = @(
                    @('lastId', [long]$zaDump.LastId),
                    @('status', [long]$zaDump.Status),
                    @('statusSys', [long]$zaDump.StatusSys),
                    @('numFiles', [long]$zaDump.NumFiles),
                    @('filename', (To-PhpBytes ([string]$zaDump.Filename))),
                    @('comment', (To-PhpBytes ([string]$zaDump.ArchiveCommentText)))
                )
                foreach ($zp in $zProps) {
                    if ($seen.Add($zp[0])) {
                        [void]$entries.Add([pscustomobject]@{
                            Name=$zp[0]; Suffix=''; PlainSuffix=''; Present=$true; TypeName=''
                            Visibility='public'; Owner=''; Storage=$object.Props; StorageKey=$zp[0]
                            Value=$zp[1]
                        })
                    }
                }
            }
            if ($object.Class -ne 'stdClass' -and (Test-PhpSxeObject $object)) {
                $sxeItemsP = if ($object.PSObject.Properties['SxeIterItems']) { $object.SxeIterItems } else { $null }
                $sxePosP = if ($object.PSObject.Properties['SxeIterPos']) { [int]$object.SxeIterPos } else { 0 }
                if ($null -ne $sxeItemsP -and $sxePosP -ge 0 -and $sxePosP -lt $sxeItemsP.Count) {
                    $curSxeNodeObj = New-PhpSxeObject $sxeItemsP[$sxePosP].Value ([string]$object.Class)
                    [void]$seen.Add('0')
                    [void]$entries.Add([pscustomobject]@{
                        Name='0'; Suffix=''; PlainSuffix=''; Present=$true; TypeName=''
                        Visibility='public'; Owner=''; Storage=$object.Props; StorageKey='0'
                        Value=$curSxeNodeObj
                    })
                } else {
                $sxeDump = Get-PhpSxeState $object
                if ($null -ne $sxeDump) {
                    foreach ($de in $sxeDump.GetDumpEntries()) {
                        $dv = $null
                        if ($de.Kind -ceq 'attrs') {
                            $aArr = New-PhpArray
                            foreach ($akv in $de.AttrDict) {
                                Set-PhpArrayItem $aArr (To-PhpBytes ([string]$akv.Key)) (To-PhpBytes ([string]$akv.Value)) $false
                            }
                            $dv = $aArr
                        } elseif ($de.Kind -ceq 'text') {
                            $dv = To-PhpBytes ([string]$de.TextValue)
                        } elseif ($de.Kind -ceq 'node') {
                            $dv = New-PhpSxeObject $de.SingleNode ([string]$object.Class)
                        } elseif ($de.Kind -ceq 'mixed_array') {
                            $mArr = New-PhpArray
                            foreach ($mi in $de.ArrayItems) {
                                $mv = if ($mi.IsText) { To-PhpBytes ([string]$mi.TextValue) } else { New-PhpSxeObject $mi.NodeValue ([string]$object.Class) }
                                Set-PhpArrayItem $mArr $null $mv $true
                            }
                            $dv = $mArr
                        } elseif ($de.Kind -ceq 'text_array') {
                            $tArr = New-PhpArray
                            foreach ($cn in $de.NodeList) {
                                Set-PhpArrayItem $tArr $null (To-PhpBytes ([string]$cn.GetDirectText())) $true
                            }
                            $dv = $tArr
                        } elseif ($de.Kind -ceq 'node_array') {
                            $nArr = New-PhpArray
                            foreach ($cn in $de.NodeList) {
                                Set-PhpArrayItem $nArr $null (New-PhpSxeObject $cn ([string]$object.Class)) $true
                            }
                            $dv = $nArr
                        }
                        if ($seen.Add([string]$de.Key)) {
                            [void]$entries.Add([pscustomobject]@{
                                Name=[string]$de.Key; Suffix=''; PlainSuffix=''; Present=$true; TypeName=''
                                Visibility='public'; Owner=''; Storage=$object.Props; StorageKey=[string]$de.Key
                                Value=$dv
                            })
                        }
                    }
                }
                }
            }
            if ($object.Class -ne 'stdClass' -and $state.Classes.ContainsKey($object.Class)) {
                $chain = Get-PhpClassChain $object.Class
                for ($i = $chain.Count - 1; $i -ge 0; $i--) {
                    foreach ($prop in $chain[$i].Properties) {
                        if ($prop.Static) { continue }
                        if (Test-PhpPropertyIsVirtual $prop) { continue }
                        $usePrivStore = ($prop.Visibility -eq 'private' -and ($i -gt 0 -or (Test-PhpPrivateShadowed $chain $i $prop.Name)))
                        $seenKey = if ($usePrivStore) { $prop.Owner + '::' + $prop.Name } else { [string]$prop.Name }
                        if (-not $seen.Add($seenKey)) { continue }
                        $declared = if ($usePrivStore) { $prop } else { Find-PhpProperty $object.Class $prop.Name $false }
                        if ($null -eq $declared) { $declared = $prop }
                        if (Test-PhpPropertyIsVirtual $declared) { continue }
                        $storage = if ($usePrivStore -and $object.PSObject.Properties['PrivateProps'] -and $null -ne $object.PrivateProps) { $object.PrivateProps } else { $object.Props }
                        $sKey = if ($usePrivStore) { $prop.Owner + '::' + $prop.Name } else { [string]$prop.Name }
                        $present = if ($storage -is [System.Collections.Specialized.OrderedDictionary]) { $storage.Contains($sKey) } else { $storage.ContainsKey($sKey) }
                        if ($present -and (Test-PhpTypedCellUninitialized $storage[$sKey] $storage $sKey)) { $present = $false }
                        if ($isUninitLazy -and $null -ne $object.LazyState.LazyProps -and $object.LazyState.LazyProps.Contains($sKey)) { $present = $false }
                        if (-not $present -and [string]::IsNullOrEmpty([string]$declared.TypeName)) { continue }
                        $suffix = ''
                        $plain = ''
                        if ($declared.Visibility -eq 'protected') { $suffix = ':protected'; $plain = ':protected' }
                        elseif ($declared.Visibility -eq 'private') {
                            $ownerDisp = Format-PhpClassDisplayName ([string]$declared.Owner)
                            $suffix = ':"' + $ownerDisp + '":private'
                            $plain = ':' + $ownerDisp + ':private'
                        }
                        [void]$entries.Add([pscustomobject]@{
                            Name=[string]$prop.Name; Suffix=$suffix; PlainSuffix=$plain; Present=$present
                            TypeName=[string]$declared.TypeName
                            Visibility=[string]$declared.Visibility; Owner=[string]$declared.Owner
                            Storage=$storage; StorageKey=$sKey
                            Value=$(if ($present) { $storage[$sKey] } else { $null })
                        })
                    }
                }
            }
            foreach ($key in @($object.Props.Keys)) {
                if (-not $seen.Add([string]$key)) { continue }
                [void]$entries.Add([pscustomobject]@{
                    Name=[string]$key; Suffix=''; PlainSuffix=''; Present=$true; TypeName=''
                    Visibility='public'; Owner=''; Storage=$object.Props; StorageKey=[string]$key
                    Value=$object.Props[$key]
                })
            }
            if ((Test-PhpNameEqual ([string]$object.Class) 'GMP') -and -not $seen.Contains('num')) {
                $numTxt = [AllPhp.GmpRuntime.PhpGmpOps]::ToBaseString((Get-PhpGmpBigInt $object), 10)
                [void]$entries.Add([pscustomobject]@{
                    Name='num'; Suffix=''; PlainSuffix=''; Present=$true; TypeName=''
                    Visibility='public'; Owner=''; Storage=$object.Props; StorageKey='num'
                    Value=(To-PhpBytes $numTxt)
                })
            }
            return ,($entries.ToArray())
        }
        function Get-PhpObjectHookedEntries($object, [bool]$checkVisibility = $true, [bool]$preserveRefCell = $false) {
            $entries = [System.Collections.Generic.List[object]]::new()
            $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            $realObj = Resolve-PhpRealObject $object
            $isUninitLazy = Test-PhpIsUninitializedLazy $realObj
            if ($realObj.Class -ne 'stdClass' -and (Test-PhpSxeObject $realObj)) {
                foreach ($de in (Get-PhpObjectDumpEntries $realObj)) {
                    if (-not $de.Present -or $de.Visibility -cne 'public') { continue }
                    $dKey = [string]$de.Name
                    if ($seen.Add($dKey)) {
                        [void]$entries.Add([pscustomobject]@{
                            Name=$dKey; Visibility='public'; Owner=''; Present=$true; Value=$de.Value
                        })
                    }
                }
            }
            if ($realObj.Class -ne 'stdClass' -and $state.Classes.ContainsKey($realObj.Class)) {
                $chain = Get-PhpClassChain $realObj.Class
                for ($i = $chain.Count - 1; $i -ge 0; $i--) {
                    foreach ($prop in $chain[$i].Properties) {
                        if ($prop.Static) { continue }
                        $usePrivStore = ($prop.Visibility -eq 'private' -and ($i -gt 0 -or (Test-PhpPrivateShadowed $chain $i $prop.Name)))
                        $seenKey = if ($usePrivStore) { $prop.Owner + '::' + $prop.Name } else { [string]$prop.Name }
                        if (-not $seen.Add($seenKey)) { continue }
                        $declared = if ($usePrivStore) { $prop } else { Find-PhpProperty $realObj.Class $prop.Name $false }
                        if ($null -eq $declared) { $declared = $prop }
                        if ($checkVisibility -and -not (Test-PhpVisibilityAllowed $declared.Visibility $declared.Owner 'property' $declared.Name)) {
                            continue
                        }
                        if ($declared.Owner -ceq 'XMLReader' -and (Test-PhpPropertyIsVirtual $declared)) {
                            continue
                        }
                        if ($declared.PSObject.Properties['GetHook'] -and $null -ne $declared.GetHook -and -not (Test-PhpPropertyHookActive $realObj ([string]$declared.Name))) {
                            try {
                                $hkVal = Invoke-PhpPropertyHook $realObj $declared 'get'
                                if (Is-PhpRefCell $hkVal) { $hkVal = $hkVal.Value }
                                [void]$entries.Add([pscustomobject]@{
                                    Name=[string]$prop.Name; Visibility=[string]$declared.Visibility; Owner=[string]$declared.Owner
                                    Present=$true; Value=$hkVal
                                })
                            } catch {
                                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                                $thrownHk = Get-PhpThrown $_
                                if ($_.Exception.Message -like 'ALL PHP: Typed property *' -or ($null -ne $thrownHk -and $thrownHk.Props.ContainsKey('message') -and (To-PhpText $thrownHk.Props['message']) -like 'Typed property * must not be accessed before initialization')) {
                                    continue
                                }
                                throw
                            }
                            continue
                        }
                        if (Test-PhpPropertyIsVirtual $declared) { continue }
                        $storage = if ($usePrivStore -and $realObj.PSObject.Properties['PrivateProps'] -and $null -ne $realObj.PrivateProps) { $realObj.PrivateProps } else { $realObj.Props }
                        $sKey = if ($usePrivStore) { $prop.Owner + '::' + $prop.Name } else { [string]$prop.Name }
                        $present = if ($storage -is [System.Collections.Specialized.OrderedDictionary]) { $storage.Contains($sKey) } else { $storage.ContainsKey($sKey) }
                        if ($present -and (Test-PhpTypedCellUninitialized $storage[$sKey] $storage $sKey)) { $present = $false }
                        if ($isUninitLazy -and $null -ne $realObj.LazyState.LazyProps -and $realObj.LazyState.LazyProps.Contains($sKey)) { $present = $false }
                        if (-not $present) { continue }
                        $valOut = $storage[$sKey]
                        if (-not $preserveRefCell -and (Is-PhpRefCell $valOut)) { $valOut = $valOut.Value }
                        [void]$entries.Add([pscustomobject]@{
                            Name=[string]$prop.Name; Visibility=[string]$declared.Visibility; Owner=[string]$declared.Owner
                            Present=$true; Value=$valOut
                        })
                    }
                }
            }
            foreach ($key in @($realObj.Props.Keys)) {
                if (-not $seen.Add([string]$key)) { continue }
                $dVal = $realObj.Props[$key]
                if (-not $preserveRefCell -and (Is-PhpRefCell $dVal)) { $dVal = $dVal.Value }
                [void]$entries.Add([pscustomobject]@{
                    Name=[string]$key; Visibility='public'; Owner=''; Present=$true; Value=$dVal
                })
            }
            return ,($entries.ToArray())
        }
        function Format-PhpPrintR($value, [int]$indent) {
            if (Is-PhpRefCell $value) { $value = $value.Value }
            $pad = ' ' * $indent
            if (Is-PhpArray $value) {
                $sb = [System.Text.StringBuilder]::new()
                [void]$sb.Append("Array`n" + $pad + "(`n")
                foreach ($key in @($value.Items.Keys)) {
                    [void]$sb.Append($pad + '    [' + (Get-PhpKeyHostText $key) + '] => ' +
                        (Format-PhpPrintR $value.Items[$key] ($indent + 8)) + "`n")
                }
                [void]$sb.Append($pad + ")`n")
                return $sb.ToString()
            }
            if ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'closure') {
                foreach ($seenObject in $state.DumpStack) {
                    if ([object]::ReferenceEquals($seenObject, $value)) { return "*RECURSION*" }
                }
                [void]$state.DumpStack.Add($value)
                try {
                    $cDef = $value.Definition
                    $cName = Get-PhpClosureDisplayName $value $cDef
                    $cFile = if ($null -ne $cDef -and $cDef.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$cDef.SourcePath)) { [string]$cDef.SourcePath } else { [string]$state.ScriptName }
                    $cLine = if ($null -ne $cDef -and $cDef.PSObject.Properties['DefinitionLine'] -and $null -ne $cDef.DefinitionLine) { [long]$cDef.DefinitionLine } else { [long]0 }
                    $cStaticArr = New-PhpArray
                    $seenStaticNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    $hasCStatic = $false
                    if ($null -ne $value.Captures -and $value.Captures.Count -gt 0) {
                        foreach ($ck in $value.Captures.Keys) {
                            [void]$seenStaticNames.Add([string]$ck)
                            Set-PhpArrayItem $cStaticArr ([string]$ck) $value.Captures[$ck] $false
                            $hasCStatic = $true
                        }
                    }
                    $cStaticPrefix = $cName + '|'
                    foreach ($fsKey in $state.FunctionStatics.Keys) {
                        if ($fsKey.StartsWith($cStaticPrefix, [System.StringComparison]::Ordinal)) {
                            $svName = $fsKey.Substring($cStaticPrefix.Length)
                            [void]$seenStaticNames.Add($svName)
                            Set-PhpArrayItem $cStaticArr $svName $state.FunctionStatics[$fsKey] $false
                            $hasCStatic = $true
                        }
                    }
                    foreach ($astSvDecl in (Get-PhpClosureStaticVarDecls $cDef)) {
                        if ($seenStaticNames.Add([string]$astSvDecl.Name)) {
                            $initStaticVal = if ($null -ne $astSvDecl.Init) { Evaluate-PhpClosureStaticInitialValue $astSvDecl.Init } else { $null }
                            Set-PhpArrayItem $cStaticArr ([string]$astSvDecl.Name) $initStaticVal $false
                            $hasCStatic = $true
                        }
                    }
                    $sb = [System.Text.StringBuilder]::new()
                    [void]$sb.Append("Closure Object`n" + $pad + "(`n")
                    [void]$sb.Append($pad + '    [name] => ' + $cName + "`n")
                    [void]$sb.Append($pad + '    [file] => ' + $cFile + "`n")
                    [void]$sb.Append($pad + '    [line] => ' + $cLine.ToString([Globalization.CultureInfo]::InvariantCulture) + "`n")
                    if ($hasCStatic) {
                        [void]$sb.Append($pad + '    [static] => ' + (Format-PhpPrintR $cStaticArr ($indent + 8)) + "`n")
                    }
                    if ($null -ne $value.BoundThis) {
                        [void]$sb.Append($pad + '    [this] => ' + (Format-PhpPrintR $value.BoundThis ($indent + 8)) + "`n")
                    }
                    $cParamsList = if ($null -ne $cDef -and $cDef.PSObject.Properties['Params']) { @($cDef.Params) } else { @() }
                    if ($cParamsList.Count -gt 0) {
                        $cParamArr = New-PhpArray
                        foreach ($cp in $cParamsList) {
                            $cpReq = (-not ($cp.PSObject.Properties['Variadic'] -and [bool]$cp.Variadic) -and ($null -eq $cp.Default -or ($cp.PSObject.Properties['DefaultIgnoredBeforeRequired'] -and [bool]$cp.DefaultIgnoredBeforeRequired)))
                            $cpLbl = if ($cpReq) { '<required>' } else { '<optional>' }
                            Set-PhpArrayItem $cParamArr ('$' + [string]$cp.Name) (To-PhpBytes $cpLbl) $false
                        }
                        [void]$sb.Append($pad + '    [parameter] => ' + (Format-PhpPrintR $cParamArr ($indent + 8)) + "`n")
                    }
                    [void]$sb.Append($pad + ")`n")
                    return $sb.ToString()
                } finally { $state.DumpStack.RemoveAt($state.DumpStack.Count - 1) }
            }
            if ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'first_class_callable') {
                foreach ($seenObject in $state.DumpStack) {
                    if ([object]::ReferenceEquals($seenObject, $value)) { return "*RECURSION*" }
                }
                [void]$state.DumpStack.Add($value)
                try {
                    $fnDisp = if ($value.Mode -ceq 'function') {
                        [string]$value.Name
                    } elseif ($value.Mode -ceq 'static') {
                        $ownStCls = if ($value.PSObject.Properties['MethodDef'] -and $null -ne $value.MethodDef) { [string]$value.MethodDef.Owner } else { [string]$value.Class }
                        (Format-PhpClassDisplayName $ownStCls) + '::' + [string]$value.Name
                    } else {
                        $ownCls = if ($value.PSObject.Properties['MethodDef'] -and $null -ne $value.MethodDef) { [string]$value.MethodDef.Owner } else { [string]$value.BoundThis.Class }
                        (Format-PhpClassDisplayName $ownCls) + '::' + [string]$value.Name
                    }
                    $fccDef = Get-PhpFccSignatureDef $value
                    $fccStaticArr = New-PhpArray
                    $seenFccStatic = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    $hasFccStatic = $false
                    $fccStaticScope = if ($value.Mode -ceq 'function') {
                        if ($null -ne $fccDef -and $fccDef.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$fccDef.Name)) { [string]$fccDef.Name } else { [string]$value.Name }
                    } else {
                        $sOwn = if ($null -ne $fccDef -and $fccDef.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$fccDef.Owner)) { [string]$fccDef.Owner } elseif ($value.Mode -ceq 'static') { [string]$value.Class } else { [string]$value.BoundThis.Class }
                        $sMeth = if ($null -ne $fccDef -and $fccDef.PSObject.Properties['Name']) { [string]$fccDef.Name } else { [string]$value.Name }
                        $sOwn + '::' + $sMeth
                    }
                    $fccStaticPrefix = $fccStaticScope + '|'
                    foreach ($fsKey in $state.FunctionStatics.Keys) {
                        if ($fsKey.StartsWith($fccStaticPrefix, [System.StringComparison]::Ordinal)) {
                            $svName = $fsKey.Substring($fccStaticPrefix.Length)
                            [void]$seenFccStatic.Add($svName)
                            Set-PhpArrayItem $fccStaticArr $svName $state.FunctionStatics[$fsKey] $false
                            $hasFccStatic = $true
                        }
                    }
                    if ($null -ne $fccDef) {
                        foreach ($astFccSv in (Get-PhpClosureStaticVarDecls $fccDef)) {
                            if ($seenFccStatic.Add([string]$astFccSv.Name)) {
                                $initFccVal = if ($null -ne $astFccSv.Init) { Evaluate-PhpClosureStaticInitialValue $astFccSv.Init } else { $null }
                                Set-PhpArrayItem $fccStaticArr ([string]$astFccSv.Name) $initFccVal $false
                                $hasFccStatic = $true
                            }
                        }
                    }
                    $sb = [System.Text.StringBuilder]::new()
                    [void]$sb.Append("Closure Object`n" + $pad + "(`n")
                    [void]$sb.Append($pad + '    [function] => ' + $fnDisp + "`n")
                    if ($hasFccStatic) {
                        [void]$sb.Append($pad + '    [static] => ' + (Format-PhpPrintR $fccStaticArr ($indent + 8)) + "`n")
                    }
                    if ($value.Mode -ceq 'method' -and $value.PSObject.Properties['BoundThis'] -and $null -ne $value.BoundThis) {
                        [void]$sb.Append($pad + '    [this] => ' + (Format-PhpPrintR $value.BoundThis ($indent + 8)) + "`n")
                    }
                    $paramList = if ($null -ne $fccDef) { @($fccDef.Params) } else { @() }
                    if ($paramList.Count -gt 0) {
                        $paramArr = New-PhpArray
                        foreach ($pp in $paramList) {
                            $isReq = ($null -eq $pp.Default -and -not ($pp.PSObject.Properties['Optional'] -and [bool]$pp.Optional) -and -not ($pp.PSObject.Properties['Variadic'] -and [bool]$pp.Variadic))
                            $pLabel = if ($isReq) { '<required>' } else { '<optional>' }
                            Set-PhpArrayItem $paramArr ('$' + [string]$pp.Name) (To-PhpBytes $pLabel) $false
                        }
                        [void]$sb.Append($pad + '    [parameter] => ' + (Format-PhpPrintR $paramArr ($indent + 8)) + "`n")
                    }
                    [void]$sb.Append($pad + ")`n")
                    return $sb.ToString()
                } finally { $state.DumpStack.RemoveAt($state.DumpStack.Count - 1) }
            }
            if (Is-PhpObject $value) {
                foreach ($seenObject in $state.DumpStack) {
                    if ([object]::ReferenceEquals($seenObject, $value)) { return "*RECURSION*" }
                }
                [void]$state.DumpStack.Add($value)
                try {
                    $sb = [System.Text.StringBuilder]::new()
                    $isEnum = ($state.Classes.ContainsKey($value.Class) -and
                        $state.Classes[$value.Class].PSObject.Properties['Enum'] -and $state.Classes[$value.Class].Enum)
                    $kind = if ($isEnum) { ' Enum' } else { ' Object' }
                    [void]$sb.Append((Format-PhpClassDisplayName ([string]$value.Class)) + $kind + "`n" + $pad + "(`n")
                    foreach ($entry in (Get-PhpObjectDumpEntries $value)) {
                        if (-not $entry.Present) { continue }
                        [void]$sb.Append($pad + '    [' + $entry.Name + $entry.PlainSuffix + '] => ' +
                            (Format-PhpPrintR $entry.Value ($indent + 8)) + "`n")
                    }
                    [void]$sb.Append($pad + ")`n")
                    return $sb.ToString()
                } finally { $state.DumpStack.RemoveAt($state.DumpStack.Count - 1) }
            }
            return (To-PhpText $value)
        }
        function Add-PhpReferenceIdentity($list, $value) {
            if ($list -is [Collections.Generic.HashSet[int]]) {
                return $list.Add([System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($value))
            }
            foreach($seen in $list){if([object]::ReferenceEquals($seen,$value)){return $false}}
            [void]$list.Add($value);return $true
        }
        function Add-PhpReferenceStore($context, $store, $globals=$null, $statics=$null) {
            if($null-eq$store -or $store.Count -eq 0 -or -not(Add-PhpReferenceIdentity $context.Stores $store)){return}
            foreach($key in $store.Keys) {
                if($null-ne$globals -and $globals.Contains($key)){continue}
                if($null-ne$statics -and $statics.Contains($key)){continue}
                $sv = $store[$key]
                if ($null -ne $sv -and $sv -is [pscustomobject]) { $context.Pending.Push($sv) }
            }
        }
        function Get-PhpReferenceOwnerCount($context, $cell) {
            for($i=0;$i-lt$context.Cells.Count;$i++) {
                if([object]::ReferenceEquals($context.Cells[$i],$cell)){return [long]$context.Counts[$i]}
            }
            return [long]0
        }
        function New-PhpEmptyReferenceContext {
            return [pscustomobject]@{
                Cells=[Collections.Generic.List[object]]::new()
                Counts=[Collections.Generic.List[long]]::new()
                ExpandedCells=[Collections.Generic.HashSet[int]]::new()
                Arrays=[Collections.Generic.HashSet[int]]::new()
                Objects=[Collections.Generic.HashSet[int]]::new()
                Stores=[Collections.Generic.HashSet[int]]::new()
                Pending=[Collections.Generic.Stack[object]]::new()
                DumpArrays=[Collections.Generic.List[object]]::new()
                ObjectHandleCounts=[Collections.Generic.Dictionary[int,long]]::new()
            }
        }
        function Test-PhpValuesContainRefCell($roots) {
            if ($null -eq $roots) { return $false }
            $visited = $null
            $stack = $null
            foreach ($r in @($roots)) {
                if ($null -eq $r -or $r -isnot [pscustomobject]) { continue }
                if ($null -eq $stack) {
                    $stack = [Collections.Generic.Stack[object]]::new()
                    $visited = [Collections.Generic.HashSet[int]]::new()
                }
                $stack.Push($r)
            }
            if ($null -eq $stack) { return $false }
            $steps = 0
            while ($stack.Count -gt 0) {
                $steps++
                if ($steps -gt 128) { return $true }
                $cur = $stack.Pop()
                if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue }
                if (Is-PhpRefCell $cur) { return $true }
                if (Is-PhpArray $cur) {
                    $hid = [Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur.ReferenceBacking)
                    if (-not $visited.Add($hid)) { continue }
                    if (-not [bool]$cur.ReferenceCellsKnownAbsent) { return $true }
                    foreach ($kv in $cur.Items.Values) {
                        if ($kv -is [pscustomobject]) { $stack.Push($kv) }
                    }
                    continue
                }
                if (Is-PhpObject $cur) {
                    $hid = [Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                    if (-not $visited.Add($hid)) { continue }
                    if ($cur.Class -ieq 'WeakReference' -or $cur.Class -ieq 'WeakMap' -or $cur.Class -ieq 'WeakMapIterator') { return $true }
                    foreach ($pv in $cur.Props.Values) {
                        if ($pv -is [pscustomobject]) { $stack.Push($pv) }
                    }
                    if ($cur.PSObject.Properties['PrivateProps'] -and $null -ne $cur.PrivateProps) {
                        foreach ($pv in $cur.PrivateProps.Values) {
                            if ($pv -is [pscustomobject]) { $stack.Push($pv) }
                        }
                    }
                    if ($cur.PSObject.Properties['LazyState'] -and $null -ne $cur.LazyState -and $cur.LazyState.Mode -ceq 'proxy' -and [bool]$cur.LazyState.Initialized -and $null -ne $cur.LazyState.RealInstance) {
                        $stack.Push($cur.LazyState.RealInstance)
                    }
                    continue
                }
                if ($cur.PSObject.Properties['PhpType'] -and $cur.PhpType -ceq 'closure') {
                    $hid = [Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                    if (-not $visited.Add($hid)) { continue }
                    if ($null -ne $cur.Captures) {
                        foreach ($cv in $cur.Captures.Values) {
                            if ($cv -is [pscustomobject]) { $stack.Push($cv) }
                        }
                    }
                    if ($null -ne $cur.BoundThis -and $cur.BoundThis -is [pscustomobject]) { $stack.Push($cur.BoundThis) }
                }
            }
            return $false
        }
        function New-PhpReferenceContext($additionalRoots) {
            $context=[pscustomobject]@{
                Cells=[Collections.Generic.List[object]]::new()
                Counts=[Collections.Generic.List[long]]::new()
                ExpandedCells=[Collections.Generic.HashSet[int]]::new()
                Arrays=[Collections.Generic.HashSet[int]]::new()
                Objects=[Collections.Generic.HashSet[int]]::new()
                Stores=[Collections.Generic.HashSet[int]]::new()
                Pending=[Collections.Generic.Stack[object]]::new()
                DumpArrays=[Collections.Generic.List[object]]::new()
                ObjectHandleCounts=[Collections.Generic.Dictionary[int,long]]::new()
            }
            Add-PhpReferenceStore $context $state.Globals
            Add-PhpReferenceStore $context $state.FunctionStatics
            Add-PhpReferenceStore $context $state.Vars $state.GlobalBindings $state.StaticBindings
            foreach($frame in $state.ReferenceOwnerFrames) {
                Add-PhpReferenceStore $context $frame.Vars $frame.Globals $frame.Statics
            }
            foreach($definition in $state.Classes.Values) {
                if($definition.PSObject.Properties['StaticValues'] -and $null -ne $definition.StaticValues -and $definition.StaticValues.Count -gt 0){Add-PhpReferenceStore $context $definition.StaticValues}
                if($definition.PSObject.Properties['Enum'] -and [bool]$definition.Enum -and $definition.PSObject.Properties['EnumCases']){
                    foreach($ec in @($definition.EnumCases)){$context.Pending.Push($ec)}
                }
            }
            foreach($root in $state.ReferenceTemporaryRoots){ if ($null -ne $root -and $root -is [pscustomobject]) { $context.Pending.Push($root) } }
            foreach($root in $additionalRoots){ if ($null -ne $root -and $root -is [pscustomobject]) { $context.Pending.Push($root) } }
            while($context.Pending.Count-gt0) {
                $value=$context.Pending.Pop()
                if($null-eq$value -or $value -isnot [pscustomobject]){continue}
                if(Is-PhpRefCell $value) {
                    $found=$false
                    for($i=0;$i-lt$context.Cells.Count;$i++) {
                        if([object]::ReferenceEquals($context.Cells[$i],$value)){$context.Counts[$i]++;$found=$true;break}
                    }
                    if(-not$found){[void]$context.Cells.Add($value);[void]$context.Counts.Add([long]1)}
                    if(Add-PhpReferenceIdentity $context.ExpandedCells $value){ if ($null -ne $value.Value -and $value.Value -is [pscustomobject]) { $context.Pending.Push($value.Value) } }
                    continue
                }
                if(Is-PhpArray $value) {
                    if(-not$value.PSObject.Properties['ReferenceBacking']){throw 'ALL PHP: missing logical array backing metadata'}
                    if(Add-PhpReferenceIdentity $context.Arrays $value.ReferenceBacking) {
                        foreach($elem in $value.Items.Values){ if ($null -ne $elem -and $elem -is [pscustomobject]) { $context.Pending.Push($elem) } }
                    }
                    continue
                }
                if(Is-PhpObject $value) {
                    $ohid = [Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($value)
                    if ($context.ObjectHandleCounts.ContainsKey($ohid)) { $context.ObjectHandleCounts[$ohid]++ }
                    else { $context.ObjectHandleCounts[$ohid] = [long]1 }
                    if(Add-PhpReferenceIdentity $context.Objects $value){
                        Add-PhpReferenceStore $context $value.Props
                        if($value.PSObject.Properties['PrivateProps'] -and $null -ne $value.PrivateProps){Add-PhpReferenceStore $context $value.PrivateProps}
                        if($value.PSObject.Properties['LazyState'] -and $null -ne $value.LazyState -and $value.LazyState.Mode -ceq 'proxy' -and [bool]$value.LazyState.Initialized -and $null -ne $value.LazyState.RealInstance){
                            $context.Pending.Push($value.LazyState.RealInstance)
                        }
                        if($value.Class -ieq 'WeakMap' -and $value.PSObject.Properties['WeakEntries']) {
                            foreach ($we in $value.WeakEntries) { $context.Pending.Push($we.ValueCell) }
                        }
                        if($value.Class -ieq 'WeakMapIterator' -and $value.PSObject.Properties['CurrentCell'] -and $null -ne $value.CurrentCell) {
                            $context.Pending.Push($value.CurrentKey)
                            $context.Pending.Push($value.CurrentCell)
                        }
                    }
                    continue
                }
                if($value.PSObject.Properties['PhpType'] -and $value.PhpType-ceq'closure') {
                    if(Add-PhpReferenceIdentity $context.Objects $value){Add-PhpReferenceStore $context $value.Captures}
                }
            }
            return $context
        }
        # Traversal metadata has keys/entry identities/cursors and weak host
        # links only. OrderedDictionary and existing RefCell remain PHP storage.
        function New-PhpTraversalStorage {
            return [pscustomobject]@{
                Entries=[Collections.Generic.List[object]]::new()
                Live=[Collections.Generic.Dictionary[object,object]]::new()
                Members=[Collections.Generic.List[object]]::new()
                Shared=$false
            }
        }
        function Add-PhpTraversalMember($storage,$array) {
            [void]$storage.Members.Add([WeakReference]::new($array))
        }
        function Ensure-PhpTraversalStorageReady($array) {
            $storage = $array.TraversalStorage
            if ($null -eq $storage) {
                $storage = New-PhpTraversalStorage
                $array.TraversalStorage = $storage
            }
            if ($array.Items.Count -gt 0 -and $storage.Entries.Count -eq 0) {
                foreach ($k in $array.Items.Keys) {
                    $entry = [pscustomobject]@{Identity=[object]::new();Key=$k;Live=$true}
                    [void]$storage.Entries.Add($entry)
                    $storage.Live[$k] = $entry
                }
            }
        }
        function Add-PhpTraversalEntry($array,$key) {
            Ensure-PhpTraversalStorageReady $array
            $storage=$array.TraversalStorage
            if($storage.Live.ContainsKey($key)){return}
            if(-not$array.Items.Contains($key)){throw 'ALL PHP: traversal entry without a canonical array slot'}
            $entry=[pscustomobject]@{Identity=[object]::new();Key=$key;Live=$true}
            [void]$storage.Entries.Add($entry);$storage.Live[$key]=$entry
        }
        function Remove-PhpTraversalEntry($array,$key) {
            Ensure-PhpTraversalStorageReady $array
            $storage=$array.TraversalStorage
            if($storage.Live.ContainsKey($key)){
                $storage.Live[$key].Live=$false;[void]$storage.Live.Remove($key)
            }
        }
        function Copy-PhpTraversalStorage($source,$copy) {
            if ($null -eq $source.TraversalStorage) { Ensure-PhpTraversalStorageReady $source }
            $storage=$source.TraversalStorage;$storage.Shared=$true
            $copy.TraversalStorage=$storage;Add-PhpTraversalMember $storage $copy
        }
        function Separate-PhpTraversalStorage($array) {
            $old=$array.TraversalStorage
            if($null -eq $old -or -not$old.Shared){return}
            Ensure-PhpTraversalStorageReady $array
            $replacement=New-PhpTraversalStorage
            foreach($entry in $old.Entries){
                $clone=[pscustomobject]@{Identity=$entry.Identity;Key=$entry.Key;Live=$entry.Live}
                [void]$replacement.Entries.Add($clone)
                if($clone.Live){$replacement.Live[$clone.Key]=$clone}
            }
            # Native COW duplicates registered cursor positions, not just keys.
            # A fetch consumes this copy chain on either match or reset.
            foreach($cursor in $state.ForeachIterators){
                $bindings=@($cursor.Primary)+@($cursor.Copies.ToArray())
                foreach($binding in $bindings){
                    if([object]::ReferenceEquals($binding.Storage,$old)){
                        [void]$cursor.Copies.Add([pscustomobject]@{Storage=$replacement;Position=$binding.Position})
                        break
                    }
                }
            }
            $array.TraversalStorage=$replacement;Add-PhpTraversalMember $replacement $array
        }
        function Get-PhpTraversalCell($array,$key) {
            $value=$array.Items[$key]
            if(Is-PhpRefCell $value){return $value}
            $cell=[pscustomobject]@{PhpType='refcell';Value=(Copy-PhpValue $value)}
            $storage=$array.TraversalStorage
            # Eager managed copies of one logical hash must see newly created
            # reference slots until their next COW separation. Weak metadata
            # links do not become PHP reference owners.
            for($index=$storage.Members.Count-1;$index-ge0;$index--){
                $member=$storage.Members[$index].Target
                if($null-eq$member){$storage.Members.RemoveAt($index);continue}
                if([object]::ReferenceEquals($member.TraversalStorage,$storage)-and$member.Items.Contains($key)){
                    $member.Items[$key]=$cell;$member.ReferenceCellsKnownAbsent=$false
                }
            }
            return $cell
        }
        function Get-PhpRefCellCount($refCtx, $cell) {
            if ($null -eq $refCtx -or -not (Is-PhpRefCell $cell)) { return [long]0 }
            for ($ri = 0; $ri -lt $refCtx.Cells.Count; $ri++) {
                if ([object]::ReferenceEquals($refCtx.Cells[$ri], $cell)) { return [long]$refCtx.Counts[$ri] }
            }
            return [long]0
        }
        function New-PhpLiveIterator($array) {
            Ensure-PhpTraversalStorageReady $array
            $cursor=[pscustomobject]@{
                Primary=[pscustomobject]@{Storage=$array.TraversalStorage;Position=0}
                Copies=[Collections.Generic.List[object]]::new()
            }
            [void]$state.ForeachIterators.Add($cursor)
            return $cursor
        }
        function Remove-PhpLiveIterator($cursor) {
            for($index=$state.ForeachIterators.Count-1;$index-ge0;$index--){
                if([object]::ReferenceEquals($state.ForeachIterators[$index],$cursor)){
                    $state.ForeachIterators.RemoveAt($index);$cursor.Copies.Clear();return
                }
            }
            throw 'ALL PHP: live iterator lifetime mismatch'
        }
        function Read-PhpLiveIterator($cursor,$array) {
            $storage=$array.TraversalStorage
            if(-not[object]::ReferenceEquals($cursor.Primary.Storage,$storage)){
                $match=$null
                foreach($copy in $cursor.Copies){if([object]::ReferenceEquals($copy.Storage,$storage)){$match=$copy;break}}
                if($null-eq$match){
                    # FE_FETCH_RW pos_ex separates only an unrelated shared
                    # replacement. Same-hash and linked-copy fetches do not.
                    $cursor.Copies.Clear()
                    Separate-PhpReferenceBacking $array
                    $storage=$array.TraversalStorage
                    $cursor.Primary=[pscustomobject]@{Storage=$storage;Position=0}
                }
                else{$cursor.Primary=[pscustomobject]@{Storage=$storage;Position=$match.Position}}
                $cursor.Copies.Clear()
            }
            $binding=$cursor.Primary
            while($binding.Position-lt$storage.Entries.Count){
                $entry=$storage.Entries[$binding.Position];$binding.Position++
                if(-not$entry.Live){continue}
                if(-not$array.Items.Contains($entry.Key)){throw 'ALL PHP: live iterator metadata diverged from canonical array'}
                return [pscustomobject]@{Key=$entry.Key;Cell=(Get-PhpTraversalCell $array $entry.Key)}
            }
            return $null
        }
        function Rebuild-PhpTraversalStorage($array,$replacement,[int]$prepended) {
            $storage=$array.TraversalStorage;$anchors=[Collections.Generic.List[object]]::new()
            foreach($cursor in $state.ForeachIterators){
                foreach($binding in (@($cursor.Primary)+@($cursor.Copies.ToArray()))){
                    if(-not[object]::ReferenceEquals($binding.Storage,$storage)){continue}
                    $identity=$null
                    for($position=$binding.Position;$position-lt$storage.Entries.Count;$position++){
                        $entry=$storage.Entries[$position]
                        if($entry.Live){$identity=$entry.Identity;break}
                    }
                    [void]$anchors.Add([pscustomobject]@{Binding=$binding;Identity=$identity})
                }
            }
            $keys=@($replacement.Items.Keys);$entries=[Collections.Generic.List[object]]::new()
            $live=[Collections.Generic.Dictionary[object,object]]::new()
            for($index=0;$index-lt$prepended;$index++){
                $entry=[pscustomobject]@{Identity=[object]::new();Key=$keys[$index];Live=$true}
                [void]$entries.Add($entry);$live[$entry.Key]=$entry
            }
            $index=$prepended
            foreach($entry in $storage.Entries){
                if(-not$entry.Live){continue}
                if(-not$array.Items.Contains($entry.Key)){throw 'ALL PHP: rebuild lost a live canonical slot'}
                if($index-ge$keys.Count){throw 'ALL PHP: rebuild key mapping underflow'}
                $mapped=[pscustomobject]@{Identity=$entry.Identity;Key=$keys[$index];Live=$true};$index++
                [void]$entries.Add($mapped);$live[$mapped.Key]=$mapped
            }
            if($index-ne$keys.Count){throw 'ALL PHP: rebuild key mapping overflow'}
            $storage.Entries=$entries;$storage.Live=$live
            foreach($anchor in $anchors){
                $position=$entries.Count
                if($null-ne$anchor.Identity){
                    for($index=0;$index-lt$entries.Count;$index++){
                        if([object]::ReferenceEquals($entries[$index].Identity,$anchor.Identity)){$position=$index;break}
                    }
                }
                $anchor.Binding.Position=$position
            }
        }

        function Separate-PhpReferenceBacking($array, [bool]$force = $false) {
            if(-not(Is-PhpArray $array)){throw 'ALL PHP: logical backing separation requires array'}
            Separate-PhpTraversalStorage $array
            if (-not $force -and -not ($array.PSObject.Properties['ReferenceBackingShared'] -and [bool]$array.ReferenceBackingShared)) {
                return
            }
            $oldBackingHid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($array.ReferenceBacking)
            $rekeyTracked = ($null -ne $state -and $state.ContainsKey('TrackedArrays') -and $state.TrackedArrays.ContainsKey($oldBackingHid) -and [object]::ReferenceEquals($state.TrackedArrays[$oldBackingHid], $array))
            # Reference-free arrays can separate without traversing the live graph.
            # Every existing reference-slot writer invalidates this exact absence bit.
            if($array.ReferenceCellsKnownAbsent){
                $array.ReferenceBacking=[object]::new()
                $array.ReferenceBackingShared=$false
                if($rekeyTracked){
                    [void]$state.TrackedArrays.Remove($oldBackingHid)
                    $state.TrackedArrays[[System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($array.ReferenceBacking)] = $array
                }
                return
            }
            $hasRefCellItem = $false
            foreach ($rv in $array.Items.Values) {
                if (Is-PhpRefCell $rv) { $hasRefCellItem = $true; break }
            }
            if (-not $hasRefCellItem) {
                $array.ReferenceCellsKnownAbsent = $true
                $array.ReferenceBacking = [object]::new()
                $array.ReferenceBackingShared = $false
                if ($rekeyTracked) {
                    [void]$state.TrackedArrays.Remove($oldBackingHid)
                    $state.TrackedArrays[[System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($array.ReferenceBacking)] = $array
                }
                return
            }
            $context=New-PhpReferenceContext @($array)
            $array.ReferenceCellsKnownAbsent=$true
            foreach($key in @($array.Items.Keys)) {
                $entry=$array.Items[$key]
                if(Is-PhpRefCell $entry) {
                    if((Get-PhpReferenceOwnerCount $context $entry)-le1){
                        $isSelfRefCycle = $false
                        if ($null -ne $entry.Value -and $entry.Value -is [pscustomobject]) {
                            $cyVisArr = [Collections.Generic.HashSet[int]]::new()
                            $cyVisCell = [Collections.Generic.HashSet[int]]::new()
                            $cyStack = [Collections.Generic.Stack[object]]::new()
                            $cyStack.Push($entry.Value)
                            while ($cyStack.Count -gt 0) {
                                $curCy = $cyStack.Pop()
                                if ($null -eq $curCy -or $curCy -isnot [pscustomobject]) { continue }
                                if (Is-PhpRefCell $curCy) {
                                    if ($cyVisCell.Add([Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($curCy)) -and $null -ne $curCy.Value -and $curCy.Value -is [pscustomobject]) {
                                        $cyStack.Push($curCy.Value)
                                    }
                                    continue
                                }
                                if (Is-PhpArray $curCy) {
                                    if ([object]::ReferenceEquals($curCy, $array) -or [object]::ReferenceEquals($curCy.ReferenceBacking, $array.ReferenceBacking)) {
                                        $isSelfRefCycle = $true
                                        break
                                    }
                                    if ($cyVisArr.Add([Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($curCy))) {
                                        foreach ($cyEl in $curCy.Items.Values) {
                                            if ($null -ne $cyEl -and $cyEl -is [pscustomobject]) { $cyStack.Push($cyEl) }
                                        }
                                    }
                                }
                            }
                        }
                        if ($isSelfRefCycle) { $array.ReferenceCellsKnownAbsent=$false }
                        else { $array.Items[$key]=Copy-PhpValue $entry.Value }
                    }
                    else{$array.ReferenceCellsKnownAbsent=$false}
                }
            }
            $array.ReferenceBacking=[object]::new()
            $array.ReferenceBackingShared=$false
            if($rekeyTracked){
                [void]$state.TrackedArrays.Remove($oldBackingHid)
                $state.TrackedArrays[[System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($array.ReferenceBacking)] = $array
            }
        }
        function Add-PhpReferenceArgumentRoot($value) {
            if($null-ne$value -and $value.PSObject.Properties['PhpType']) {
                if($value.PhpType-ceq'named_argument'){Add-PhpReferenceArgumentRoot $value.Value;return}
                if($value.PhpType-ceq'refargument'){[void]$state.ReferenceTemporaryRoots.Add($value.Cell);return}
            }
            [void]$state.ReferenceTemporaryRoots.Add($value)
        }
        function Remove-PhpReferenceTemporaryRoots([int]$start) {
            if($start-lt0 -or $start-gt$state.ReferenceTemporaryRoots.Count){throw 'ALL PHP: reference temporary lifetime mismatch'}
            if($state.ReferenceTemporaryRoots.Count-gt$start){$state.ReferenceTemporaryRoots.RemoveRange($start,$state.ReferenceTemporaryRoots.Count-$start)}
        }
        function Update-PhpNextIndex($array, [long]$integerKey) {
            if($integerKey-ge$array.NextIndex){
                if($integerKey-eq[long]::MaxValue){$array.NextIndex=[long]::MaxValue}
                else{$array.NextIndex=[long]($integerKey+1)}
            }
        }
        function Allocate-PhpAppendKey($array) {
            $index=[long]$array.NextIndex
            if($index-eq[long]::MinValue){$index=[long]0}
            $key=New-PhpIntegerKey $index
            if($array.Items.Contains($key)){
                Throw-PhpError 'Error' 'Cannot add element to the array as the next element is already occupied'
            }
            Update-PhpNextIndex $array $index
            return $key
        }
        function New-PhpArray {
            $storage=New-PhpTraversalStorage
            $array=[pscustomobject]@{
                PhpType='array'
                ReferenceBacking=[object]::new()
                ReferenceBackingShared=$false
                ReferenceCellsKnownAbsent=$true
                TraversalStorage=$storage
                Items=[System.Collections.Specialized.OrderedDictionary]::new()
                NextIndex=[long]::MinValue
                InternalPointer=0
            }
            Add-PhpTraversalMember $storage $array
            return $array
        }
        function Is-PhpArray($value) {
            return ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and
                $value.PhpType -ceq 'array')
        }
        function Is-PhpObject($value) {
            return ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and
                $value.PhpType -ceq 'object' -and
                -not ($value.PSObject.Properties['IsPhpResource'] -and [bool]$value.IsPhpResource))
        }
        function Copy-PhpValue($value, [int]$depth = 0) {
            if (-not ($value -is [pscustomobject])) {
                if ($value -is [string]) { return [AllPhp.ByteValues.PhpBytes]::FromUtf8($value) }
                return $value
            }
            if (-not (Is-PhpArray $value)) { return (ConvertTo-PhpOwnedValue $value) }
            if ($null -ne $state -and $state.ContainsKey('KeyEvalTargetArray') -and $null -ne $state['KeyEvalTargetArray'] -and [object]::ReferenceEquals($value, $state['KeyEvalTargetArray'])) {
                $state['KeyEvalTargetCaptured'] = $true
            }
            $rootCopy = New-PhpArray
            $copyStack = [System.Collections.Generic.Stack[object]]::new()
            $copyStack.Push([pscustomobject]@{ Src = $value; Dst = $rootCopy })
            while ($copyStack.Count -gt 0) {
                $cf = $copyStack.Pop()
                $srcArr = $cf.Src
                $dstArr = $cf.Dst
                if (-not $srcArr.ReferenceCellsKnownAbsent) { Separate-PhpReferenceBacking $srcArr $true }
                # Clone directly to preserve insertion order and NextIndex. Do not
                # call Set-PhpArrayItem, which also copies incoming array values.
                if (-not [AllPhp.ByteValues.PhpKey]::TryCopyFlatDictionary($srcArr.Items, $dstArr.Items)) {
                    foreach ($key in $srcArr.Items.Keys) {
                        $el = $srcArr.Items[$key]
                        if ($el -is [pscustomobject] -and $el.PSObject.Properties['PhpType'] -and $el.PhpType -ceq 'array') {
                            if ($null -ne $state -and $state.ContainsKey('KeyEvalTargetArray') -and $null -ne $state['KeyEvalTargetArray'] -and [object]::ReferenceEquals($el, $state['KeyEvalTargetArray'])) {
                                $state['KeyEvalTargetCaptured'] = $true
                            }
                            $subCopy = New-PhpArray
                            $dstArr.Items[$key] = $subCopy
                            $copyStack.Push([pscustomobject]@{ Src = $el; Dst = $subCopy })
                        } elseif ($el -is [string]) {
                            $dstArr.Items[$key] = [AllPhp.ByteValues.PhpBytes]::FromUtf8($el)
                        } else {
                            $dstArr.Items[$key] = $el
                        }
                    }
                }
                if ($srcArr.PSObject.Properties['AllocatedMemoryBytes'] -and [long]$srcArr.AllocatedMemoryBytes -gt 0) {
                    $dstArr | Add-Member -NotePropertyName AllocatedMemoryBytes -NotePropertyValue ([long]$srcArr.AllocatedMemoryBytes) -Force
                    $srcArr.AllocatedMemoryBytes = [long]0
                }
                Copy-PhpTraversalStorage $srcArr $dstArr
                $dstArr.ReferenceBacking = $srcArr.ReferenceBacking
                $dstArr.ReferenceCellsKnownAbsent = $srcArr.ReferenceCellsKnownAbsent
                $srcArr.ReferenceBackingShared = $true
                $dstArr.ReferenceBackingShared = $true
                $dstArr.NextIndex = $srcArr.NextIndex
                $dstArr.InternalPointer = if ($srcArr.PSObject.Properties['InternalPointer']) { [int]$srcArr.InternalPointer } else { 0 }
            }
            return $rootCopy
        }
        function Get-PhpStaticScopeKey {
            if ($state.ContainsKey('CurrentStaticScope') -and -not [string]::IsNullOrEmpty([string]$state['CurrentStaticScope'])) {
                return [string]$state['CurrentStaticScope']
            }
            if (-not [string]::IsNullOrEmpty([string]$state.CurrentCallable)) {
                return [string]$state.CurrentCallable
            }
            return '{main}'
        }
        function Get-PhpVariableSlot([string]$name) {
            # CLI-provided server data is a superglobal, including inside user
            # function frames. Existing non-host runs retain their prior setup.
            if (($name -ceq '_SESSION' -and -not $state.Vars.ContainsKey($name)) -or ($name -cin @('_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST') -and $state.Globals.ContainsKey($name))) {
                return [pscustomobject]@{ Store=$state.Globals; Key=$name }
            }
            if ($state.GlobalBindings.Contains($name)) {
                return [pscustomobject]@{ Store=$state.Globals; Key=$name }
            }
            if ($state.StaticBindings.Contains($name)) {
                $callableScope = Get-PhpStaticScopeKey
                return [pscustomobject]@{
                    Store=$state.FunctionStatics; Key=($callableScope + '|' + $name)
                }
            }
            return [pscustomobject]@{ Store=$state.Vars; Key=$name }
        }
        function Get-PhpVariableValue([string]$name) {
            if ($name -ceq 'GLOBALS') {
                # Read-only snapshot of the global symbol table.
                $snapshot = New-PhpArray
                foreach ($globalName in @($state.Globals.Keys)) {
                    $globalValue = $state.Globals[$globalName]
                    if (Is-PhpRefCell $globalValue) {
                        $gKeyObj = To-PhpKey ([string]$globalName)
                        $snapshot.Items[$gKeyObj] = $globalValue
                    } else {
                        Set-PhpArrayItem $snapshot ([string]$globalName) $globalValue $false
                    }
                }
                return $snapshot
            }
            $slot=Get-PhpVariableSlot $name
            if (-not $slot.Store.ContainsKey($slot.Key)) {
                if ($state.GlobalBindings.Contains($name)) { return $null }
                if ($name -ceq 'this' -and $state.QuietDepth -eq 0) {
                    Throw-PhpError 'Error' 'Using $this when not in object context' 'ALL PHP: Using $this when not in object context'
                }
                if (($PhpDiagnostics -or $isCli) -and $state.QuietDepth -eq 0) {
                    $undefLabel = if ($name -cin @('_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION','GLOBALS')) { 'Undefined global variable $' } else { 'Undefined variable $' }
                    Write-PhpDiagnostic 2 ($undefLabel + $name)
                    return $null
                }
                throw "ALL PHP: Undefined variable '$name'"
            }
            $value=$slot.Store[$slot.Key]
            if (Is-PhpRefCell $value) { return $value.Value }
            return $value
        }
        function Test-PhpTypedCellUninitialized($val, $store, $key) {
            if (-not (Is-PhpRefCell $val)) { return $false }
            if (-not $val.PSObject.Properties['TypedTargets'] -or $null -eq $val.TypedTargets) { return $false }
            foreach ($tt in $val.TypedTargets) {
                if ([object]::ReferenceEquals($tt.Store, $store) -and $tt.Key -ceq [string]$key) {
                    return (-not [bool]$tt.Initialized)
                }
            }
            return $false
        }
        function Test-PhpTypeSpecMatchesDirect($value, [string]$typeName) {
            if ([string]::IsNullOrEmpty($typeName)) { return $true }
            $body = $typeName
            if ($body.StartsWith('?')) {
                if ($null -eq $value) { return $true }
                $body = $body.Substring(1)
            }
            foreach ($variant in $body.Split([char]'|')) {
                $vClean = $variant.Trim()
                if ($vClean.StartsWith('(') -and $vClean.EndsWith(')')) {
                    $vClean = $vClean.Substring(1, $vClean.Length - 2)
                }
                $all = $true
                foreach ($part in $vClean.Split([char]'&')) {
                    if (-not (Test-PhpTypeAtom $value $part)) { $all = $false; break }
                }
                if ($all) { return $true }
            }
            return $false
        }
        function Test-PhpStrictSameTypedValue($a, $b) {
            if ($null -eq $a -and $null -eq $b) { return $true }
            if ($null -eq $a -or $null -eq $b) { return $false }
            if ($a -is [bool] -and $b -is [bool]) { return ($a -eq $b) }
            if ($a -is [long] -and $b -is [long]) { return ($a -eq $b) }
            if ($a -is [double] -and $b -is [double]) {
                if ([double]::IsNaN($a) -and [double]::IsNaN($b)) { return $true }
                return ($a -eq $b)
            }
            if ((Is-PhpStringValue $a) -and (Is-PhpStringValue $b)) {
                return ((Get-PhpHostText (To-PhpBytes $a)) -ceq (Get-PhpHostText (To-PhpBytes $b)))
            }
            if ((Is-PhpObject $a) -and (Is-PhpObject $b)) { return [object]::ReferenceEquals($a, $b) }
            if ((Is-PhpArray $a) -and (Is-PhpArray $b)) {
                if ([object]::ReferenceEquals($a, $b)) { return $true }
                if ($a.Items.Count -ne $b.Items.Count) { return $false }
                return ((Compare-Values $a $b) -eq 0)
            }
            if ((Get-PhpBuiltinTypeName $a) -cne (Get-PhpBuiltinTypeName $b)) { return $false }
            return ($a -eq $b)
        }
        function Set-PhpRefCellValue($cell, $value, [bool]$strict = ([bool](Get-PhpDirectCallPolicy).ArgumentStrict), [string]$roleOverride = 'property_ref') {
            $origVal = Copy-PhpValue $value
            $coerced = $origVal
            $hasActiveTypedTarget = $false
            if ($cell.PSObject.Properties['TypedTargets'] -and $null -ne $cell.TypedTargets -and $cell.TypedTargets.Count -gt 0) {
                $activeTargets = [System.Collections.Generic.List[object]]::new()
                for ($ti = $cell.TypedTargets.Count - 1; $ti -ge 0; $ti--) {
                    $tt = $cell.TypedTargets[$ti]
                    $stillBound = if ($tt.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                        $tt.Store.Contains($tt.Key) -and [object]::ReferenceEquals($tt.Store[$tt.Key], $cell)
                    } else {
                        $tt.Store.ContainsKey($tt.Key) -and [object]::ReferenceEquals($tt.Store[$tt.Key], $cell)
                    }
                    if (-not $stillBound) {
                        $cell.TypedTargets.RemoveAt($ti)
                    }
                }
                foreach ($tt in $cell.TypedTargets) { [void]$activeTargets.Add($tt) }
                if ($activeTargets.Count -gt 0) {
                    $hasActiveTypedTarget = $true
                    $candValues = [System.Collections.Generic.List[object]]::new()
                    foreach ($tt in $activeTargets) {
                        $propCtx = [pscustomobject]@{
                            Role = $roleOverride
                            Display = ((Format-PhpClassDisplayName ([string]$tt.Declared.Owner)) + '::$' + [string]$tt.Declared.Name)
                            Owner = [string]$tt.Declared.Owner
                            ParameterName = [string]$tt.Declared.Name
                        }
                        $cv = Copy-PhpValue (Convert-PhpTypedValue $origVal ([string]$tt.Declared.TypeName) ('property ' + $tt.Declared.Name) $strict $propCtx)
                        [void]$candValues.Add($cv)
                    }
                    if ($candValues.Count -gt 1) {
                        $firstCand = $candValues[0]
                        for ($ci = 1; $ci -lt $candValues.Count; $ci++) {
                            if (-not (Test-PhpStrictSameTypedValue $firstCand $candValues[$ci])) {
                                $propDescs = [System.Collections.Generic.List[string]]::new()
                                foreach ($tt in $activeTargets) {
                                    [void]$propDescs.Add('property ' + (Format-PhpClassDisplayName ([string]$tt.Declared.Owner)) + '::$' + [string]$tt.Declared.Name + ' of type ' + (Get-PhpDeclaredTypeDisplay ([string]$tt.Declared.TypeName)))
                                }
                                $heldListStr = if ($propDescs.Count -eq 2) {
                                    $propDescs[0] + ' and ' + $propDescs[1]
                                } else {
                                    ($propDescs[0..($propDescs.Count - 2)] -join ', ') + ' and ' + $propDescs[$propDescs.Count - 1]
                                }
                                $actualForIncompat = Get-PhpBuiltinTypeName $origVal
                                Throw-PhpError 'TypeError' ('Cannot assign ' + $actualForIncompat + ' to reference held by ' + $heldListStr + ', as this would result in an inconsistent type conversion')
                            }
                        }
                    }
                    $coerced = $candValues[0]
                    foreach ($tt in $activeTargets) { $tt.Initialized = $true }
                }
            }
            $oldCellVal = $cell.Value
            if ($hasActiveTypedTarget) {
                $cell.Value = $coerced
                if ((Is-PhpObject $oldCellVal) -and $state.TrackedObjects.Count -gt 0) {
                    [void](Reclaim-PhpUnreachableObjects $coerced $null $false $true)
                }
            } else {
                if ((Is-PhpObject $oldCellVal) -and $state.TrackedObjects.Count -gt 0) {
                    $cell.Value = $null
                    [void](Reclaim-PhpUnreachableObjects $coerced $null $false $true)
                }
                $cell.Value = $coerced
            }
        }
        function Set-PhpVariableValue([string]$name, $value, [bool]$strict = ([bool](Get-PhpDirectCallPolicy).ArgumentStrict), [string]$refRole = 'property_ref') {
            $slot=Get-PhpVariableSlot $name
            if ($slot.Store.ContainsKey($slot.Key)) {
                $oldVarVal = $slot.Store[$slot.Key]
                if (Is-PhpRefCell $oldVarVal) {
                    if ($oldVarVal.Value -is [pscustomobject]) { Add-PhpGcRootReleaseCount $oldVarVal.Value; Add-PhpGcPossibleRoot $oldVarVal.Value }
                    Set-PhpRefCellValue $oldVarVal $value $strict $refRole
                } else {
                    if ($oldVarVal -is [pscustomobject]) { Add-PhpGcRootReleaseCount $oldVarVal; Add-PhpGcPossibleRoot $oldVarVal }
                    $slot.Store[$slot.Key]=Copy-PhpValue $value
                }
            } else {
                $slot.Store[$slot.Key]=Copy-PhpValue $value
            }
        }
        function Get-PhpVariableCell([string]$name) {
            $slot=Get-PhpVariableSlot $name
            if ($slot.Store.ContainsKey($slot.Key)) {
                $value=$slot.Store[$slot.Key]
                if (Is-PhpRefCell $value) { return $value }
            } else { $value=$null }
            $cell=[pscustomobject]@{PhpType='refcell'; Value=(Copy-PhpValue $value)}
            $slot.Store[$slot.Key]=$cell
            return $cell
        }
        function Set-PhpVariableReference([string]$target, [string]$source) {
            $ref=Get-PhpVariableCell $source
            $slot=Get-PhpVariableSlot $target
            if ($slot.Store.ContainsKey($slot.Key)) {
                $oldRefSlotVal = $slot.Store[$slot.Key]
                if ($oldRefSlotVal -is [pscustomobject]) { Add-PhpGcPossibleRoot $oldRefSlotVal }
            }
            $slot.Store[$slot.Key]=$ref
        }
        function Resolve-PhpLValueSlot($node, [bool]$forWriteRef = $false) {
            if ($node.Kind -eq 'variable') {
                return (Get-PhpVariableSlot $node.Name)
            }
            if ($node.Kind -eq 'dynamic_variable') {
                $dvName = Resolve-PhpDynamicVariableName $node
                if ((Test-PhpRawNameEqual $dvName 'this')) {
                    Throw-PhpError 'Error' 'Cannot re-assign $this' 'ALL PHP: Cannot re-assign $this'
                }
                return (Get-PhpVariableSlot $dvName)
            }
            if ($node.Kind -eq 'index') {
                if (Test-PhpIsTemporaryWriteChain $node) {
                    Throw-PhpError 'Error' 'Cannot use temporary expression in write context'
                }
                if ($node.Base.Kind -eq 'variable' -and $node.Base.Name -ceq 'GLOBALS') {
                    if ($null -eq $node.Key) { throw 'ALL PHP: Cannot append to $GLOBALS' }
                    $gKey = Get-PhpHostText (To-PhpBytes (Invoke-PhpExpr $node.Key))
                    return [pscustomobject]@{ Store=$state.Globals; Key=$gKey }
                }
                $array = $null
                if ($node.Base.Kind -in @('variable','dynamic_variable')) {
                    $baseName=if ($node.Base.Kind -eq 'variable') {
                        $node.Base.Name
                    } else { Resolve-PhpDynamicVariableName $node.Base }
                    $baseValue=$null
                    # Writing through an undefined variable creates it; PHP does not warn here.
                    $state.QuietDepth++
                    try { $baseValue=Get-PhpVariableValue $baseName }
                    catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        if ($_.Exception.Message -notlike 'ALL PHP: Undefined variable*') { throw }
                    }
                    finally { $state.QuietDepth-- }
                    if ($null -eq $baseValue) {
                        $newArr = New-PhpArray
                        $varSlot = Get-PhpVariableSlot $baseName
                        if ($varSlot.Store.ContainsKey($varSlot.Key) -and (Is-PhpRefCell $varSlot.Store[$varSlot.Key])) {
                            $varSlot.Store[$varSlot.Key].Value = $newArr
                        } else {
                            $varSlot.Store[$varSlot.Key] = $newArr
                        }
                        $array = $newArr
                    } elseif ($baseValue -is [bool] -and -not $baseValue -and ($isCli -or $PhpDiagnostics)) {
                        Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated'
                        $newArr = New-PhpArray
                        $varSlot = Get-PhpVariableSlot $baseName
                        if ($varSlot.Store.ContainsKey($varSlot.Key) -and (Is-PhpRefCell $varSlot.Store[$varSlot.Key])) {
                            $varSlot.Store[$varSlot.Key].Value = $newArr
                        } else {
                            $varSlot.Store[$varSlot.Key] = $newArr
                        }
                        $array = $newArr
                    } else {
                        $array = $baseValue
                    }
                } elseif ($node.Base.Kind -in @('index','property','static_property')) {
                    $baseSlot = Resolve-PhpLValueSlot $node.Base
                    if (Is-PhpRefCell $baseSlot) {
                        if ($null -eq $baseSlot.Value) { $baseSlot.Value = New-PhpArray }
                        elseif ($baseSlot.Value -is [bool] -and -not $baseSlot.Value -and ($isCli -or $PhpDiagnostics)) {
                            Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated'
                            $baseSlot.Value = New-PhpArray
                        }
                        $array = $baseSlot.Value
                    } else {
                    $bPresent = if ($baseSlot.Store -is [System.Collections.Specialized.OrderedDictionary]) { $baseSlot.Store.Contains($baseSlot.Key) } else { $baseSlot.Store.ContainsKey($baseSlot.Key) }
                    if (-not $bPresent) {
                        $newArr = New-PhpArray
                        $baseSlot.Store[$baseSlot.Key] = $newArr
                        if ($baseSlot.PSObject.Properties['ReferenceArray']) { Add-PhpTraversalEntry $baseSlot.ReferenceArray $baseSlot.Key }
                        $array = $newArr
                    } else {
                        $bCur = $baseSlot.Store[$baseSlot.Key]
                        if (Is-PhpRefCell $bCur) {
                            if ($null -eq $bCur.Value) { $bCur.Value = New-PhpArray }
                            elseif ($bCur.Value -is [bool] -and -not $bCur.Value -and ($isCli -or $PhpDiagnostics)) {
                                Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated'
                                $bCur.Value = New-PhpArray
                            }
                            $array = $bCur.Value
                        } elseif ($null -eq $bCur) {
                            $newArr = New-PhpArray
                            $baseSlot.Store[$baseSlot.Key] = $newArr
                            $array = $newArr
                        } elseif ($bCur -is [bool] -and -not $bCur -and ($isCli -or $PhpDiagnostics)) {
                            Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated'
                            $newArr = New-PhpArray
                            $baseSlot.Store[$baseSlot.Key] = $newArr
                            $array = $newArr
                        } else {
                            $array = $bCur
                        }
                    }
                    }
                } else {
                    $array=Invoke-PhpExpr $node.Base
                }
                if (Is-PhpStringValue $array) {
                    if ($null -eq $node.Key) {
                        Throw-PhpError 'Error' '[] operator not supported for strings'
                    }
                    [void](ConvertTo-PhpStringOffset (Invoke-PhpExpr $node.Key))
                    Throw-PhpError 'Error' 'Cannot create references to/from string offsets'
                }
                $lvalContainerType = 'array'
                if (Test-PhpSxeObject $array) {
                    return [pscustomobject]@{ Store=$null; Key=''; IsOverloadedRefTarget=$true }
                }
                if ((Is-PhpObject $array) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $array.Class 'ArrayAccess')) {
                    if ($array.Class -ieq 'WeakMap' -and $null -eq $node.Key) {
                        Throw-PhpError 'Error' 'Cannot append to WeakMap'
                    }
                    $isArrayObjRef = (Test-PhpInstanceOf $array.Class 'ArrayObject')
                    $ogMethod = Find-OptionalPhpMethod $array.Class 'offsetGet'
                    if ($isArrayObjRef -and $null -ne $node.Key -and ($null -eq $ogMethod -or $ogMethod.Owner -ieq 'ArrayObject')) {
                        $lvalContainerType = Format-PhpClassDisplayName $array.Class
                        $array = $array.ArrayData
                    } else {
                    if ($null -eq $node.Key -and $isArrayObjRef) {
                        Write-PhpDiagnostic 8 ('Indirect modification of overloaded element of ' + (Format-PhpClassDisplayName $array.Class) + ' has no effect')
                        if ($null -eq $ogMethod -or $ogMethod.Owner -ieq 'ArrayObject') {
                            return [pscustomobject]@{ Store=@{ v = $null }; Key='v'; IsArrayAccessObj=$true; ArrayAccessClass=$array.Class }
                        }
                        if ($ogMethod.Params.Count -gt 0 -and -not $ogMethod.Params[0].Variadic -and $null -eq $ogMethod.Params[0].Default) {
                            Throw-PhpError 'ArgumentCountError' ((Format-PhpClassDisplayName $ogMethod.Owner) + '::' + $ogMethod.Name + '(): Argument #1 ($' + $ogMethod.Params[0].Name + ') not passed')
                        }
                        $aaVal = Invoke-PhpMethod $array 'offsetGet' @()
                        return [pscustomobject]@{ Store=@{ v = (Copy-PhpValue $aaVal) }; Key='v'; IsArrayAccessObj=$true; ArrayAccessClass=$array.Class }
                    }
                    $aaKey = if ($null -eq $node.Key) { $null } else { Invoke-PhpExpr $node.Key }
                    if ($null -ne $ogMethod -and $ogMethod.PSObject.Properties['ReturnByRef'] -and [bool]$ogMethod.ReturnByRef) {
                        if ($array.Class -ieq 'WeakMap') {
                            $prevAutoViv = ($state.ContainsKey('WeakMapAutoVivify') -and [bool]$state['WeakMapAutoVivify'])
                            $state['WeakMapAutoVivify'] = $true
                            try {
                                $aaCell = Invoke-PhpCallable $ogMethod @($aaKey) $array $ogMethod.Owner $null $true
                            } finally {
                                $state['WeakMapAutoVivify'] = $prevAutoViv
                            }
                            $aaCell | Add-Member -NotePropertyName IsWeakMapRef -NotePropertyValue $true -Force
                            $matchedWe = $null
                            $rawKeyObj = if (Is-PhpRefCell $aaKey) { $aaKey.Value } else { $aaKey }
                            foreach ($we in $array.WeakEntries) {
                                if ([object]::ReferenceEquals($we.KeyObj, $rawKeyObj)) { $matchedWe = $we; break }
                            }
                            return [pscustomobject]@{ Store=$null; Key=''; IsArrayAccessObj=$false; ArrayAccessClass=$array.Class; WeakEntry=$matchedWe }
                        }
                        $aaCell = Invoke-PhpCallable $ogMethod @($aaKey) $array $ogMethod.Owner $null $true
                        return [pscustomobject]@{ Store=@{ v = $aaCell }; Key='v'; IsArrayAccessObj=$true; ArrayAccessClass=$array.Class }
                    }
                    $aaVal = Invoke-PhpMethod $array 'offsetGet' @($aaKey)
                    if (-not (Is-PhpObject $aaVal)) {
                        Write-PhpDiagnostic 8 ('Indirect modification of overloaded element of ' + (Format-PhpClassDisplayName $array.Class) + ' has no effect')
                    }
                    return [pscustomobject]@{ Store=@{ v = (Copy-PhpValue $aaVal) }; Key='v'; IsArrayAccessObj=$true; ArrayAccessClass=$array.Class }
                    }
                }
                if (Is-PhpObject $array) {
                    Throw-PhpError 'Error' ('Cannot use object of type ' + (Format-PhpClassDisplayName $array.Class) + ' as array') 'ALL PHP: Reference index requires array'
                }
                if (-not (Is-PhpArray $array)) {
                    if ($isCli -or $PhpDiagnostics) { Throw-PhpError 'Error' 'Cannot use a scalar value as an array' 'ALL PHP: Reference index requires array' }
                    throw 'ALL PHP: Reference index requires array'
                }
                Separate-PhpReferenceBacking $array
                if ($null -eq $node.Key) {
                    $key=Allocate-PhpAppendKey $array
                } else {
                    $key=To-PhpKey (Invoke-PhpExpr $node.Key) $false $lvalContainerType
                    if ($key.IsInteger) {
                        $numeric=[long]$key.IntegerValue
                        Update-PhpNextIndex $array $numeric
                    }
                }
                return [pscustomobject]@{ Store=$array.Items; Key=$key; ReferenceArray=$array }
            }
            if ($node.Kind -eq 'property') {
                if ($node.NullSafe) { throw 'ALL PHP: Nullsafe property is not a reference target' }
                if (Test-PhpIsTemporaryWriteChain $node) {
                    Throw-PhpError 'Error' 'Cannot use temporary expression in write context'
                }
                $object = Resolve-PhpPropertyWriteBase $node.Base $true
                $propName = Resolve-PhpMemberNodeName $node
                if (-not (Is-PhpObject $object)) {
                    if ($isCli -or $PhpDiagnostics) {
                        if (Test-PhpIsStringOffsetBaseNode $node.Base) {
                            Throw-PhpError 'Error' 'Cannot use string offset as an object'
                        }
                        if ($null -ne $object -and $object -is [pscustomobject] -and $object.PSObject.Properties['PhpType'] -and $object.PhpType -in @('closure','first_class_callable')) {
                            Throw-PhpError 'Error' ('Cannot create dynamic property Closure::$' + $propName) 'ALL PHP: Cannot create dynamic property on Closure'
                        }
                        $nonObjType = if ($object -is [bool]) { if ($object) { 'true' } else { 'false' } } else { Get-PhpBuiltinTypeName $object }
                        Throw-PhpError 'Error' ('Attempt to modify property "' + $propName + '" on ' + $nonObjType) 'ALL PHP: Reference property requires object'
                    }
                    throw 'ALL PHP: Reference property requires object'
                }
                if ($object.PSObject.Properties['EnumCase']) {
                    Throw-PhpError 'Error' ('Cannot indirectly modify readonly property ' + (Format-PhpClassDisplayName $object.Class) + '::$' + $propName) 'ALL PHP: Enum case properties cannot be referenced'
                }
                $declared = $null
                if ($object.Class -ne 'stdClass') {
                    $declared=Find-PhpPropertyForScope $object.Class $propName $false
                }
                if ($null -eq $declared -and (Test-PhpSxeObject $object)) {
                    if ($forWriteRef) {
                        return [pscustomobject]@{ Store=$null; Key=''; IsOverloadedRefTarget=$true }
                    }
                    $sxP = Get-PhpSxeState $object
                    $subNode = if ($null -ne $sxP) { $sxP.GetPropertyForWrite($propName) } else { $null }
                    return [pscustomobject]@{ Store=@{ v = (New-PhpSxeObject $subNode ([string]$object.Class)) }; Key='v' }
                }
                $hasGetHook = ($null -ne $declared -and $declared.PSObject.Properties['GetHook'] -and
                    $null -ne $declared.GetHook -and -not (Test-PhpPropertyHookActive $object $propName))
                $hasSetHook = ($null -ne $declared -and $declared.PSObject.Properties['SetHook'] -and
                    $null -ne $declared.SetHook -and -not (Test-PhpPropertyHookActive $object $propName))
                if ($hasGetHook -or $hasSetHook) {
                    Assert-PhpVisibility $declared.Visibility $declared.Owner 'property' $propName ([string]$object.Class)
                    if ($forWriteRef) {
                        if ($hasGetHook -and $declared.GetHook.PSObject.Properties['ReturnByRef'] -and [bool]$declared.GetHook.ReturnByRef) {
                            [void](Invoke-PhpPropertyHook $object $declared 'get' $null $true)
                        }
                        return [pscustomobject]@{ Store=$null; Key=''; IsOverloadedRefTarget=$true }
                    }
                    if ($hasGetHook -and $declared.GetHook.PSObject.Properties['ReturnByRef'] -and [bool]$declared.GetHook.ReturnByRef) {
                        return (Invoke-PhpPropertyHook $object $declared 'get' $null $true)
                    }
                    Throw-PhpError 'Error' ('Indirect modification of ' + (Format-PhpClassDisplayName $declared.Owner) + '::$' + $propName + ' is not allowed')
                }
                $wasAlreadyInitProxy = ($object.PSObject.Properties['LazyState'] -and $null -ne $object.LazyState -and $object.LazyState.Mode -ceq 'proxy' -and [bool]$object.LazyState.Initialized)
                $storageObj = Ensure-PhpPropertyTargetReady $object $declared $propName 'ref'
                if ($null -eq $declared -and $storageObj.Class -ne 'stdClass' -and -not (Test-PhpNameEqual $storageObj.Class $object.Class)) {
                    $declared = Find-PhpPropertyForScope $storageObj.Class $propName $false
                }
                $storageInfo = Get-PhpObjectPropertyStorage $storageObj $declared $propName
                $present=if ($storageInfo.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                    $storageInfo.Store.Contains($storageInfo.Key)
                } else { $storageInfo.Store.ContainsKey($storageInfo.Key) }
                $magicGetGuard = $null
                $treatInaccessibleAsOverload = $false
                if ($null -ne $declared) {
                    $mGetInacc = Find-OptionalPhpMethod $object.Class '__get'
                    if ($null -ne $mGetInacc) {
                        try {
                            Assert-PhpVisibility $declared.Visibility $declared.Owner 'property' $propName ([string]$object.Class)
                        } catch {
                            if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                            if ($_.Exception.Message -notlike 'ALL PHP: Cannot access*') { throw }
                            $magicGetGuard = Enter-PhpMagicGuard '__get' $object $propName
                            if ($null -eq $magicGetGuard) { throw }
                            Remove-PhpCaughtThrown $_
                            $treatInaccessibleAsOverload = $true
                        }
                    } else {
                        Assert-PhpVisibility $declared.Visibility $declared.Owner 'property' $propName ([string]$object.Class)
                    }
                    if (-not $treatInaccessibleAsOverload) {
                        if ([bool]$declared.Readonly) {
                            if ($present -and -not (Test-PhpTypedCellUninitialized $storageInfo.Store[$storageInfo.Key] $storageInfo.Store $storageInfo.Key)) {
                                $curRoVal = $storageInfo.Store[$storageInfo.Key]
                                if (Is-PhpRefCell $curRoVal) { $curRoVal = $curRoVal.Value }
                                if (-not $forWriteRef -and (Test-PhpBcMathNumber $object)) {
                                    return [pscustomobject]@{ Store=@{ v = $curRoVal }; Key='v' }
                                }
                                if (Is-PhpObject $curRoVal -and $state.ContainsKey('InNestedDimRef') -and [bool]$state['InNestedDimRef']) {
                                    return [pscustomobject]@{ Store=@{ v = $curRoVal }; Key='v' }
                                }
                            }
                            Throw-PhpError 'Error' ('Cannot indirectly modify readonly property ' + (Format-PhpClassDisplayName $declared.Owner) + '::$' + $propName) "ALL PHP: Cannot indirectly modify readonly property '$propName'"
                        }
                        if (-not (Test-PhpSetVisibilityAllowed $declared)) {
                            if ($present -and -not (Test-PhpTypedCellUninitialized $storageInfo.Store[$storageInfo.Key] $storageInfo.Store $storageInfo.Key)) {
                                $curPropVal = $storageInfo.Store[$storageInfo.Key]
                                if (Is-PhpRefCell $curPropVal) { $curPropVal = $curPropVal.Value }
                                if (Is-PhpObject $curPropVal) {
                                    return [pscustomobject]@{ Store=@{ v = $curPropVal }; Key='v' }
                                }
                            }
                            Assert-PhpSetVisibility $declared 'indirect'
                        }
                        if (-not [string]::IsNullOrEmpty([string]$declared.TypeName)) {
                            $inNestedRef = ($state.ContainsKey('InNestedDimRef') -and [bool]$state['InNestedDimRef'])
                            $isPropInit = ($present -and -not (Test-PhpTypedCellUninitialized $storageInfo.Store[$storageInfo.Key] $storageInfo.Store $storageInfo.Key) -and -not ((Test-PhpIsUninitializedLazy $storageObj) -and $null -ne $storageObj.LazyState.LazyProps -and $storageObj.LazyState.LazyProps.Contains($storageInfo.Key)))
                            $unsetKeyRef = if ($declared.Visibility -eq 'private') { $declared.Owner + '::' + $propName } else { $propName }
                            $wasUnsetRef = ($storageObj.PSObject.Properties['UnsetProps'] -and $null -ne $storageObj.UnsetProps -and $storageObj.UnsetProps.Contains($unsetKeyRef))
                            $mGetTypedRef = Find-OptionalPhpMethod $object.Class '__get'
                            $useUnsetTypedMagicRef = (-not $forWriteRef -and -not $inNestedRef -and -not $isPropInit -and $wasUnsetRef -and $null -ne $mGetTypedRef)
                            if (-not $useUnsetTypedMagicRef) {
                                if (-not $forWriteRef -and -not $inNestedRef -and -not $isPropInit -and -not (Test-PhpParameterTypeAllowsNull ([string]$declared.TypeName))) {
                                    Throw-PhpError 'Error' ('Cannot access uninitialized non-nullable property ' + (Format-PhpClassDisplayName $declared.Owner) + '::$' + $propName + ' by reference')
                                }
                                return [pscustomobject]@{ Store=$storageInfo.Store; Key=$storageInfo.Key; TypedDecl=$declared; WasPresent=$isPropInit; TargetObj=$storageObj }
                            }
                        }
                    }
                } elseif ($storageObj.Class -ne 'stdClass') {
                    if ($state.Classes[$storageObj.Class].Readonly) {
                        Throw-PhpError 'Error' ('Cannot create dynamic property ' + (Format-PhpClassDisplayName $storageObj.Class) + '::$' + $propName) 'ALL PHP: Cannot create dynamic property on readonly class'
                    }
                    if ($state.Classes[$storageObj.Class].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Classes[$storageObj.Class].IsInternalPrelude -and $storageObj.Class -notin @('ArrayObject','__PHP_Incomplete_Class')) {
                        Throw-PhpError 'Error' ('Cannot create dynamic property ' + (Format-PhpClassDisplayName $storageObj.Class) + '::$' + $propName) 'ALL PHP: Cannot create dynamic property on internal class'
                    }
                    $staticShadowRef = Find-PhpPropertyForScope $storageObj.Class $propName $true
                    if ($null -ne $staticShadowRef) {
                        Assert-PhpVisibility $staticShadowRef.Visibility $staticShadowRef.Owner 'property' $propName
                        Write-PhpDiagnostic 8 ('Accessing static property ' + (Format-PhpClassDisplayName $storageObj.Class) + '::$' + $propName + ' as non static')
                    }
                }
                $mGetDef = Find-OptionalPhpMethod $object.Class '__get'
                if (-not $treatInaccessibleAsOverload) {
                    $magicGetGuard = if ((-not $present -or $useUnsetTypedMagicRef) -and $null -ne $mGetDef) { Enter-PhpMagicGuard '__get' $object $propName } else { $null }
                }
                if ($null -ne $magicGetGuard) {
                    try {
                        if ($mGetDef.PSObject.Properties['ReturnByRef'] -and [bool]$mGetDef.ReturnByRef) {
                            if ($forWriteRef) {
                                return [pscustomobject]@{ Store=$null; Key=''; IsOverloadedRefTarget=$true }
                            }
                            $gRefRes = Invoke-PhpCallable $mGetDef @((To-PhpBytes $propName)) $object $mGetDef.Owner $null $true
                            if ($null -ne $declared -and -not [string]::IsNullOrEmpty([string]$declared.TypeName)) {
                                $magicUnitRef = Get-PhpDefinitionUnit $mGetDef
                                $magicStrictRef = ($null -ne $magicUnitRef -and [bool]$magicUnitRef.StrictTypes)
                                $ugRefCtx = [pscustomobject]@{
                                    Role='unset_prop_get'
                                    Display=((Format-PhpClassDisplayName ([string]$declared.Owner)) + '::$' + $propName)
                                    GetterDisplay=((Format-PhpClassDisplayName ([string]$mGetDef.Owner)) + '::__get')
                                    Definition=$null; Policy=$null
                                }
                                if (Is-PhpRefCell $gRefRes) {
                                    $gConvRef = Convert-PhpTypedValue $gRefRes.Value ([string]$declared.TypeName) ('property ' + $propName) $magicStrictRef $ugRefCtx
                                    $gRefRes.Value = Copy-PhpValue $gConvRef
                                } else {
                                    $gRefRes = Convert-PhpTypedValue $gRefRes ([string]$declared.TypeName) ('property ' + $propName) $magicStrictRef $ugRefCtx
                                }
                            }
                            return $gRefRes
                        }
                        $gVal = Invoke-PhpMethod $object '__get' @($propName)
                        if ($null -ne $declared -and -not [string]::IsNullOrEmpty([string]$declared.TypeName)) {
                            $magicUnitRef2 = Get-PhpDefinitionUnit $mGetDef
                            $magicStrictRef2 = ($null -ne $magicUnitRef2 -and [bool]$magicUnitRef2.StrictTypes)
                            $ugRefCtx2 = [pscustomobject]@{
                                Role='unset_prop_get'
                                Display=((Format-PhpClassDisplayName ([string]$declared.Owner)) + '::$' + $propName)
                                GetterDisplay=((Format-PhpClassDisplayName ([string]$mGetDef.Owner)) + '::__get')
                                Definition=$null; Policy=$null
                            }
                            $gVal = Convert-PhpTypedValue $gVal ([string]$declared.TypeName) ('property ' + $propName) $magicStrictRef2 $ugRefCtx2
                        }
                    } finally {
                        Exit-PhpMagicGuard '__get' $magicGetGuard
                    }
                    if (-not (Is-PhpObject $gVal)) {
                        Write-PhpDiagnostic 8 ('Indirect modification of overloaded property ' + (Format-PhpClassDisplayName $storageObj.Class) + '::$' + $propName + ' has no effect')
                    }
                    return [pscustomobject]@{ Store=@{ v = (Copy-PhpValue $gVal) }; Key='v'; IsOverloadedRefTarget=$true }
                }
                if ($propName.Length -gt 0 -and $propName[0] -ceq [char]0) {
                    Throw-PhpError 'Error' 'Cannot access property starting with "\0"'
                }
                if (-not $present -and $null -ne $mGetDef -and -not $forWriteRef -and $null -eq $declared -and $wasAlreadyInitProxy -and -not [object]::ReferenceEquals($object, $storageObj)) {
                    if ($isCli -or $PhpDiagnostics) {
                        Write-PhpDiagnostic 2 ('Undefined property: ' + (Format-PhpClassDisplayName $storageObj.Class) + '::$' + $propName)
                    }
                    return [pscustomobject]@{ Store=@{ v = $null }; Key='v' }
                }
                if (-not $present -and $null -eq $declared -and $storageObj.Class -ne 'stdClass' -and $isCli -and -not (Test-PhpInstanceOf $storageObj.Class 'stdClass')) {
                    $allowsDynRef = $false
                    foreach ($chainCls in (Get-PhpClassChain $storageObj.Class)) {
                        if ($chainCls.PSObject.Properties['Attributes'] -and $null -ne $chainCls.Attributes) {
                            foreach ($ca in @($chainCls.Attributes)) {
                                if (Test-PhpNameEqual ([string]$ca.Name).TrimStart([char]92) 'AllowDynamicProperties') { $allowsDynRef = $true; break }
                            }
                        }
                        if ($allowsDynRef) { break }
                    }
                    if (-not $allowsDynRef) {
                        Write-PhpDiagnostic 8192 ('Creation of dynamic property ' + (Format-PhpClassDisplayName $storageObj.Class) + '::$' + $propName + ' is deprecated')
                        if ($null -ne $state.ErrorHandler -and -not (Test-PhpObjectHasExternalRoots $storageObj)) {
                            Throw-PhpError 'Error' ('Cannot create dynamic property ' + (Format-PhpClassDisplayName $storageObj.Class) + '::$' + $propName) 'ALL PHP: Cannot create dynamic property on released object'
                        }
                    }
                }
                return [pscustomobject]@{ Store=$storageInfo.Store; Key=$storageInfo.Key }
            }
            if ($node.Kind -eq 'static_property') {
                $klass=Resolve-PhpClassNode $node.Base
                $sPropName = Resolve-PhpMemberNodeName $node
                $prop=Find-PhpProperty $klass $sPropName $true
                if ($null -eq $prop) {
                    Throw-PhpError 'Error' ('Access to undeclared static property ' + (Format-PhpClassDisplayName $klass) + '::$' + $sPropName) 'ALL PHP: Undefined static property reference'
                }
                Ensure-PhpClassStaticsInitialized ([string]$prop.Owner)
                Assert-PhpVisibility $prop.Visibility $prop.Owner 'property' $sPropName $klass $true
                $sStore = $state.Classes[$prop.Owner].StaticValues
                $sWasPresent = ($sStore.ContainsKey($sPropName) -and -not (Test-PhpTypedCellUninitialized $sStore[$sPropName] $sStore $sPropName))
                if (-not (Test-PhpSetVisibilityAllowed $prop)) {
                    if ($sWasPresent) {
                        $curSVal = $sStore[$sPropName]
                        if (Is-PhpRefCell $curSVal) { $curSVal = $curSVal.Value }
                        if (Is-PhpObject $curSVal) {
                            return [pscustomobject]@{ Store=@{ v = $curSVal }; Key='v' }
                        }
                    }
                    Assert-PhpSetVisibility $prop 'indirect'
                }
                if (-not [string]::IsNullOrEmpty([string]$prop.TypeName)) {
                    return [pscustomobject]@{ Store=$sStore; Key=$sPropName; TypedDecl=$prop; WasPresent=$sWasPresent }
                }
                return [pscustomobject]@{
                    Store=$sStore; Key=$sPropName
                }
            }
            throw 'ALL PHP: Reference requires a writable expression'
        }
        function Get-PhpLValueCell($node) {
            $slot=Resolve-PhpLValueSlot $node
            if (Is-PhpRefCell $slot) { return $slot }
            if ($slot.PSObject.Properties['WeakEntry'] -and $null -ne $slot.WeakEntry) {
                $slot.WeakEntry.ValueCell | Add-Member -NotePropertyName IsWeakMapRef -NotePropertyValue $true -Force
                return $slot.WeakEntry.ValueCell
            }
            $present=if ($slot.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                $slot.Store.Contains($slot.Key)
            } else { $slot.Store.ContainsKey($slot.Key) }
            $previous=$null
            if ($present) {
                $previous=$slot.Store[$slot.Key]
                if (Is-PhpRefCell $previous) { return $previous }
            }
            $cell=[pscustomobject]@{
                PhpType='refcell'; Value=(Copy-PhpValue $previous)
            }
            if ($slot.PSObject.Properties['TypedDecl'] -and $null -ne $slot.TypedDecl) {
                $tList = [System.Collections.Generic.List[object]]::new()
                [void]$tList.Add([pscustomobject]@{
                    Store = $slot.Store; Key = [string]$slot.Key
                    Declared = $slot.TypedDecl; Initialized = [bool]$slot.WasPresent
                })
                $cell | Add-Member -NotePropertyName TypedTargets -NotePropertyValue $tList -Force
                if ($slot.PSObject.Properties['TargetObj'] -and $null -ne $slot.TargetObj -and $slot.TargetObj.PSObject.Properties['UnsetProps'] -and $null -ne $slot.TargetObj.UnsetProps) {
                    $utk = if ($slot.TypedDecl.Visibility -eq 'private') { $slot.TypedDecl.Owner + '::' + $slot.TypedDecl.Name } else { [string]$slot.TypedDecl.Name }
                    [void]$slot.TargetObj.UnsetProps.Remove($utk)
                }
            }
            $slot.Store[$slot.Key]=$cell
            if($slot.PSObject.Properties['ReferenceArray']){$slot.ReferenceArray.ReferenceCellsKnownAbsent=$false;Add-PhpTraversalEntry $slot.ReferenceArray $slot.Key;Register-PhpTrackedArray $slot.ReferenceArray}
            return $cell
        }
        function Set-PhpReferenceTarget($target, $cell) {
            $referenceTargetRoot=$state.ReferenceTemporaryRoots.Count
            [void]$state.ReferenceTemporaryRoots.Add($cell)
            try {
            if (-not (Is-PhpRefCell $cell)) { throw 'ALL PHP: Internal reference cell missing' }
            $isPendingNonRef = ($cell.PSObject.Properties['PendingNonRefNotice'] -and -not [string]::IsNullOrEmpty([string]$cell.PendingNonRefNotice))
            if ($isPendingNonRef -and $null -ne $target -and $target.PSObject.Properties['Kind'] -and $target.Kind -ceq 'variable') {
                $nvSlot = Get-PhpVariableSlot ([string]$target.Name)
                if ($nvSlot.Store.ContainsKey($nvSlot.Key) -and (Is-PhpRefCell $nvSlot.Store[$nvSlot.Key])) {
                    Set-PhpRefCellValue $nvSlot.Store[$nvSlot.Key] $cell.Value ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) 'property_ref'
                    return $nvSlot.Store[$nvSlot.Key].Value
                }
                $nvCopy = Copy-PhpValue $cell.Value
                $nvSlot.Store[$nvSlot.Key] = $nvCopy
                return $nvCopy
            }
            if (-not $isPendingNonRef -and $null -ne $target -and $target.PSObject.Properties['Kind'] -and $target.Kind -ceq 'variable' -and $state.CallDepth -gt 0 -and $state.StaticBindings.Contains([string]$target.Name)) {
                [void]$state.StaticBindings.Remove([string]$target.Name)
                [void]$state.Vars.Remove([string]$target.Name)
            }
            $slot=Resolve-PhpLValueSlot $target $true
            if ((Is-PhpRefCell $slot) -or ($slot.PSObject.Properties['IsOverloadedRefTarget'] -and [bool]$slot.IsOverloadedRefTarget)) {
                Throw-PhpError 'Error' 'Cannot assign by reference to overloaded object' 'ALL PHP: Cannot assign by reference to overloaded object'
            }
            if ($slot.PSObject.Properties['IsArrayAccessObj'] -and [bool]$slot.IsArrayAccessObj) {
                Throw-PhpError 'Error' 'Cannot assign by reference to an array dimension of an object' 'ALL PHP: Cannot assign by reference to an array dimension of an object'
            }
            if ($slot.PSObject.Properties['TypedDecl'] -and $null -ne $slot.TypedDecl) {
                $strictMode = ([bool](Get-PhpDirectCallPolicy).ArgumentStrict)
                $liveExistingTargets = [System.Collections.Generic.List[object]]::new()
                $alreadyInCell = $false
                if ($cell.PSObject.Properties['TypedTargets'] -and $null -ne $cell.TypedTargets -and $cell.TypedTargets.Count -gt 0) {
                    for ($eti = $cell.TypedTargets.Count - 1; $eti -ge 0; $eti--) {
                        $ett = $cell.TypedTargets[$eti]
                        $eBound = if ($ett.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                            $ett.Store.Contains($ett.Key) -and [object]::ReferenceEquals($ett.Store[$ett.Key], $cell)
                        } else {
                            $ett.Store.ContainsKey($ett.Key) -and [object]::ReferenceEquals($ett.Store[$ett.Key], $cell)
                        }
                        if (-not $eBound) {
                            $cell.TypedTargets.RemoveAt($eti)
                        } else {
                            if ([object]::ReferenceEquals($ett.Store, $slot.Store) -and $ett.Key -ceq [string]$slot.Key) {
                                $alreadyInCell = $true
                            }
                        }
                    }
                    foreach ($ett in $cell.TypedTargets) { [void]$liveExistingTargets.Add($ett) }
                }
                if ($liveExistingTargets.Count -gt 0 -and -not $alreadyInCell) {
                    if (-not (Test-PhpTypeSpecMatchesDirect $cell.Value ([string]$slot.TypedDecl.TypeName))) {
                        [void](Convert-PhpTypedValue $cell.Value ([string]$slot.TypedDecl.TypeName) ('property ' + $slot.TypedDecl.Name) $strictMode (New-PhpPropertyTypedContext $slot.TypedDecl))
                        $firstExisting = $liveExistingTargets[0]
                        $curRefActualType = Get-PhpBuiltinTypeName $cell.Value
                        $heldDisp = (Format-PhpClassDisplayName ([string]$firstExisting.Declared.Owner)) + '::$' + [string]$firstExisting.Declared.Name + ' of type ' + (Get-PhpDeclaredTypeDisplay ([string]$firstExisting.Declared.TypeName))
                        $newDisp = (Format-PhpClassDisplayName ([string]$slot.TypedDecl.Owner)) + '::$' + [string]$slot.TypedDecl.Name + ' of type ' + (Get-PhpDeclaredTypeDisplay ([string]$slot.TypedDecl.TypeName))
                        Throw-PhpError 'TypeError' ('Reference with value of type ' + $curRefActualType + ' held by property ' + $heldDisp + ' is not compatible with property ' + $newDisp)
                    }
                } else {
                    $coerced = Convert-PhpTypedValue $cell.Value ([string]$slot.TypedDecl.TypeName) ('property ' + $slot.TypedDecl.Name) $strictMode (New-PhpPropertyTypedContext $slot.TypedDecl)
                    Set-PhpRefCellValue $cell $coerced $strictMode
                }
                if (-not $cell.PSObject.Properties['TypedTargets'] -or $null -eq $cell.TypedTargets) {
                    $cell | Add-Member -NotePropertyName TypedTargets -NotePropertyValue ([System.Collections.Generic.List[object]]::new()) -Force
                }
                if (-not $alreadyInCell) {
                    [void]$cell.TypedTargets.Add([pscustomobject]@{
                        Store = $slot.Store; Key = [string]$slot.Key
                        Declared = $slot.TypedDecl; Initialized = $true
                    })
                }
                if ($slot.PSObject.Properties['TargetObj'] -and $null -ne $slot.TargetObj -and $slot.TargetObj.PSObject.Properties['UnsetProps'] -and $null -ne $slot.TargetObj.UnsetProps) {
                    $utk = if ($slot.TypedDecl.Visibility -eq 'private') { $slot.TypedDecl.Owner + '::' + $slot.TypedDecl.Name } else { [string]$slot.TypedDecl.Name }
                    [void]$slot.TargetObj.UnsetProps.Remove($utk)
                }
            }
            if ($slot.PSObject.Properties['WeakEntry'] -and $null -ne $slot.WeakEntry) {
                $cell | Add-Member -NotePropertyName IsWeakMapRef -NotePropertyValue $true -Force
                $oldWeVal = $slot.WeakEntry.ValueCell.Value
                $slot.WeakEntry.ValueCell = $cell
                if ($null -ne $oldWeVal -and $oldWeVal -is [pscustomobject] -and $state.TrackedObjects.Count -gt 0) {
                    [void](Reclaim-PhpUnreachableObjects $cell $null $false $true)
                }
                return
            }
            $oldSlotValForGc = if ($slot.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                if ($slot.Store.Contains($slot.Key)) { $slot.Store[$slot.Key] } else { $null }
            } else {
                if ($slot.Store.ContainsKey($slot.Key)) { $slot.Store[$slot.Key] } else { $null }
            }
            if ($oldSlotValForGc -is [pscustomobject]) { Add-PhpGcPossibleRoot $oldSlotValForGc }
            $slot.Store[$slot.Key]=$cell
            if($slot.PSObject.Properties['ReferenceArray']){$slot.ReferenceArray.ReferenceCellsKnownAbsent=$false;Add-PhpTraversalEntry $slot.ReferenceArray $slot.Key;Register-PhpTrackedArray $slot.ReferenceArray}
            if ($null -ne $oldSlotValForGc -and -not [object]::ReferenceEquals($oldSlotValForGc, $cell)) {
                Try-PhpDestructUnsetValue $oldSlotValForGc
                if ($oldSlotValForGc -is [pscustomobject] -and $state.TrackedObjects.Count -gt 0) {
                    [void](Reclaim-PhpUnreachableObjects $cell $null $false $true)
                }
            }
            $slotHasCur = if ($slot.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                $slot.Store.Contains($slot.Key)
            } else {
                $slot.Store.ContainsKey($slot.Key)
            }
            if ($slotHasCur) {
                $curSlotVal = $slot.Store[$slot.Key]
                if (Is-PhpRefCell $curSlotVal) { return $curSlotVal.Value }
                return $curSlotVal
            }
            return $cell.Value
            } finally {
                Remove-PhpReferenceTemporaryRoots $referenceTargetRoot
            }
        }
        function Expand-PhpSpreadValue($spreadVal, [string]$context = 'argument') {
            if (Is-PhpRefCell $spreadVal) { $spreadVal = $spreadVal.Value }
            $items = [System.Collections.Generic.List[object]]::new()
            if (Is-PhpArray $spreadVal) {
                foreach ($k in $spreadVal.Items.Keys) {
                    $rawItem = $spreadVal.Items[$k]
                    $rawRefCell = if (Is-PhpRefCell $rawItem) { $rawItem } else { $null }
                    $val = if ($null -ne $rawRefCell) { $rawRefCell.Value } else { $rawItem }
                    $keyName = if ($k.IsInteger) { $null } else { Get-PhpHostText $k.BytesValue }
                    [void]$items.Add([pscustomobject]@{
                        IsInteger=[bool]$k.IsInteger; Key=$keyName; RawKey=$k; StringKeyBytes=$null
                        Value=$val; RawRefCell=$rawRefCell
                    })
                }
                return ,($items.ToArray())
            }
            if ((Is-PhpObject $spreadVal) -and $spreadVal.Class -ceq 'LimitIterator' -and
                $spreadVal.PSObject.Properties['InnerIterator'] -and $null -ne $spreadVal.InnerIterator -and
                (Is-PhpObject $spreadVal.InnerIterator) -and $spreadVal.InnerIterator.Class -ceq 'InfiniteIterator' -and
                $spreadVal.InnerIterator.PSObject.Properties['InnerIterator'] -and $null -ne $spreadVal.InnerIterator.InnerIterator -and
                (Is-PhpObject $spreadVal.InnerIterator.InnerIterator) -and $spreadVal.InnerIterator.InnerIterator.Class -ceq 'ArrayIterator' -and
                $spreadVal.InnerIterator.InnerIterator.PSObject.Properties['ArrayData'] -and (Is-PhpArray $spreadVal.InnerIterator.InnerIterator.ArrayData) -and
                (($spreadVal.PSObject.Properties['PrivateProps'] -and $spreadVal.PrivateProps.ContainsKey('LimitIterator::limit') -and $spreadVal.PrivateProps.ContainsKey('LimitIterator::offset')) -or
                 ($spreadVal.PSObject.Properties['Props'] -and $spreadVal.Props.ContainsKey('limit') -and $spreadVal.Props.ContainsKey('offset')))) {
                $usePrivLim = ($spreadVal.PSObject.Properties['PrivateProps'] -and $spreadVal.PrivateProps.ContainsKey('LimitIterator::limit') -and $spreadVal.PrivateProps.ContainsKey('LimitIterator::offset'))
                $limVal = if ($usePrivLim) { [long]$spreadVal.PrivateProps['LimitIterator::limit'] } else { [long]$spreadVal.Props['limit'] }
                $offVal = if ($usePrivLim) { [long]$spreadVal.PrivateProps['LimitIterator::offset'] } else { [long]$spreadVal.Props['offset'] }
                $arrData = $spreadVal.InnerIterator.InnerIterator.ArrayData
                if ($limVal -ge 0 -and $offVal -ge 0 -and $arrData.Items.Count -gt 0) {
                    $srcKeys = @($arrData.Items.Keys)
                    $srcCount = $srcKeys.Count
                    $srcVals = [object[]]::new($srcCount)
                    $srcKeyNames = [object[]]::new($srcCount)
                    for ($si = 0; $si -lt $srcCount; $si++) {
                        $sk = $srcKeys[$si]
                        $rv = $arrData.Items[$sk]
                        $srcVals[$si] = if (Is-PhpRefCell $rv) { $rv.Value } else { $rv }
                        $srcKeyNames[$si] = if ($sk.IsInteger) { $null } else { Get-PhpHostText $sk.BytesValue }
                    }
                    for ($j = 0; $j -lt $limVal; $j++) {
                        $srcIdx = [int](($offVal + $j) % $srcCount)
                        $sk = $srcKeys[$srcIdx]
                        [void]$items.Add([pscustomobject]@{
                            IsInteger=[bool]$sk.IsInteger; Key=$srcKeyNames[$srcIdx]; RawKey=$sk; StringKeyBytes=$null
                            Value=$srcVals[$srcIdx]; RawRefCell=$null
                        })
                    }
                    if ($usePrivLim) {
                        $spreadVal.PrivateProps['LimitIterator::position'] = [long]($offVal + $limVal)
                    } else {
                        $spreadVal.Props['position'] = [long]($offVal + $limVal)
                    }
                    return ,($items.ToArray())
                }
            }
            if (Is-PhpObject $spreadVal) {
                Ensure-PhpPrelude
                $iterObj = Resolve-PhpAggregateIterator $spreadVal
                if ($iterObj.Class -ieq 'Generator') {
                    $gs = $iterObj.GeneratorState
                    if ([bool]$gs.Running) { Throw-PhpError 'Error' 'Cannot resume an already running generator' }
                    if ([bool]$gs.Finished) { Throw-PhpError 'Exception' 'Cannot traverse an already closed generator' }
                    if ([bool]$gs.Started -and ([bool]$gs.HasAdvanced -or $gs.TargetStep -gt 0)) {
                        Throw-PhpError 'Exception' 'Cannot rewind a generator that was already run'
                    }
                    $spRoot = $state.ReferenceTemporaryRoots.Count
                    [void]$state.ReferenceTemporaryRoots.Add($spreadVal)
                    [void]$state.ReferenceTemporaryRoots.Add($iterObj)
                    $spRootCleared = $false
                    try {
                        Invoke-PhpGeneratorAction $iterObj 'prime'
                        while ($true) {
                            $eff = Get-PhpGeneratorEffectiveState $iterObj
                            if (-not $eff.Valid) { break }
                            $rawRefCell = if ($null -ne $eff.RefCell -and (Is-PhpRefCell $eff.RefCell)) { $eff.RefCell } else { $null }
                            $val = if ($null -ne $rawRefCell) { $rawRefCell.Value } else { $eff.Value }
                            $curKey = $eff.Key
                            if ($curKey -is [long] -or $curKey -is [int]) {
                                [void]$items.Add([pscustomobject]@{
                                    IsInteger=$true; Key=$null; RawKey=$null; StringKeyBytes=$null
                                    Value=$val; RawRefCell=$rawRefCell
                                })
                            } elseif (Is-PhpStringValue $curKey) {
                                $kb = To-PhpBytes $curKey
                                $parsedIterKey = To-PhpKey $kb
                                if ($parsedIterKey.IsInteger) {
                                    [void]$items.Add([pscustomobject]@{
                                        IsInteger=$true; Key=$null; RawKey=$null; StringKeyBytes=$null
                                        Value=$val; RawRefCell=$rawRefCell
                                    })
                                } else {
                                    [void]$items.Add([pscustomobject]@{
                                        IsInteger=$false; Key=(Get-PhpHostText $kb); RawKey=$null; StringKeyBytes=$kb
                                        Value=$val; RawRefCell=$rawRefCell
                                    })
                                }
                            } else {
                                $keyErr = if ($context -ceq 'argument') { 'Keys must be of type int|string during argument unpacking' } else { 'Keys must be of type int|string during array unpacking' }
                                Throw-PhpError 'Error' $keyErr
                            }
                            if (-not [bool]$gs.Finished) {
                                Invoke-PhpGeneratorAction $iterObj 'next'
                            } else { break }
                        }
                    } catch {
                        if (-not $spRootCleared) {
                            Remove-PhpReferenceTemporaryRoots $spRoot
                            $spRootCleared = $true
                        }
                        if (-not ($isCli -and (Test-PhpCliExit $_)) -and -not (Test-PhpGeneratorYield $_) -and -not (Test-PhpGeneratorYieldFrom $_) -and
                            $state.TrackedObjects.Count -gt 0 -and [bool]$state['HasDestructibleTracked'] -and -not [bool]$state.DestructorsRan) {
                            $origSpEx = Get-PhpThrown $_
                            if ($null -ne $origSpEx) {
                                try {
                                    Reclaim-PhpUnreachableObjects $null $null $false $false
                                } catch {
                                    $dtorSpEx = Get-PhpThrown $_
                                    if ($null -ne $dtorSpEx) { Link-PhpExceptionPrevious $dtorSpEx $origSpEx }
                                    throw
                                }
                            }
                        }
                        throw
                    } finally {
                        if (-not $spRootCleared) {
                            Remove-PhpReferenceTemporaryRoots $spRoot
                            $spRootCleared = $true
                        }
                    }
                    return ,($items.ToArray())
                }
                if ($state.PreludeLoaded -and (Test-PhpInstanceOf $iterObj.Class 'Iterator')) {
                    [void](Invoke-PhpMethod $iterObj 'rewind' @())
                    while (Is-Truthy (Invoke-PhpMethod $iterObj 'valid' @())) {
                        $curVal = Invoke-PhpMethod $iterObj 'current' @()
                        $curKey = Invoke-PhpMethod $iterObj 'key' @()
                        $rawRefCell = if (Is-PhpRefCell $curVal) { $curVal } else { $null }
                        $val = if ($null -ne $rawRefCell) { $rawRefCell.Value } else { $curVal }
                        if ($curKey -is [long] -or $curKey -is [int]) {
                            [void]$items.Add([pscustomobject]@{
                                IsInteger=$true; Key=$null; RawKey=$null; StringKeyBytes=$null
                                Value=$val; RawRefCell=$rawRefCell
                            })
                        } elseif (Is-PhpStringValue $curKey) {
                            $kb = To-PhpBytes $curKey
                            $parsedIterKey = To-PhpKey $kb
                            if ($parsedIterKey.IsInteger) {
                                [void]$items.Add([pscustomobject]@{
                                    IsInteger=$true; Key=$null; RawKey=$null; StringKeyBytes=$null
                                    Value=$val; RawRefCell=$rawRefCell
                                })
                            } else {
                                [void]$items.Add([pscustomobject]@{
                                    IsInteger=$false; Key=(Get-PhpHostText $kb); RawKey=$null; StringKeyBytes=$kb
                                    Value=$val; RawRefCell=$rawRefCell
                                })
                            }
                        } else {
                            $keyErr = if ($context -ceq 'argument') { 'Keys must be of type int|string during argument unpacking' } else { 'Keys must be of type int|string during array unpacking' }
                            Throw-PhpError 'Error' $keyErr
                        }
                        [void](Invoke-PhpMethod $iterObj 'next' @())
                    }
                    return ,($items.ToArray())
                }
            }
            $gotType = Get-PhpBuiltinTypeName $spreadVal
            if ($context -ceq 'array') {
                Throw-PhpError 'Error' ('Only arrays and Traversables can be unpacked, ' + $gotType + ' given') 'ALL PHP: Only arrays can be unpacked in array literals'
            }
            Throw-PhpError 'TypeError' ('Only arrays and Traversables can be unpacked, ' + $gotType + ' given') 'ALL PHP: Argument unpacking requires array or Traversable'
        }
        function ConvertTo-PhpCallCollectedArray($expressions) {
            $collected = New-PhpArray
            $sawNamed = $false
            foreach ($arg in $expressions) {
                if ($arg.Kind -ceq 'named_argument') {
                    $sawNamed = $true
                    Set-PhpArrayItem $collected $arg.Name (Invoke-PhpExpr $arg.Expr) $false
                } elseif ($arg.Kind -ceq 'spread_argument') {
                    $spreadVal = Invoke-PhpExpr $arg.Expr
                    foreach ($item in (Expand-PhpSpreadValue $spreadVal 'argument')) {
                        if ($item.IsInteger) {
                            if ($sawNamed) {
                                Throw-PhpError 'Error' 'Cannot use positional argument after named argument during unpacking' 'ALL PHP: Positional argument after named argument'
                            }
                            Set-PhpArrayItem $collected $null $item.Value $true
                        } else {
                            $sawNamed = $true
                            Set-PhpArrayItem $collected $item.Key $item.Value $false
                        }
                    }
                } else {
                    if ($sawNamed) {
                        Throw-PhpError 'Error' 'Cannot use positional argument after named argument' 'ALL PHP: Positional argument after named argument'
                    }
                    Set-PhpArrayItem $collected $null (Invoke-PhpExpr $arg) $true
                }
            }
            return $collected
        }
        function Evaluate-PhpUserArguments($expressions, $definition) {
            $referenceArgumentsRoot=$state.ReferenceTemporaryRoots.Count
            try {
            $args=[System.Collections.Generic.List[object]]::new()
            $position=0
            $sawNamed=$false
            foreach ($arg in $expressions) {
                if ($arg.Kind -ceq 'spread_argument') {
                    $spreadVal=Invoke-PhpExpr $arg.Expr
                    if (Is-PhpRefCell $spreadVal) { $spreadVal = $spreadVal.Value }
                    $anyParamByRef = $false
                    foreach ($cpCheck in $definition.Params) {
                        if ($cpCheck.ByRef) { $anyParamByRef = $true; break }
                    }
                    if (Is-PhpArray $spreadVal) {
                        if (-not $anyParamByRef) {
                            foreach ($k in $spreadVal.Items.Keys) {
                                $rawItem = $spreadVal.Items[$k]
                                $itemVal = if (Is-PhpRefCell $rawItem) { $rawItem.Value } else { $rawItem }
                                if ($k.IsInteger) {
                                    if ($sawNamed) {
                                        Throw-PhpError 'Error' 'Cannot use positional argument after named argument during unpacking' 'ALL PHP: Positional argument after named argument'
                                    }
                                    if ($position -lt $definition.Params.Count -and -not $definition.Params[$position].Variadic) { $position++ }
                                    if ($null -eq $itemVal -or $itemVal -is [long] -or $itemVal -is [double] -or $itemVal -is [bool] -or $itemVal -is [AllPhp.ByteValues.PhpBytes]) {
                                        [void]$args.Add($itemVal)
                                    } else {
                                        $cpVal = Copy-PhpValue $itemVal
                                        [void]$args.Add($cpVal)
                                        Add-PhpReferenceArgumentRoot $cpVal
                                    }
                                } else {
                                    $sawNamed = $true
                                    if ($null -eq $itemVal -or $itemVal -is [long] -or $itemVal -is [double] -or $itemVal -is [bool] -or $itemVal -is [AllPhp.ByteValues.PhpBytes]) {
                                        $namedObj = [pscustomobject]@{ PhpType='named_argument'; Name=(Get-PhpHostText $k.BytesValue); Value=$itemVal }
                                        [void]$args.Add($namedObj)
                                    } else {
                                        $cpVal = Copy-PhpValue $itemVal
                                        $namedObj = [pscustomobject]@{ PhpType='named_argument'; Name=(Get-PhpHostText $k.BytesValue); Value=$cpVal }
                                        [void]$args.Add($namedObj)
                                        Add-PhpReferenceArgumentRoot $namedObj
                                    }
                                }
                            }
                            continue
                        }
                        Separate-PhpReferenceBacking $spreadVal
                        foreach ($k in @($spreadVal.Items.Keys)) {
                            if ($k.IsInteger) {
                                if ($sawNamed) {
                                    Throw-PhpError 'Error' 'Cannot use positional argument after named argument during unpacking' 'ALL PHP: Positional argument after named argument'
                                }
                                $param = $null
                                if ($position -lt $definition.Params.Count) {
                                    $param = $definition.Params[$position]
                                    if (-not $param.Variadic) { $position++ }
                                }
                                $rawItem = $spreadVal.Items[$k]
                                if ($null -ne $param -and $param.ByRef) {
                                    $cell = if (Is-PhpRefCell $rawItem) { $rawItem } else {
                                        $newCell = [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $rawItem) }
                                        $spreadVal.Items[$k] = $newCell
                                        $spreadVal.ReferenceCellsKnownAbsent = $false
                                        Add-PhpTraversalEntry $spreadVal $k
                                        Register-PhpTrackedArray $spreadVal
                                        $newCell
                                    }
                                    $value = [pscustomobject]@{ PhpType='refargument'; Cell=$cell; Value=(Copy-PhpValue $cell.Value) }
                                } else {
                                    $uVal = if (Is-PhpRefCell $rawItem) { $rawItem.Value } else { $rawItem }
                                    $value = Copy-PhpValue $uVal
                                }
                                [void]$args.Add($value)
                                Add-PhpReferenceArgumentRoot $value
                            } else {
                                $sawNamed = $true
                                $keyName = Get-PhpHostText $k.BytesValue
                                $param = $null
                                $pScan = 0
                                foreach ($candidate in $definition.Params) {
                                    $pScan++
                                    if ((Test-PhpRawNameEqual $candidate.Name $keyName)) { $param=$candidate; break }
                                }
                                if ($null -eq $param) {
                                    foreach ($candidate in $definition.Params) {
                                        if ($candidate.Variadic) { $param=$candidate; break }
                                    }
                                }
                                $rawItem = $spreadVal.Items[$k]
                                if ($null -ne $param -and $param.ByRef) {
                                    $cell = if (Is-PhpRefCell $rawItem) { $rawItem } else {
                                        $newCell = [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $rawItem) }
                                        $spreadVal.Items[$k] = $newCell
                                        $spreadVal.ReferenceCellsKnownAbsent = $false
                                        Add-PhpTraversalEntry $spreadVal $k
                                        Register-PhpTrackedArray $spreadVal
                                        $newCell
                                    }
                                    $val = [pscustomobject]@{ PhpType='refargument'; Cell=$cell; Value=(Copy-PhpValue $cell.Value) }
                                } else {
                                    $uVal = if (Is-PhpRefCell $rawItem) { $rawItem.Value } else { $rawItem }
                                    $val = Copy-PhpValue $uVal
                                }
                                $namedObj = [pscustomobject]@{ PhpType='named_argument'; Name=$keyName; Value=$val }
                                [void]$args.Add($namedObj)
                                Add-PhpReferenceArgumentRoot $namedObj
                            }
                        }
                        continue
                    }
                    foreach ($item in (Expand-PhpSpreadValue $spreadVal 'argument')) {
                        if ($item.IsInteger) {
                            if ($sawNamed) {
                                Throw-PhpError 'Error' 'Cannot use positional argument after named argument during unpacking' 'ALL PHP: Positional argument after named argument'
                            }
                            $param=$null
                            if ($position -lt $definition.Params.Count) {
                                $param=$definition.Params[$position]
                                if (-not $param.Variadic) { $position++ }
                            }
                            if ($null -ne $param -and $param.ByRef) {
                                if ($isCli -or $PhpDiagnostics) {
                                    Write-PhpDiagnostic 2 ('Cannot pass by-reference argument ' + ($args.Count + 1) + ' of ' + (Get-PhpTypedDisplayName $definition) + '() by unpacking a Traversable, passing by-value instead')
                                    $tmpCell=[pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $item.Value) }
                                    $value=[pscustomobject]@{ PhpType='refargument'; Cell=$tmpCell; Value=(Copy-PhpValue $item.Value) }
                                } else {
                                    $value=Copy-PhpValue $item.Value
                                }
                            } else {
                                $iv = $item.Value
                                if ($null -eq $iv -or $iv -is [long] -or $iv -is [double] -or $iv -is [bool] -or $iv -is [AllPhp.ByteValues.PhpBytes]) {
                                    $value = $iv
                                } else {
                                    $value = Copy-PhpValue $iv
                                    Add-PhpReferenceArgumentRoot $value
                                }
                            }
                            [void]$args.Add($value)
                        } else {
                            $sawNamed=$true
                            $param=$null
                            $paramPos=0
                            $pScan=0
                            foreach ($candidate in $definition.Params) {
                                $pScan++
                                if ((Test-PhpRawNameEqual $candidate.Name $item.Key)) { $param=$candidate; $paramPos=$pScan; break }
                            }
                            if ($null -eq $param) {
                                $pScan=0
                                foreach ($candidate in $definition.Params) {
                                    $pScan++
                                    if ($candidate.Variadic) { $param=$candidate; $paramPos=$pScan; break }
                                }
                            }
                            if ($null -ne $param -and $param.ByRef) {
                                if ($isCli -or $PhpDiagnostics) {
                                    Write-PhpDiagnostic 2 ('Cannot pass by-reference argument ' + $paramPos + ' of ' + (Get-PhpTypedDisplayName $definition) + '() by unpacking a Traversable, passing by-value instead')
                                    $tmpCell=[pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $item.Value) }
                                    $val=[pscustomobject]@{ PhpType='refargument'; Cell=$tmpCell; Value=(Copy-PhpValue $item.Value) }
                                } else {
                                    $val=Copy-PhpValue $item.Value
                                }
                            } else {
                                $val=Copy-PhpValue $item.Value
                            }
                            [void]$args.Add([pscustomobject]@{
                                PhpType='named_argument'; Name=$item.Key; Value=$val
                            })
                            Add-PhpReferenceArgumentRoot $val
                        }
                    }
                    continue
                }
                $name=$null
                $expr=$arg
                if ($arg.Kind -ceq 'named_argument') {
                    $name=$arg.Name
                    $expr=$arg.Expr
                    $sawNamed=$true
                } else {
                    if ($sawNamed) {
                        Throw-PhpError 'Error' 'Cannot use positional argument after named argument' 'ALL PHP: Positional argument after named argument'
                    }
                }
                $param=$null
                $argNum = 0
                if ($null -ne $name) {
                    $pScanIdx = 0
                    foreach ($candidate in $definition.Params) {
                        $pScanIdx++
                        if ((Test-PhpRawNameEqual $candidate.Name $name)) { $param=$candidate; $argNum=$pScanIdx; break }
                    }
                    if ($null -eq $param) {
                        $pScanIdx = 0
                        foreach ($candidate in $definition.Params) {
                            $pScanIdx++
                            if ($candidate.Variadic) { $param=$candidate; $argNum=$pScanIdx; break }
                        }
                    }
                } else {
                    if ($position -lt $definition.Params.Count) {
                        $param=$definition.Params[$position]
                        if (-not $param.Variadic) { $position++ }
                    }
                    $argNum = $args.Count + 1
                }
                if ($null -ne $param -and $param.ByRef -and (Test-PhpContainsNullsafeChain $expr)) {
                    Throw-PhpError 'Error' ((Get-PhpTypedDisplayName $definition) + '(): Argument #' + $argNum + ' ($' + $param.Name + ') could not be passed by reference')
                }
                if ($null -ne $param -and $param.ByRef -and (Test-PhpIsTemporaryWriteChain $expr)) {
                    Throw-PhpError 'Error' 'Cannot use temporary expression in write context'
                }
                if ($null -ne $param -and $param.ByRef -and $expr.Kind -in @('index','property')) {
                    $tmpCallRoot = $expr
                    while ($null -ne $tmpCallRoot -and $tmpCallRoot.Kind -in @('index','property')) { $tmpCallRoot = $tmpCallRoot.Base }
                    if ($null -ne $tmpCallRoot -and $tmpCallRoot.Kind -ceq 'call' -and
                        (-not $tmpCallRoot.PSObject.Properties['Fallback'] -or [string]::IsNullOrEmpty([string]$tmpCallRoot.Fallback)) -and
                        ([string]$tmpCallRoot.Name) -ieq 'func_get_args' -and
                        -not $state.Functions.ContainsKey('func_get_args')) {
                        Throw-PhpError 'Error' 'Cannot use temporary expression in write context'
                    }
                }
                if ($null -ne $param -and $param.ByRef -and $expr.Kind -ceq 'variable' -and $expr.Name -ceq 'GLOBALS') {
                    Throw-PhpError 'Error' ((Get-PhpTypedDisplayName $definition) + '(): Argument #' + $argNum + ' ($' + $param.Name + ') could not be passed by reference')
                }
                if ($null -ne $param -and $param.ByRef -and
                    $expr.Kind -in @('variable','dynamic_variable','index','property','static_property')) {
                    $cell=Get-PhpLValueCell $expr
                    $value=[pscustomobject]@{
                        PhpType='refargument'; Cell=$cell; Value=(Copy-PhpValue $cell.Value)
                    }
                } elseif ($null -ne $param -and $param.ByRef -and $expr.Kind -ceq 'assign_ref') {
                    $oldRefLine = $state.Line
                    if ($expr.PSObject.Properties['Line'] -and $null -ne $expr.Line -and [long]$expr.Line -gt 0) {
                        $state.Line = [long]$expr.Line
                    }
                    try {
                        $cell = if ($expr.Source.Kind -in @('call','method','static_method','invoke')) {
                            Invoke-PhpReferenceCall $expr.Source $null 'Only variables should be assigned by reference' $true
                        } else {
                            Get-PhpLValueCell $expr.Source
                        }
                        [void](Set-PhpReferenceTarget $expr.Target $cell)
                        if ($cell.PSObject.Properties['PendingNonRefNotice'] -and -not [string]::IsNullOrEmpty([string]$cell.PendingNonRefNotice)) {
                            Write-PhpDiagnostic 8 ([string]$cell.PendingNonRefNotice)
                        }
                    } finally {
                        $state.Line = $oldRefLine
                    }
                    $value=[pscustomobject]@{
                        PhpType='refargument'; Cell=$cell; Value=(Copy-PhpValue $cell.Value)
                    }
                } elseif ($null -ne $param -and $param.ByRef -and
                    $expr.Kind -ceq 'assign_expr' -and $expr.Op -ceq '=' -and
                    $expr.Target.Kind -ceq 'array' -and (Test-PhpDestructuringHasByRef $expr.Target) -and
                    $expr.Value.Kind -in @('variable','dynamic_variable','index','property','static_property')) {
                    $rhsCell = Get-PhpLValueCell $expr.Value
                    $assignExprTmpRoot = $state.ReferenceTemporaryRoots.Count
                    if ($rhsCell -is [pscustomobject]) { [void]$state.ReferenceTemporaryRoots.Add($rhsCell) }
                    try {
                        Set-LValue $expr.Target $rhsCell.Value '='
                    } finally {
                        Remove-PhpReferenceTemporaryRoots $assignExprTmpRoot
                    }
                    $value = [pscustomobject]@{
                        PhpType='refargument'; Cell=$rhsCell; Value=(Copy-PhpValue $rhsCell.Value)
                    }
                } elseif ($null -ne $param -and $param.ByRef -and
                    $expr.Kind -in @('call','method','static_method','invoke')) {
                    $cell=Invoke-PhpReferenceCall $expr $null 'Only variables should be passed by reference'
                    $value=[pscustomobject]@{
                        PhpType='refargument'; Cell=$cell; Value=(Copy-PhpValue $cell.Value)
                    }
                } else { $value=Invoke-PhpExpr $expr }
                if ($null -ne $name) {
                    [void]$args.Add([pscustomobject]@{
                        PhpType='named_argument'; Name=$name; Value=$value
                    })
                } else { [void]$args.Add($value) }
                Add-PhpReferenceArgumentRoot $value
            }
            return ,($args.ToArray())
            } finally {
                Remove-PhpReferenceTemporaryRoots $referenceArgumentsRoot
            }
        }
        function Encode-JsonQuoted($value, [long]$flags=0, $errBox=$null, [bool]$isKey=$false) {
            $raw=(To-PhpBytes $value).ToArray()
            if ($state.MemoryLimitBytes -ge 0 -and $raw.Length -gt 65536) {
                Add-PhpMemoryAllocation ([long]$raw.Length * 6)
            }
            $encRes = [AllPhp.JsonRuntime.JsonCodec]::EncodeString($raw, $flags)
            if ($encRes.ErrorCode -ne 0) {
                if ((($flags -band 512) -ne 0) -and $null -ne $errBox) {
                    $errBox.Code = [long]$encRes.ErrorCode
                    $errBox.Message = $encRes.ErrorMessage
                    if ($isKey) { return '""' }
                    return 'null'
                }
                Throw-PhpJsonFailure ([long]$encRes.ErrorCode) $encRes.ErrorMessage
            }
            if ($state.MemoryLimitBytes -ge 0 -and $encRes.Bytes.Length -gt 65536) {
                Add-PhpMemoryAllocation ([long]$encRes.Bytes.Length)
            }
            return [System.Text.Encoding]::UTF8.GetString($encRes.Bytes)
        }
        function Throw-PhpJsonFailure([long]$code, [string]$message) {
            $jsonFailure=[InvalidOperationException]::new($message)
            $jsonFailure.Data['AllPhpJsonError']=$code
            throw $jsonFailure
        }
        function Encode-PhpJsonDeep($initValue, [int]$initDepth, [long]$flags, [int]$maxDepth, $errBox) {
            $partial = ((($flags -band 512) -ne 0) -and ($null -ne $errBox))
            $pretty = (($flags -band 128) -ne 0)
            $forceObj = (($flags -band 16) -ne 0)
            $sep = if ($pretty) { ': ' } else { ':' }
            $activeList = $state['JsonEncodeActive']
            $savedActiveCount = $activeList.Count
            $deepStack = [System.Collections.Generic.List[object]]::new()

            $encodeSimpleScalar = {
                param($sv)
                if ($null -eq $sv) { return 'null' }
                if ($sv -is [bool]) { if ($sv) { return 'true' }; return 'false' }
                if ($sv -is [long]) { return $sv.ToString([Globalization.CultureInfo]::InvariantCulture) }
                if ($sv -is [double]) {
                    if ([double]::IsNaN($sv) -or [double]::IsInfinity($sv)) {
                        if ($partial) {
                            $errBox.Code = [long]7
                            $errBox.Message = 'Inf and NaN cannot be JSON encoded'
                            return '0'
                        }
                        Throw-PhpJsonFailure 7 'Inf and NaN cannot be JSON encoded'
                    }
                    $jf = (Format-PhpFloat $sv (Get-PhpSerializePrecision)).Replace('E','e')
                    if ((($flags -band 1024) -ne 0) -and $jf -cnotmatch '[\.e]') { $jf += '.0' }
                    return $jf
                }
                if (Is-PhpStringValue $sv) {
                    if (($flags -band 32) -ne 0) {
                        $sNumTxt = To-PhpText $sv
                        $mNum = $phpNumericStringRx.Match($sNumTxt)
                        if ($mNum.Success) {
                            $numToken = $mNum.Groups[1].Value
                            if ($numToken -cnotmatch '[\.eE]') {
                                [long]$pLong = 0
                                if ([long]::TryParse($numToken, [Globalization.NumberStyles]::AllowLeadingSign, [Globalization.CultureInfo]::InvariantCulture, [ref]$pLong)) {
                                    return $pLong.ToString([Globalization.CultureInfo]::InvariantCulture)
                                }
                            }
                            [double]$pDbl = 0.0
                            if ([double]::TryParse($numToken, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$pDbl) -and -not [double]::IsNaN($pDbl) -and -not [double]::IsInfinity($pDbl)) {
                                $jf2 = (Format-PhpFloat $pDbl (Get-PhpSerializePrecision)).Replace('E','e')
                                if ((($flags -band 1024) -ne 0) -and $jf2 -cnotmatch '[\.e]') { $jf2 += '.0' }
                                return $jf2
                            }
                        }
                    }
                    return (Encode-JsonQuoted $sv $flags $errBox $false)
                }
                return $null
            }

            $tryPushContainer = {
                param($cv, [int]$cDepth)
                if ($maxDepth -le 0 -or $cDepth -ge $maxDepth) {
                    if ($partial) {
                        $errBox.Code = [long]1
                        $errBox.Message = 'Maximum stack depth exceeded'
                        return 'null'
                    }
                    Throw-PhpJsonFailure 1 'Maximum stack depth exceeded'
                }
                $cArr = Is-PhpArray $cv
                $cObj = if (-not $cArr) { Is-PhpObject $cv } else { $false }
                if (-not $cArr -and -not $cObj) {
                    if ($partial) {
                        $errBox.Code = [long]8
                        $errBox.Message = 'Type is not supported'
                        return 'null'
                    }
                    Throw-PhpJsonFailure 8 'Type is not supported'
                }
                $recTok = if ($cArr) { $cv.ReferenceBacking } else { $cv }
                for ($ai = $activeList.Count - 1; $ai -ge 0; $ai--) {
                    if ([object]::ReferenceEquals($activeList[$ai], $recTok)) {
                        if ($partial) {
                            $errBox.Code = [long]6
                            $errBox.Message = 'Recursion detected'
                            return 'null'
                        }
                        Throw-PhpJsonFailure 6 'Recursion detected'
                    }
                }
                if ($cObj -and $cv.Class -ne 'stdClass') {
                    $isCustomSpecial = ($state.PreludeLoaded -and (Test-PhpInstanceOf $cv.Class 'JsonSerializable')) -or
                        ($state.Classes.ContainsKey($cv.Class) -and $state.Classes[$cv.Class].PSObject.Properties['Enum'] -and $state.Classes[$cv.Class].Enum)
                    if ($isCustomSpecial) {
                        return (Encode-PhpJson $cv $cDepth $null $flags $maxDepth $errBox $false)
                    }
                }
                $cKeys = [System.Collections.Generic.List[object]]::new()
                $cVals = [System.Collections.Generic.List[object]]::new()
                $isList = $cArr -and (-not $forceObj)
                if ($cArr) {
                    $idx = [long]0
                    foreach ($ak in $cv.Items.Keys) {
                        if ($isList -and (-not $ak.IsInteger -or $ak.IntegerValue -ne $idx)) { $isList = $false }
                        $idx++
                        [void]$cKeys.Add((Get-PhpKeyValue $ak))
                        [void]$cVals.Add($cv.Items[$ak])
                    }
                } else {
                    [void](Initialize-PhpLazyObject $cv)
                    $realObj = Resolve-PhpRealObject $cv
                    if ($realObj.Class -cne 'SensitiveParameterValue') {
                        $seenP = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                        $jChain = $null
                        if ($cv.Class -ne 'stdClass' -and $state.Classes.ContainsKey($cv.Class)) {
                            $jChain = Get-PhpClassChain $cv.Class
                            for ($ji = $jChain.Count - 1; $ji -ge 0; $ji--) {
                                foreach ($jp in $jChain[$ji].Properties) {
                                    if ($jp.Static -or $jp.Visibility -ceq 'private' -or -not $seenP.Add([string]$jp.Name)) { continue }
                                    $effJp = Find-PhpProperty $cv.Class $jp.Name $false
                                    if ($null -eq $effJp -or $effJp.Visibility -cne 'public' -or ($effJp.Owner -ceq 'XMLReader' -and (Test-PhpPropertyIsVirtual $effJp))) { continue }
                                    if ($effJp.PSObject.Properties['GetHook'] -and $null -ne $effJp.GetHook) {
                                        $hv = Invoke-PhpPropertyHook $cv $effJp 'get'
                                        [void]$cKeys.Add([string]$effJp.Name)
                                        [void]$cVals.Add($hv)
                                    } elseif (-not (Test-PhpPropertyIsVirtual $effJp)) {
                                        $jst = Get-PhpObjectPropertyStorage $realObj $effJp ([string]$effJp.Name)
                                        $jPres = if ($jst.Store -is [System.Collections.Specialized.OrderedDictionary]) { $jst.Store.Contains($jst.Key) } else { $jst.Store.ContainsKey($jst.Key) }
                                        if ($jPres -and -not (Test-PhpTypedCellUninitialized $jst.Store[$jst.Key] $jst.Store $jst.Key)) {
                                            [void]$cKeys.Add([string]$effJp.Name)
                                            [void]$cVals.Add($jst.Store[$jst.Key])
                                        }
                                    }
                                }
                            }
                        }
                        foreach ($dk in @($realObj.Props.Keys)) {
                            if (-not $seenP.Add([string]$dk)) { continue }
                            if ($null -ne $jChain -and $jChain.Count -gt 0) {
                                $ownD = $null
                                foreach ($op in $jChain[0].Properties) {
                                    if (-not $op.Static -and (Test-PhpRawNameEqual $op.Name ([string]$dk))) { $ownD = $op; break }
                                }
                                if ($null -ne $ownD -and $ownD.Visibility -cne 'public') { continue }
                            }
                            [void]$cKeys.Add([string]$dk)
                            [void]$cVals.Add($realObj.Props[$dk])
                        }
                    }
                }
                [void]$activeList.Add($recTok)
                [void]$deepStack.Add([pscustomobject]@{
                    Depth = $cDepth
                    IsList = $isList
                    Keys = $cKeys
                    Vals = $cVals
                    NextIdx = 0
                    Parts = [System.Collections.Generic.List[string]]::new($cVals.Count)
                    PendingKey = $null
                })
                return $null
            }

            try {
                $initImm = & $tryPushContainer $initValue $initDepth
                if ($null -ne $initImm) { return $initImm }
                while ($deepStack.Count -gt 0) {
                    $f = $deepStack[$deepStack.Count - 1]
                    if ($f.NextIdx -lt $f.Vals.Count) {
                        $ci = $f.NextIdx
                        $f.NextIdx = $ci + 1
                        $childV = $f.Vals[$ci]
                        if (Is-PhpRefCell $childV) { $childV = $childV.Value }
                        $imm = & $encodeSimpleScalar $childV
                        if ($null -eq $imm) {
                            $f.PendingKey = if ($f.IsList) { $null } else { $f.Keys[$ci] }
                            $imm = & $tryPushContainer $childV ($f.Depth + 1)
                        }
                        if ($null -ne $imm) {
                            if ($f.IsList) {
                                [void]$f.Parts.Add($imm)
                            } else {
                                [void]$f.Parts.Add((Encode-JsonQuoted $f.Keys[$ci] $flags $errBox $true) + $sep + $imm)
                            }
                        }
                    } else {
                        $deepStack.RemoveAt($deepStack.Count - 1)
                        $activeList.RemoveAt($activeList.Count - 1)
                        $doneStr = if ($f.Parts.Count -eq 0) {
                            if ($f.IsList) { '[]' } else { '{}' }
                        } elseif ($pretty) {
                            $childInd = '    ' * ($f.Depth + 1)
                            $closeInd = '    ' * $f.Depth
                            $jStr = "`n" + $childInd + [string]::Join(",`n" + $childInd, $f.Parts.ToArray()) + "`n" + $closeInd
                            if ($f.IsList) { '[' + $jStr + ']' } else { '{' + $jStr + '}' }
                        } else {
                            $fStr = [string]::Join(',', $f.Parts.ToArray())
                            if ($f.IsList) { '[' + $fStr + ']' } else { '{' + $fStr + '}' }
                        }
                        if ($deepStack.Count -eq 0) {
                            return $doneStr
                        }
                        $pf = $deepStack[$deepStack.Count - 1]
                        if ($pf.IsList) {
                            [void]$pf.Parts.Add($doneStr)
                        } else {
                            [void]$pf.Parts.Add((Encode-JsonQuoted $pf.PendingKey $flags $errBox $true) + $sep + $doneStr)
                        }
                    }
                }
                return 'null'
            } finally {
                while ($activeList.Count -gt $savedActiveCount) {
                    $activeList.RemoveAt($activeList.Count - 1)
                }
            }
        }
        function Encode-PhpJson($value, [int]$depth=0, $path=$null, [long]$flags=0, [int]$maxDepth=512, $errBox=$null, [bool]$skipJsonSer=$false) {
            if(Is-PhpRefCell $value){$value=$value.Value}
            $partial = ((($flags -band 512) -ne 0) -and ($null -ne $errBox))
            if($maxDepth -le 0 -or $depth -ge $maxDepth){
                if ($partial) {
                    $errBox.Code = [long]1
                    $errBox.Message = 'Maximum stack depth exceeded'
                    return 'null'
                }
                Throw-PhpJsonFailure 1 'Maximum stack depth exceeded'
            }
            if($null -eq $value){return 'null'}
            if($value -is [bool]){if($value){return 'true'};return 'false'}
            if($value -is [long]){return $value.ToString([Globalization.CultureInfo]::InvariantCulture)}
            if($value -is [double]){
                if([double]::IsNaN($value)-or[double]::IsInfinity($value)){
                    if ($partial) {
                        $errBox.Code = [long]7
                        $errBox.Message = 'Inf and NaN cannot be JSON encoded'
                        return '0'
                    }
                    Throw-PhpJsonFailure 7 'Inf and NaN cannot be JSON encoded'
                }
                $jsonFloat = (Format-PhpFloat $value (Get-PhpSerializePrecision)).Replace('E','e')
                if ((($flags -band 1024) -ne 0) -and $jsonFloat -cnotmatch '[\.e]') { $jsonFloat += '.0' }
                return $jsonFloat
            }
            if(Is-PhpStringValue $value){
                if (($flags -band 32) -ne 0) {
                    $sNumTxt = To-PhpText $value
                    $mNum = $phpNumericStringRx.Match($sNumTxt)
                    if ($mNum.Success) {
                        $numToken = $mNum.Groups[1].Value
                        if ($numToken -cnotmatch '[\.eE]') {
                            [long]$parsedLong = 0
                            if ([long]::TryParse($numToken, [Globalization.NumberStyles]::AllowLeadingSign, [Globalization.CultureInfo]::InvariantCulture, [ref]$parsedLong)) {
                                return $parsedLong.ToString([Globalization.CultureInfo]::InvariantCulture)
                            }
                        }
                        [double]$parsedDbl = 0.0
                        if ([double]::TryParse($numToken, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$parsedDbl) -and -not [double]::IsNaN($parsedDbl) -and -not [double]::IsInfinity($parsedDbl)) {
                            $jF = (Format-PhpFloat $parsedDbl (Get-PhpSerializePrecision)).Replace('E','e')
                            if ((($flags -band 1024) -ne 0) -and $jF -cnotmatch '[\.e]') { $jF += '.0' }
                            return $jF
                        }
                    }
                }
                return (Encode-JsonQuoted $value $flags $errBox $false)
            }
            $array=Is-PhpArray $value
            $object=Is-PhpObject $value
            if(-not$array-and-not$object){
                if ($partial) {
                    $errBox.Code = [long]8
                    $errBox.Message = 'Type is not supported'
                    return 'null'
                }
                Throw-PhpJsonFailure 8 'Type is not supported'
            }
            if (-not $state.ContainsKey('JsonEncodeActive') -or $null -eq $state['JsonEncodeActive']) {
                $state['JsonEncodeActive'] = [System.Collections.Generic.List[object]]::new()
            }
            $activeList = $state['JsonEncodeActive']
            if ($depth -ge 32) {
                return (Encode-PhpJsonDeep $value $depth $flags $maxDepth $errBox)
            }
            $recToken = if ($array) { $value.ReferenceBacking } else { $value }
            for ($ai = $activeList.Count - 1; $ai -ge 0; $ai--) {
                if ([object]::ReferenceEquals($activeList[$ai], $recToken)) {
                    if ($partial) {
                        $errBox.Code = [long]6
                        $errBox.Message = 'Recursion detected'
                        return 'null'
                    }
                    Throw-PhpJsonFailure 6 'Recursion detected'
                }
            }
            [void]$activeList.Add($recToken)
            try {
                if($object -and -not $skipJsonSer -and $value.Class -ne 'stdClass' -and $state.PreludeLoaded -and (Test-PhpInstanceOf $value.Class 'JsonSerializable')) {
                    $jsVal = Invoke-PhpMethod $value 'jsonSerialize' @()
                    if (-not [object]::ReferenceEquals($jsVal, $value)) {
                        return (Encode-PhpJson $jsVal ($depth+1) $path $flags $maxDepth $errBox $false)
                    }
                }
                if($object-and$state.Classes.ContainsKey($value.Class)-and
                    $state.Classes[$value.Class].PSObject.Properties['Enum']-and$state.Classes[$value.Class].Enum){
                    if($null -eq $state.Classes[$value.Class].BackingType){
                        if ($partial) {
                            $errBox.Code = [long]11
                            $errBox.Message = 'Non-backed enums have no default serialization'
                            return 'null'
                        }
                        Throw-PhpJsonFailure 11 'Non-backed enums have no default serialization'
                    }
                    return (Encode-PhpJson $value.Props['value'] $depth $path $flags $maxDepth $errBox $false)
                }
                $parts=[Collections.Generic.List[string]]::new()
                $pretty = (($flags -band 128) -ne 0)
                $forceObj = (($flags -band 16) -ne 0)
                $list=$array -and (-not $forceObj)
                [long]$chunkMemAcc = 0
                if($array){
                    $snapKeys = [System.Collections.Generic.List[object]]::new($value.Items.Count)
                    $snapVals = [System.Collections.Generic.List[object]]::new($value.Items.Count)
                    $index=[long]0
                    foreach ($sk in $value.Items.Keys) {
                        if ($list -and (-not $sk.IsInteger -or $sk.IntegerValue -ne $index)) { $list = $false }
                        $index++
                        [void]$snapKeys.Add($sk)
                        [void]$snapVals.Add($value.Items[$sk])
                    }
                    for ($si = 0; $si -lt $snapKeys.Count; $si++) {
                        $encoded = Encode-PhpJson $snapVals[$si] ($depth+1) $path $flags $maxDepth $errBox $false
                        if($list){
                            [void]$parts.Add($encoded)
                            if ($state.MemoryLimitBytes -ge 0 -and $snapKeys.Count -gt 256) {
                                $chunkMemAcc += ([long]$encoded.Length + 24)
                                if (($si -band 255) -eq 255 -and $chunkMemAcc -ge 65536) {
                                    Add-PhpMemoryAllocation $chunkMemAcc
                                    $chunkMemAcc = 0
                                }
                            }
                        } else {
                            $sep = if ($pretty) { ': ' } else { ':' }
                            $entryStr = (Encode-JsonQuoted (Get-PhpKeyValue $snapKeys[$si]) $flags $errBox $true)+$sep+$encoded
                            [void]$parts.Add($entryStr)
                            if ($state.MemoryLimitBytes -ge 0 -and $snapKeys.Count -gt 256) {
                                $chunkMemAcc += ([long]$entryStr.Length + 24)
                                if (($si -band 255) -eq 255 -and $chunkMemAcc -ge 65536) {
                                    Add-PhpMemoryAllocation $chunkMemAcc
                                    $chunkMemAcc = 0
                                }
                            }
                        }
                    }
                } else {
                    [void](Initialize-PhpLazyObject $value)
                    $realJsonObj = Resolve-PhpRealObject $value
                    if ($realJsonObj.Class -cne 'SensitiveParameterValue') {
                    if (Test-PhpSxeObject $realJsonObj) {
                        foreach ($deJ in (Get-PhpObjectDumpEntries $realJsonObj)) {
                            if (-not $deJ.Present -or $deJ.Visibility -cne 'public') { continue }
                            $encJ = Encode-PhpJson $deJ.Value ($depth+1) $path $flags $maxDepth $errBox $false
                            $sepJ = if ($pretty) { ': ' } else { ':' }
                            [void]$parts.Add((Encode-JsonQuoted ([string]$deJ.Name) $flags $errBox $true)+$sepJ+$encJ)
                        }
                    } else {
                    $seenJsonProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    $jChain = $null
                    if ($value.Class -ne 'stdClass' -and $state.Classes.ContainsKey($value.Class)) {
                        $jChain = Get-PhpClassChain $value.Class
                        for ($ji = $jChain.Count - 1; $ji -ge 0; $ji--) {
                            foreach ($jp in $jChain[$ji].Properties) {
                                if ($jp.Static) { continue }
                                if ($jp.Visibility -ceq 'private') { continue }
                                if (-not $seenJsonProps.Add([string]$jp.Name)) { continue }
                                $effJp = Find-PhpProperty $value.Class $jp.Name $false
                                if ($null -eq $effJp -or $effJp.Visibility -cne 'public' -or ($effJp.Owner -ceq 'XMLReader' -and (Test-PhpPropertyIsVirtual $effJp))) { continue }
                                if ($effJp.PSObject.Properties['GetHook'] -and $null -ne $effJp.GetHook) {
                                    $hv = Invoke-PhpPropertyHook $value $effJp 'get'
                                    $encoded = Encode-PhpJson $hv ($depth+1) $path $flags $maxDepth $errBox $false
                                    $sep = if ($pretty) { ': ' } else { ':' }
                                    [void]$parts.Add((Encode-JsonQuoted $effJp.Name $flags $errBox $true)+$sep+$encoded)
                                } elseif (-not (Test-PhpPropertyIsVirtual $effJp)) {
                                    $jst = Get-PhpObjectPropertyStorage $realJsonObj $effJp ([string]$effJp.Name)
                                    $jPres = if ($jst.Store -is [System.Collections.Specialized.OrderedDictionary]) { $jst.Store.Contains($jst.Key) } else { $jst.Store.ContainsKey($jst.Key) }
                                    if ($jPres -and -not (Test-PhpTypedCellUninitialized $jst.Store[$jst.Key] $jst.Store $jst.Key)) {
                                        $encoded = Encode-PhpJson $jst.Store[$jst.Key] ($depth+1) $path $flags $maxDepth $errBox $false
                                        $sep = if ($pretty) { ': ' } else { ':' }
                                        [void]$parts.Add((Encode-JsonQuoted $effJp.Name $flags $errBox $true)+$sep+$encoded)
                                    }
                                }
                            }
                        }
                    }
                    foreach ($dk in @($realJsonObj.Props.Keys)) {
                        if (-not $seenJsonProps.Add([string]$dk)) { continue }
                        if ($null -ne $jChain -and $jChain.Count -gt 0) {
                            $ownJsonDecl = $null
                            foreach ($op in $jChain[0].Properties) {
                                if (-not $op.Static -and (Test-PhpRawNameEqual $op.Name ([string]$dk))) { $ownJsonDecl = $op; break }
                            }
                            if ($null -ne $ownJsonDecl -and $ownJsonDecl.Visibility -cne 'public') { continue }
                        }
                        $encoded = Encode-PhpJson $realJsonObj.Props[$dk] ($depth+1) $path $flags $maxDepth $errBox $false
                        $sep = if ($pretty) { ': ' } else { ':' }
                        [void]$parts.Add((Encode-JsonQuoted ([string]$dk) $flags $errBox $true)+$sep+$encoded)
                    }
                    }
                    }
                }
                if($parts.Count -eq 0){
                    if($list){return '[]'}
                    return '{}'
                }
                if($pretty){
                    $childIndent = '    ' * ($depth + 1)
                    $closeIndent = '    ' * $depth
                    $joined = "`n" + $childIndent + [string]::Join(",`n" + $childIndent, $parts.ToArray()) + "`n" + $closeIndent
                    if ($state.MemoryLimitBytes -ge 0 -and $chunkMemAcc -eq 0 -and $joined.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$joined.Length) }
                    if($list){return ('['+$joined+']')}
                    return ('{'+$joined+'}')
                }
                $flatJoined = [string]::Join(',',$parts.ToArray())
                if ($state.MemoryLimitBytes -ge 0 -and $chunkMemAcc -eq 0 -and $flatJoined.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$flatJoined.Length) }
                if($list){return ('['+$flatJoined+']')}
                return ('{'+$flatJoined+'}')
            } finally {$activeList.RemoveAt($activeList.Count-1)}
        }
        function New-PhpStdObject {
            $stdObj = [pscustomobject]@{
                PhpType='object'
                Id=$(if ($state.FreeObjectIds.Count -gt 0) { [long]$state.FreeObjectIds.Pop() } else { $state.ObjectSeq++; [long]$state.ObjectSeq })
                Class='stdClass'
                Props=[System.Collections.Specialized.OrderedDictionary]::new(
                    [System.StringComparer]::Ordinal)
            }
            if (-not $state.ParsingInternalPrelude) {
                if ($state.GeneratorReplayMute -gt 0) {
                    $stdObj | Add-Member -NotePropertyName ReplayMutedAlloc -NotePropertyValue $true -Force
                }
                [void]$state.TrackedObjects.Add($stdObj)
                $state['ObjAllocCount'] = [long]$state['ObjAllocCount'] + 1
            }
            return $stdObj
        }
        function Convert-JsonToPhp($value, [bool]$assoc, [int]$depth = 0) {
            if ($depth -ge 64) { throw 'ALL PHP: JSON nesting depth exceeded (64)' }
            if ($null -eq $value) { return $null }
            if ($value -is [bool] -or $value -is [string]) { return (ConvertTo-PhpOwnedValue $value) }
            if ($value -is [System.ValueType]) {
                # JSON integers become PHP int when they fit in 64 bits; everything else is float.
                if ($value -is [double] -or $value -is [single]) { return [double]$value }
                if ($value -is [decimal]) {
                    $scale = ([decimal]::GetBits($value)[3] -shr 16) -band 0xFF
                    if ($scale -eq 0 -and $value -ge $phpIntMinDec -and $value -le $phpIntMaxDec) {
                        return [long]$value
                    }
                    return [double]$value
                }
                if ($value -is [bigint]) {
                    if ($value -ge [bigint][long]::MinValue -and $value -le [bigint][long]::MaxValue) {
                        return [long]$value
                    }
                    return [double]$value
                }
                return [long]$value
            }
            if ($value -is [array] -or $value -is [System.Collections.ArrayList]) {
                $array = New-PhpArray
                foreach ($item in $value) {
                    Set-PhpArrayItem $array $null (Convert-JsonToPhp $item $assoc ($depth + 1)) $true
                }
                return $array
            }
            if ($value -is [pscustomobject] -or $value -is [System.Collections.IDictionary]) {
                if ($assoc) { $result = New-PhpArray }
                else { $result = New-PhpStdObject }
                if ($value -is [System.Collections.IDictionary]) {
                    foreach ($key in $value.Keys) {
                        $converted = Convert-JsonToPhp $value[$key] $assoc ($depth + 1)
                        if ($assoc) { Set-PhpArrayItem $result ([string]$key) $converted $false }
                        else { $result.Props[[string]$key] = Copy-PhpValue $converted }
                    }
                } else {
                    foreach ($pair in $value.PSObject.Properties) {
                        if ($pair.MemberType -ne 'NoteProperty') { continue }
                        $converted = Convert-JsonToPhp $pair.Value $assoc ($depth + 1)
                        if ($assoc) { Set-PhpArrayItem $result ([string]$pair.Name) $converted $false }
                        else { $result.Props[[string]$pair.Name] = Copy-PhpValue $converted }
                    }
                }
                return $result
            }
            throw 'ALL PHP: Unsupported decoded JSON type'
        }
        function Convert-JsonNodeToPhp([AllPhp.JsonRuntime.JsonNode]$node, [bool]$assoc) {
            if ($null -eq $node) { return $null }
            switch ($node.Kind) {
                0 { return $null }
                1 { return [bool]$node.BoolVal }
                2 { return [long]$node.IntVal }
                3 { return [double]$node.FloatVal }
                4 { return [AllPhp.ByteValues.PhpBytes]::FromBytes($node.BytesVal) }
            }
            $rootVal = if ($node.Kind -eq 5 -or $assoc) { New-PhpArray } else { New-PhpStdObject }
            $workStack = [System.Collections.Generic.Stack[object]]::new()
            $workStack.Push([pscustomobject]@{ Container = $rootVal; Node = $node })
            while ($workStack.Count -gt 0) {
                $item = $workStack.Pop()
                $cont = $item.Container
                $jn = $item.Node
                if ($jn.Kind -eq 5) {
                    foreach ($cn in $jn.ArrayItems) {
                        $cVal = switch ($cn.Kind) {
                            0 { $null }
                            1 { [bool]$cn.BoolVal }
                            2 { [long]$cn.IntVal }
                            3 { [double]$cn.FloatVal }
                            4 { [AllPhp.ByteValues.PhpBytes]::FromBytes($cn.BytesVal) }
                            5 { $na = New-PhpArray; $workStack.Push([pscustomobject]@{ Container = $na; Node = $cn }); $na }
                            6 { $no = if ($assoc) { New-PhpArray } else { New-PhpStdObject }; $workStack.Push([pscustomobject]@{ Container = $no; Node = $cn }); $no }
                        }
                        $ni = [long]$cont.NextIndex
                        if ($ni -eq [long]::MinValue) { $ni = [long]0 }
                        $nk = [AllPhp.ByteValues.PhpKey]::FromInteger($ni)
                        $cont.Items[$nk] = $cVal
                        if ($ni -lt [long]::MaxValue) { $cont.NextIndex = $ni + 1 } else { $cont.NextIndex = [long]::MaxValue }
                    }
                } else {
                    foreach ($kv in $jn.ObjectItems) {
                        $cn = $kv.Value
                        $cVal = switch ($cn.Kind) {
                            0 { $null }
                            1 { [bool]$cn.BoolVal }
                            2 { [long]$cn.IntVal }
                            3 { [double]$cn.FloatVal }
                            4 { [AllPhp.ByteValues.PhpBytes]::FromBytes($cn.BytesVal) }
                            5 { $na = New-PhpArray; $workStack.Push([pscustomobject]@{ Container = $na; Node = $cn }); $na }
                            6 { $no = if ($assoc) { New-PhpArray } else { New-PhpStdObject }; $workStack.Push([pscustomobject]@{ Container = $no; Node = $cn }); $no }
                        }
                        if ($assoc) {
                            $pk = To-PhpKey ([AllPhp.ByteValues.PhpBytes]::FromBytes($kv.Key)) $true 'array'
                            $cont.Items[$pk] = $cVal
                            if ($pk.IsInteger -and $pk.IntegerValue -ge [long]$cont.NextIndex) {
                                $cont.NextIndex = if ($pk.IntegerValue -lt [long]::MaxValue) { $pk.IntegerValue + 1 } else { [long]::MaxValue }
                            }
                        } else {
                            $kStr = [System.Text.Encoding]::UTF8.GetString($kv.Key)
                            $cont.Props[$kStr] = $cVal
                        }
                    }
                }
            }
            return $rootVal
        }
        # ---- PHP number model: int = System.Int64, float = System.Double (IEEE-754) ----
        $phpIntMinDec = [decimal]::Parse('-9223372036854775808')
        $phpIntMaxDec = [decimal]::Parse('9223372036854775807')
        $phpTwo64 = [bigint]::Pow(2, 64)
        $phpTwo63 = [bigint]::Pow(2, 63)
        $phpNumericStringRx = [regex]::new(
            '^[ \t\n\r\v\f]*([+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)[ \t\n\r\v\f]*$')
        $phpLeadingNumericRx = [regex]::new(
            '^[ \t\n\r\v\f]*([+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?)')
        function Is-PhpNum($value) { return ($value -is [long] -or $value -is [double]) }
        # Exact decimal expansion of a finite, non-zero double (sign ignored).
        function Get-PhpFloatParts([double]$d) {
            $bits = [BitConverter]::DoubleToInt64Bits([Math]::Abs($d))
            $exp = [int](($bits -shr 52) -band 0x7FF)
            $frac = $bits -band 0xFFFFFFFFFFFFF
            if ($exp -eq 0) { $m = [bigint]$frac; $e = -1074 }
            else { $m = [bigint]($frac -bor 0x10000000000000); $e = $exp - 1075 }
            if ($e -ge 0) { $unit = [bigint]::Pow(2, $e); $scale = 0 }
            else { $unit = [bigint]::Pow(5, -$e); $scale = -$e }
            $n = $m * $unit
            $digits = $n.ToString()
            return [pscustomobject]@{
                Digits=$digits; Point=($digits.Length - $scale); N=$n; Scale=$scale
                Unit=$unit; Even=$m.IsEven; Boundary=($frac -eq 0 -and $exp -gt 1)
            }
        }
        # Round a digit string to $count significant digits (round-half-even on the exact value).
        function Round-PhpDigits([string]$digits, [int]$point, [int]$count) {
            if ($digits.Length -gt $count) {
                $head = $digits.Substring(0, $count)
                $rest = $digits.Substring($count)
                $first = [int]$rest[0] - 48
                $up = $false
                if ($first -gt 5) { $up = $true }
                elseif ($first -eq 5) {
                    if ($rest.Substring(1).Trim([char]'0').Length -gt 0) { $up = $true }
                    else { $up = ((([int]$head[$count - 1] - 48) % 2) -eq 1) }
                }
                if ($up) {
                    $chars = $head.ToCharArray()
                    $i = $count - 1
                    while ($i -ge 0) {
                        if ($chars[$i] -eq [char]'9') { $chars[$i] = [char]'0'; $i-- }
                        else { $chars[$i] = [char]([int]$chars[$i] + 1); break }
                    }
                    $head = [string]::new($chars)
                    if ($i -lt 0) { $head = '1' + $head; $point++ }
                }
                $digits = $head
            }
            $digits = $digits.TrimEnd([char]'0')
            if ($digits.Length -eq 0) { $digits = '0' }
            return [pscustomobject]@{ Digits=$digits; Point=$point }
        }
        # True when the decimal 0.<digits> x 10^point converts back to exactly the same double.
        function Test-PhpFloatRoundTrip($parts, [string]$digits, [int]$point) {
            $k = $point - $digits.Length + $parts.Scale
            $c = [bigint]::Parse($digits)
            $n = $parts.N
            $unit = $parts.Unit
            if ($k -ge 0) { $c = $c * [bigint]::Pow(10, $k) }
            else { $scaleUp = [bigint]::Pow(10, -$k); $n = $n * $scaleUp; $unit = $unit * $scaleUp }
            $diff = [bigint]::Abs($c - $n)
            $factor = 2
            if ($parts.Boundary -and $c -lt $n) { $factor = 4 }
            $lhs = $diff * $factor
            if ($lhs -lt $unit) { return $true }
            return ($lhs -eq $unit -and $parts.Even)
        }
        function Get-PhpFloatPrecision {
            if ($null -ne $state -and $state.Ini -and $state.Ini.ContainsKey('precision')) {
                $p = 14
                if ([int]::TryParse(([string]$state.Ini['precision']).Trim(), [ref]$p)) {
                    if ($p -lt 0) { return 0 }
                    if ($p -eq 0) { return 1 }
                    return [Math]::Min($p, 200)
                }
            }
            return 14
        }
        function Get-PhpSerializePrecision {
            if ($null -ne $state -and $state.Ini -and $state.Ini.ContainsKey('serialize_precision')) {
                $sp = -1
                if ([int]::TryParse(([string]$state.Ini['serialize_precision']).Trim(), [ref]$sp)) {
                    if ($sp -lt 0) { return 0 }
                    if ($sp -eq 0) { return 1 }
                    return [Math]::Min($sp, 200)
                }
            }
            return 0
        }
        # $precision 14 = PHP "precision" ini default (echo, string conversion).
        # $precision 0  = shortest round-trip form (serialize_precision=-1: var_dump, json_encode).
        function Format-PhpFloat([double]$d, [int]$precision, [bool]$forceScientific = $false) {
            if ([double]::IsNaN($d)) { return 'NAN' }
            if ([double]::IsPositiveInfinity($d)) { return 'INF' }
            if ([double]::IsNegativeInfinity($d)) { return '-INF' }
            $sign = if ([BitConverter]::DoubleToInt64Bits($d) -lt 0) { '-' } else { '' }
            if ($d -eq 0) { return ($sign + '0') }
            $parts = Get-PhpFloatParts $d
            if ($precision -gt 0) {
                $limit = $precision
                $r = Round-PhpDigits $parts.Digits $parts.Point $precision
            } else {
                $limit = 17
                $lo = 1
                $hi = 17
                $r = Round-PhpDigits $parts.Digits $parts.Point 17
                while ($lo -lt $hi) {
                    $mid = [int][Math]::Floor(($lo + $hi) / 2)
                    $t = Round-PhpDigits $parts.Digits $parts.Point $mid
                    if (Test-PhpFloatRoundTrip $parts $t.Digits $t.Point) { $hi = $mid; $r = $t }
                    else { $lo = $mid + 1 }
                }
            }
            $dg = $r.Digits
            $pt = $r.Point
            if ($forceScientific -or $pt -lt -3 -or $pt -gt $limit) {
                $e = $pt - 1
                $mant = $dg.Substring(0, 1) + '.'
                if ($dg.Length -gt 1) { $mant += $dg.Substring(1) } else { $mant += '0' }
                if ($e -lt 0) { return ($sign + $mant + 'E-' + [string](-$e)) }
                return ($sign + $mant + 'E+' + [string]$e)
            }
            if ($pt -le 0) { return ($sign + '0.' + ('0' * (-$pt)) + $dg) }
            if ($pt -ge $dg.Length) { return ($sign + $dg + ('0' * ($pt - $dg.Length))) }
            return ($sign + $dg.Substring(0, $pt) + '.' + $dg.Substring($pt))
        }
        # Numeric string -> int/float, or $null when the string is not numeric.
        function ConvertFrom-PhpNumericString($text, [bool]$leadingOnly) {
            $text = Get-PhpNumericView $text
            $m = if ($leadingOnly) { $phpLeadingNumericRx.Match($text) } else { $phpNumericStringRx.Match($text) }
            if (-not $m.Success) { return $null }
            $body = $m.Groups[1].Value
            $inv = [System.Globalization.CultureInfo]::InvariantCulture
            if ($body.IndexOfAny([char[]]'.eE') -lt 0) {
                $n = [long]0
                if ([long]::TryParse($body, [System.Globalization.NumberStyles]::AllowLeadingSign, $inv, [ref]$n)) {
                    return $n
                }
                return (ConvertTo-PhpDoubleFromBigInt (
                    [bigint]::Parse($body, [System.Globalization.NumberStyles]::AllowLeadingSign, $inv)))
            }
            return (Parse-PhpExactFloat $body)
        }
        # float -> int the way PHP does on 64-bit: truncate, wrap modulo 2^64, NAN/INF become 0.
        function To-PhpInt($value) {
            if ($value -is [long]) { return $value }
            if ($value -is [double]) {
                if ([double]::IsNaN($value) -or [double]::IsInfinity($value)) { return [long]0 }
                $t = [Math]::Truncate($value)
                if ($t -ge -9223372036854775808.0 -and $t -lt 9223372036854775808.0) { return [long]$t }
                $wrapped = [bigint]::Remainder([bigint]$t, $phpTwo64)
                if ($wrapped -ge $phpTwo63) { $wrapped = $wrapped - $phpTwo64 }
                elseif ($wrapped -lt -$phpTwo63) { $wrapped = $wrapped + $phpTwo64 }
                return [long]$wrapped
            }
            return (To-PhpInt (To-Number $value))
        }
        function Php-Add($a, $b) {
            if ($a -is [long] -and $b -is [long]) {
                $r = [System.Decimal]$a + [System.Decimal]$b
                if ($r -ge $phpIntMinDec -and $r -le $phpIntMaxDec) { return [long]$r }
            }
            return ([double]$a + [double]$b)
        }
        function Php-Sub($a, $b) {
            if ($a -is [long] -and $b -is [long]) {
                $r = [System.Decimal]$a - [System.Decimal]$b
                if ($r -ge $phpIntMinDec -and $r -le $phpIntMaxDec) { return [long]$r }
            }
            return ([double]$a - [double]$b)
        }
        function Php-Mul($a, $b) {
            if ($a -is [long] -and $b -is [long]) {
                $r = $null
                try { $r = [System.Decimal]$a * [System.Decimal]$b } catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw } $r = $null }
                if ($null -ne $r -and $r -ge $phpIntMinDec -and $r -le $phpIntMaxDec) { return [long]$r }
            }
            return ([double]$a * [double]$b)
        }
        function Php-Neg($a) {
            if ($a -is [long]) {
                if ($a -eq [long]::MinValue) { return ([double]$a * -1.0) }
                return [long](-$a)
            }
            # Multiply so that negating 0.0 yields IEEE negative zero.
            return ([double]$a * -1.0)
        }
        function Php-Div($a, $b) {
            if ($b -eq 0) { Throw-PhpError 'DivisionByZeroError' 'Division by zero' 'ALL PHP: Division by zero' }
            if ($a -is [long] -and $b -is [long]) {
                if ($b -eq -1) { return (Php-Neg $a) }
                $rem = [long]0
                $quot = [Math]::DivRem([long]$a, [long]$b, [ref]$rem)
                if ($rem -eq 0) { return [long]$quot }
            }
            return ([double]$a / [double]$b)
        }
        function ConvertTo-PhpModOperandInt($val) {
            if (Is-PhpRefCell $val) { $val = $val.Value }
            $fromString = Is-PhpStringValue $val
            $num = To-Number $val
            if ($num -is [double]) {
                if ($fromString) {
                    $isNonRep = ([double]::IsNaN($num) -or [double]::IsInfinity($num) -or
                        $num -ge 9223372036854775808.0 -or $num -lt -9223372036854775808.0)
                    if (($isCli -or $PhpDiagnostics) -and ($isNonRep -or [Math]::Truncate($num) -ne $num)) {
                        Write-PhpDiagnostic 8192 ('Implicit conversion from float-string "' + (Get-PhpHostText (To-PhpBytes $val)) + '" to int loses precision')
                    }
                    return (To-PhpInt $num)
                }
                if ([double]::IsNaN($num) -or [double]::IsInfinity($num) -or
                    $num -ge 9223372036854775808.0 -or $num -lt -9223372036854775808.0) {
                    if ($isCli -or $PhpDiagnostics) {
                        Write-PhpDiagnostic 2 ('The float ' + (Format-PhpFloat $num 0) + ' is not representable as an int, cast occurred')
                    }
                } elseif (($isCli -or $PhpDiagnostics) -and [Math]::Truncate($num) -ne $num) {
                    Write-PhpDiagnostic 8192 ('Implicit conversion from float ' + (Format-PhpFloat $num 0) + ' to int loses precision')
                }
                return (To-PhpInt $num)
            }
            return [long]$num
        }
        function Php-Mod($a, $b) {
            $dividend = ConvertTo-PhpModOperandInt $a
            $divisor = ConvertTo-PhpModOperandInt $b
            if ($divisor -eq 0) { Throw-PhpError 'DivisionByZeroError' 'Modulo by zero' 'ALL PHP: Division by zero' }
            if ($divisor -eq -1) { return [long]0 }
            $rem = [long]0
            [void][Math]::DivRem([long]$dividend, [long]$divisor, [ref]$rem)
            return [long]$rem
        }
        function Php-Pow($a, $b) {
            if ($a -is [long] -and $b -is [long] -and $b -ge 0) {
                $result = [System.Decimal]1
                $base = [System.Decimal]$a
                $exp = $b
                $ok = $true
                try {
                    while ($exp -gt 0) {
                        if (($exp -band 1) -eq 1) { $result = $result * $base }
                        $exp = $exp -shr 1
                        if ($exp -gt 0) { $base = $base * $base }
                    }
                } catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw } $ok = $false }
                if ($ok -and $result -ge $phpIntMinDec -and $result -le $phpIntMaxDec) { return [long]$result }
            }
            return [Math]::Pow([double]$a, [double]$b)
        }
        function Php-Shift($a, $b, [bool]$left) {
            $value = ConvertTo-PhpModOperandInt $a
            $count = ConvertTo-PhpModOperandInt $b
            if ($count -lt 0) {
                Throw-PhpError 'ArithmeticError' 'Bit shift by negative number' 'ALL PHP: Bit shift by negative number'
            }
            if ($count -ge 64) {
                if ($left -or $value -ge 0) { return [long]0 }
                return [long]-1
            }
            if ($left) { return [long]($value -shl [int]$count) }
            return [long]($value -shr [int]$count)
        }
        function Compare-PhpNumbers($a, $b) {
            if ($a -is [long] -and $b -is [long]) {
                if ($a -lt $b) { return -1 }
                if ($a -gt $b) { return 1 }
                return 0
            }
            $x = [double]$a
            $y = [double]$b
            if ($x -lt $y) { return -1 }
            if ($x -eq $y) { return 0 }
            return 1
        }
        function Test-PhpNan($value) {
            if (Is-PhpRefCell $value) { $value = $value.Value }
            return ($value -is [double] -and [double]::IsNaN($value))
        }
        # Explicit casts: (int) (float) (string) (bool).
        function Convert-PhpCast($value, [string]$type, [bool]$includeArrayObjectCast = $true) {
            if (Is-PhpRefCell $value) { $value = $value.Value }
            switch ($type) {
                { $_ -in @('int', 'integer') } {
                    if ($null -eq $value) { return [long]0 }
                    if ($value -is [bool]) { if ($value) { return [long]1 }; return [long]0 }
                    if ($value -is [long]) { return $value }
                    if ($value -is [double]) {
                        if (($isCli -or $PhpDiagnostics) -and
                            ([double]::IsNaN($value) -or [double]::IsInfinity($value) -or
                             $value -ge 9223372036854775808.0 -or $value -lt -9223372036854775808.0)) {
                            Write-PhpDiagnostic 2 ('The float ' + (Format-PhpFloat $value 0) + ' is not representable as an int, cast occurred')
                        }
                        return (To-PhpInt $value)
                    }
                    if ((Is-PhpStringValue $value)) {
                        $parsed = ConvertFrom-PhpNumericString $value $true
                        if ($null -eq $parsed) { return [long]0 }
                        if ($parsed -is [double]) {
                            if ($parsed -ge 9223372036854775808.0) { return [long]::MaxValue }
                            if ($parsed -lt -9223372036854775808.0) { return [long]::MinValue }
                        }
                        return (To-PhpInt $parsed)
                    }
                    if (Is-PhpArray $value) { if ($value.Items.Count -gt 0) { return [long]1 }; return [long]0 }
                    if ($null -ne $value -and $value -is [pscustomobject] -and (($value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'resource') -or ($value.PSObject.Properties['IsPhpResource'] -and [bool]$value.IsPhpResource))) {
                        if ($value.PSObject.Properties['ResourceId'] -and $null -ne $value.ResourceId) { return [long]$value.ResourceId }
                        if ($value.PSObject.Properties['Id'] -and $null -ne $value.Id) { return [long]$value.Id }
                        return [long]0
                    }
                    if ((Is-PhpObject $value) -or ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -in @('closure','first_class_callable'))) {
                        if (Test-PhpGmpObject $value) {
                            return [long][AllPhp.GmpRuntime.PhpGmpOps]::ToInt64((Get-PhpGmpBigInt $value))
                        }
                        if (Test-PhpSxeObject $value) {
                            $sxTxt = (Get-PhpSxeState $value).GetDirectText()
                            return (Convert-PhpCast (To-PhpBytes $sxTxt) 'int')
                        }
                        if ((Is-PhpObject $value) -and (Test-PhpNameEqual ([string]$value.Class) 'tidyNode')) {
                            if ($value.PSObject.Properties['PhpTidyNodeData'] -and $null -ne $value.PhpTidyNodeData) {
                                $tNum = ConvertFrom-PhpNumericString (To-PhpBytes ([string]$value.PhpTidyNodeData.Value)) $true
                                if ($null -ne $tNum) { return (To-PhpInt $tNum) }
                            }
                            return [long]0
                        }
                        if ((Is-PhpObject $value) -and $value.Class -in @('CurlHandle','CurlMultiHandle','CurlShareHandle','CurlSharePersistentHandle')) {
                            return [long]$value.Id
                        }
                        if ($isCli -or $PhpDiagnostics) {
                            $castCls = if (Is-PhpObject $value) { Format-PhpClassDisplayName ([string]$value.Class) } else { 'Closure' }
                            Write-PhpDiagnostic 2 ('Object of class ' + $castCls + ' could not be converted to int')
                        }
                        return [long]1
                    }
                    return [long]1
                }
                { $_ -in @('float', 'double') } {
                    if ($null -eq $value) { return [double]0 }
                    if ($value -is [bool]) { if ($value) { return [double]1 }; return [double]0 }
                    if (Is-PhpNum $value) { return [double]$value }
                    if ((Is-PhpStringValue $value)) {
                        $parsed = ConvertFrom-PhpNumericString $value $true
                        if ($null -eq $parsed) { return [double]0 }
                        if ($parsed -eq 0 -and (Get-PhpNumericView $value).TrimStart().StartsWith('-')) {
                            return ([double]0 * -1.0)
                        }
                        return [double]$parsed
                    }
                    if (Is-PhpArray $value) { if ($value.Items.Count -gt 0) { return [double]1 }; return [double]0 }
                    if ($null -ne $value -and $value -is [pscustomobject] -and (($value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'resource') -or ($value.PSObject.Properties['IsPhpResource'] -and [bool]$value.IsPhpResource))) {
                        if ($value.PSObject.Properties['ResourceId'] -and $null -ne $value.ResourceId) { return [double]$value.ResourceId }
                        if ($value.PSObject.Properties['Id'] -and $null -ne $value.Id) { return [double]$value.Id }
                        return [double]0
                    }
                    if ((Is-PhpObject $value) -or ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -in @('closure','first_class_callable'))) {
                        if (Test-PhpGmpObject $value) {
                            return [double][AllPhp.GmpRuntime.PhpGmpOps]::ToDouble((Get-PhpGmpBigInt $value))
                        }
                        if (Test-PhpSxeObject $value) {
                            $sxTxt = (Get-PhpSxeState $value).GetDirectText()
                            return (Convert-PhpCast (To-PhpBytes $sxTxt) 'float')
                        }
                        if ((Is-PhpObject $value) -and (Test-PhpNameEqual ([string]$value.Class) 'tidyNode')) {
                            if ($value.PSObject.Properties['PhpTidyNodeData'] -and $null -ne $value.PhpTidyNodeData) {
                                $tNum = ConvertFrom-PhpNumericString (To-PhpBytes ([string]$value.PhpTidyNodeData.Value)) $true
                                if ($null -ne $tNum) { return [double]$tNum }
                            }
                            return [double]0
                        }
                        if ($isCli -or $PhpDiagnostics) {
                            $castCls = if (Is-PhpObject $value) { Format-PhpClassDisplayName ([string]$value.Class) } else { 'Closure' }
                            Write-PhpDiagnostic 2 ('Object of class ' + $castCls + ' could not be converted to float')
                        }
                        return [double]1
                    }
                    return [double]1
                }
                'void' { return $null }
                { $_ -in @('string', 'binary') } {
                    if (($isCli -or $PhpDiagnostics) -and $value -is [double] -and [double]::IsNaN($value)) {
                        Write-PhpDiagnostic 2 'unexpected NAN value was coerced to string'
                    }
                    return (To-PhpBytes $value)
                }
                'array' {
                    if (($isCli -or $PhpDiagnostics) -and $value -is [double] -and [double]::IsNaN($value)) {
                        Write-PhpDiagnostic 2 'unexpected NAN value was coerced to array'
                    }
                    if ($null -eq $value) { return (New-PhpArray) }
                    if (Is-PhpArray $value) { return (Copy-PhpValue $value) }
                    if (Is-PhpObject $value) {
                        $value = Resolve-PhpRealObject $value
                        $arr = New-PhpArray
                        if ($value.Class -ceq 'SensitiveParameterValue') { return $arr }
                        if ($includeArrayObjectCast -and $state.PreludeLoaded -and (Test-PhpInstanceOf $value.Class 'ArrayObject') -and $value.PSObject.Properties['ArrayData'] -and $null -ne $value.ArrayData) {
                            $aoFlagsCast = if ($value.PSObject.Properties['AoFlags']) { [long]$value.AoFlags } else { [long]0 }
                            if (($aoFlagsCast -band [long]1) -eq 0) {
                                return (Copy-PhpValue $value.ArrayData)
                            }
                        }
                        $castRefCtx = $null
                        $resolveCastPropVal = {
                            param($rawPVal)
                            if (Is-PhpRefCell $rawPVal) {
                                if ($null -eq $castRefCtx) { $castRefCtx = New-PhpReferenceContext @($value) }
                                if ((Get-PhpReferenceOwnerCount $castRefCtx $rawPVal) -le 1) {
                                    return (Copy-PhpValue $rawPVal.Value)
                                }
                            }
                            return $rawPVal
                        }
                        if ($value.Class -eq 'stdClass') {
                            foreach ($pk in $value.Props.Keys) {
                                $pValResolved = & $resolveCastPropVal $value.Props[$pk]
                                $intKey = [long]0
                                if ($pk -cmatch '^(?:0|-?[1-9][0-9]*)$' -and [long]::TryParse($pk, [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$intKey)) {
                                    Set-PhpArrayItem $arr $intKey $pValResolved $false
                                } else {
                                    Set-PhpArrayItem $arr (To-PhpBytes $pk) $pValResolved $false
                                }
                            }
                            return $arr
                        }
                        foreach ($pe in (Get-PhpObjectDumpEntries $value)) {
                            if (-not $pe.Present) { continue }
                            $pValResolved = & $resolveCastPropVal $pe.Value
                            if ($pe.Visibility -ceq 'private') {
                                $mKey = [string][char]0 + $pe.Owner + [char]0 + $pe.Name
                                Set-PhpArrayItem $arr (To-PhpBytes $mKey) $pValResolved $false
                            } elseif ($pe.Visibility -ceq 'protected') {
                                $mKey = [string][char]0 + '*' + [char]0 + $pe.Name
                                Set-PhpArrayItem $arr (To-PhpBytes $mKey) $pValResolved $false
                            } else {
                                $intKey = [long]0
                                if ($pe.Name -cmatch '^(?:0|-?[1-9][0-9]*)$' -and [long]::TryParse($pe.Name, [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$intKey)) {
                                    Set-PhpArrayItem $arr $intKey $pValResolved $false
                                } else {
                                    Set-PhpArrayItem $arr (To-PhpBytes ([string]$pe.Name)) $pValResolved $false
                                }
                            }
                        }
                        return $arr
                    }
                    $sArr = New-PhpArray
                    Set-PhpArrayItem $sArr ([long]0) $value $false
                    return $sArr
                }
                'object' {
                    if (($isCli -or $PhpDiagnostics) -and $value -is [double] -and [double]::IsNaN($value)) {
                        Write-PhpDiagnostic 2 'unexpected NAN value was coerced to object'
                    }
                    if (Is-PhpObject $value) { return $value }
                    $std = New-PhpStdObject
                    if ($null -eq $value) { return $std }
                    if (Is-PhpArray $value) {
                        foreach ($k in $value.Items.Keys) {
                            $std.Props[(Get-PhpKeyHostText $k)] = Copy-PhpValue $value.Items[$k]
                        }
                        return $std
                    }
                    $std.Props['scalar'] = Copy-PhpValue $value
                    return $std
                }
                default {
                    if (($isCli -or $PhpDiagnostics) -and $value -is [double] -and [double]::IsNaN($value)) {
                        Write-PhpDiagnostic 2 'unexpected NAN value was coerced to bool'
                    }
                    return [bool](Is-Truthy $value)
                }
            }
        }
        function Format-PhpVarDump($value, [string]$pad) {
            if (Is-PhpRefCell $value) { $value = $value.Value }
            if ($null -eq $value) { return ($pad + "NULL`n") }
            if ($value -is [bool]) {
                if ($value) { return ($pad + "bool(true)`n") }
                return ($pad + "bool(false)`n")
            }
            if ($value -is [long]) {
                return ($pad + 'int(' + $value.ToString([System.Globalization.CultureInfo]::InvariantCulture) + ")`n")
            }
            if ($value -is [double]) { return ($pad + 'float(' + (Format-PhpFloat $value (Get-PhpSerializePrecision)) + ")`n") }
            if ($value -is [string]) {
                $length = [System.Text.Encoding]::UTF8.GetByteCount($value)
                return ($pad + 'string(' + $length + ') "' + $value + "`"`n")
            }
            if (Is-PhpArray $value) {
                $sb = [System.Text.StringBuilder]::new()
                [void]$sb.Append($pad + 'array(' + $value.Items.Count + ") {`n")
                foreach ($key in @($value.Items.Keys)) {
                    $name = Get-PhpKeyHostText $key
                    if ($key.IsInteger) { [void]$sb.Append($pad + '  [' + $name + "]=>`n") }
                    else { [void]$sb.Append($pad + '  ["' + $name + "`"]=>`n") }
                    [void]$sb.Append((Format-PhpVarDump $value.Items[$key] ($pad + '  ')))
                }
                [void]$sb.Append($pad + "}`n")
                return $sb.ToString()
            }
            if (Is-PhpBytes $value) {
                return (Get-PhpHostText (Format-PhpBytesDump $value $pad))
            }
            if ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -in @('closure','first_class_callable')) {
                return (Get-PhpHostText (Format-PhpBytesDump $value $pad))
            }
            if ($null -ne $value -and $value -is [pscustomobject] -and (($value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'resource') -or ($value.PSObject.Properties['IsPhpResource'] -and [bool]$value.IsPhpResource))) {
                $resId = if ($value.PSObject.Properties['ResourceId'] -and [long]$value.ResourceId -gt 0) { [long]$value.ResourceId } elseif ($value.PSObject.Properties['Id']) { [long]$value.Id } else { [long]0 }
                $resType = if ($value.PSObject.Properties['Class'] -and -not [string]::IsNullOrEmpty([string]$value.Class)) { [string]$value.Class } else { 'Unknown' }
                return ($pad + 'resource(' + $resId + ') of type (' + $resType + ")`n")
            }
            if (Is-PhpObject $value) {
                if ($value.Class -in @('WeakReference','WeakMap') -or ($value.Class -ieq 'Generator' -and $value.PSObject.Properties['GeneratorState'] -and $null -ne $value.GeneratorState)) {
                    return (Get-PhpHostText (Format-PhpBytesDump $value $pad))
                }
                $dispClass = Format-PhpClassDisplayName ([string]$value.Class)
                if ($state.Classes.ContainsKey($value.Class) -and
                    $state.Classes[$value.Class].PSObject.Properties['Enum'] -and
                    $state.Classes[$value.Class].Enum) {
                    return ($pad + 'enum(' + $dispClass + '::' + (To-PhpText $value.Props['name']) + ")`n")
                }
                foreach ($seenObject in $state.DumpStack) {
                    if ([object]::ReferenceEquals($seenObject, $value)) { return ($pad + "*RECURSION*`n") }
                }
                [void]$state.DumpStack.Add($value)
                try {
                    $id = 0
                    if ($value.PSObject.Properties['Id']) { $id = $value.Id }
                    if ($value.PSObject.Properties['LazyState'] -and $null -ne $value.LazyState -and $value.LazyState.Mode -ceq 'proxy' -and [bool]$value.LazyState.Initialized) {
                        $sb = [System.Text.StringBuilder]::new()
                        [void]$sb.Append($pad + 'lazy proxy object(' + $dispClass + ')#' + $id + " (1) {`n")
                        [void]$sb.Append($pad + "  [`"instance`"]=>`n")
                        [void]$sb.Append((Format-PhpVarDump $value.LazyState.RealInstance ($pad + '  ')))
                        [void]$sb.Append($pad + "}`n")
                        return $sb.ToString()
                    }
                    $vdPrefix = 'object('
                    if (Test-PhpIsUninitializedLazy $value) {
                        $vdPrefix = if ($value.LazyState.Mode -ceq 'proxy') { 'lazy proxy object(' } else { 'lazy ghost object(' }
                    }
                    $entries = Get-PhpObjectDumpEntries $value
                    $count = 0
                    foreach ($entry in $entries) { if ($entry.Present) { $count++ } }
                    if ($value.PSObject.Properties['UnsettingPropCount'] -and [int]$value.UnsettingPropCount -gt 0) { $count += [int]$value.UnsettingPropCount }
                    $sb = [System.Text.StringBuilder]::new()
                    [void]$sb.Append($pad + $vdPrefix + $dispClass + ')#' + $id + ' (' + $count + ") {`n")
                    foreach ($entry in $entries) {
                        $propDumpKey = if ($entry.Suffix -ceq '') { To-PhpKey (To-PhpBytes ([string]$entry.Name)) } else { $null }
                        if ($null -ne $propDumpKey -and $propDumpKey.IsInteger) {
                            [void]$sb.Append($pad + '  [' + $propDumpKey.IntegerValue + "]=>`n")
                        } else {
                            [void]$sb.Append($pad + '  ["' + $entry.Name + '"' + $entry.Suffix + "]=>`n")
                        }
                        if ($entry.Present) { [void]$sb.Append((Format-PhpVarDump $entry.Value ($pad + '  '))) }
                        else { [void]$sb.Append($pad + '  uninitialized(' + $entry.TypeName + ")`n") }
                    }
                    [void]$sb.Append($pad + "}`n")
                    return $sb.ToString()
                } finally { $state.DumpStack.RemoveAt($state.DumpStack.Count - 1) }
            }
            throw 'ALL PHP: var_dump() of this value type is not implemented'
        }
        function To-PhpText($value) {
            # Explicit legacy host-text boundary. Raw PHP operations use bytes.
            # Never decode invalid data with replacement or implicit ToString().
            return (Get-PhpHostText (To-PhpBytes $value))
        }
        function Test-PhpCanConvertToNumber($value) {
            if (Is-PhpRefCell $value) { $value = $value.Value }
            if ($null -eq $value -or $value -is [bool] -or $value -is [long] -or $value -is [double]) { return $true }
            if (Test-PhpSxeObject $value) { return $true }
            if (Is-PhpStringValue $value) {
                if ($null -ne (ConvertFrom-PhpNumericString $value $false)) { return $true }
                if (($isCli -or $PhpDiagnostics) -and $null -ne (ConvertFrom-PhpNumericString $value $true)) { return $true }
                return $false
            }
            return $false
        }
        function Resolve-PhpBcMathOperandTextForOp($val, [string]$op, $leftOrig, $rightOrig, [bool]$isLeft) {
            if (Is-PhpRefCell $val) { $val = $val.Value }
            if (Test-PhpBcMathNumber $val) { return (Get-PhpBcMathObjectText $val) }
            if ($val -is [long] -or $val -is [int]) {
                return ([long]$val).ToString([Globalization.CultureInfo]::InvariantCulture)
            }
            if ($val -is [double]) {
                if ([double]::IsNaN($val) -or [double]::IsInfinity($val) -or $val -ge 9223372036854775808.0 -or $val -lt -9223372036854775808.0) {
                    Throw-PhpError 'TypeError' ('Unsupported operand types: ' + (Get-PhpBuiltinTypeName $leftOrig) + ' ' + $op + ' ' + (Get-PhpBuiltinTypeName $rightOrig)) 'ALL PHP: Unsupported numeric operand'
                }
                if (($isCli -or $PhpDiagnostics) -and -not $state.ParsingInternalPrelude -and [Math]::Truncate($val) -ne $val) {
                    Write-PhpDiagnostic 8192 ('Implicit conversion from float ' + (Format-PhpFloat $val 0) + ' to int loses precision')
                }
                return ([long][Math]::Truncate($val)).ToString([Globalization.CultureInfo]::InvariantCulture)
            }
            if (Is-PhpStringValue $val) {
                $txt = Get-PhpHostText $val
                $parsed = [AllPhp.BcMathRuntime.PhpBcMathOps]::ParseNumber($txt)
                if (-not $parsed.IsValid) {
                    $sideName = if ($isLeft) { 'Left' } else { 'Right' }
                    Throw-PhpError 'ValueError' ($sideName + ' string operand cannot be converted to BcMath\Number')
                }
                return $txt
            }
            Throw-PhpError 'TypeError' ('Unsupported operand types: ' + (Get-PhpBuiltinTypeName $leftOrig) + ' ' + $op + ' ' + (Get-PhpBuiltinTypeName $rightOrig)) 'ALL PHP: Unsupported numeric operand'
        }
        function Invoke-PhpBcMathBinaryOp($a, $b, [string]$op) {
            if (Is-PhpRefCell $a) { $a = $a.Value }
            if (Is-PhpRefCell $b) { $b = $b.Value }
            $sa = Resolve-PhpBcMathOperandTextForOp $a $op $a $b $true
            $sb = Resolve-PhpBcMathOperandTextForOp $b $op $a $b $false
            $bcRes = switch ($op) {
                '+'  { [AllPhp.BcMathRuntime.PhpBcMathOps]::Add($sa, $sb, $false, 0, 'BcMath\Number::add', 'num', 'num', $null, $null) }
                '-'  { [AllPhp.BcMathRuntime.PhpBcMathOps]::Sub($sa, $sb, $false, 0, 'BcMath\Number::sub', 'num', 'num', $null, $null) }
                '*'  { [AllPhp.BcMathRuntime.PhpBcMathOps]::Mul($sa, $sb, $false, 0, 'BcMath\Number::mul', 'num', 'num', $null, $null) }
                '/'  { [AllPhp.BcMathRuntime.PhpBcMathOps]::Div($sa, $sb, $false, 0, $true, 'BcMath\Number::div', 'num', 'num', $null, $null) }
                '%'  { [AllPhp.BcMathRuntime.PhpBcMathOps]::Mod($sa, $sb, $false, 0, $true, 'BcMath\Number::mod', 'num', 'num', $null, $null) }
                '**' { [AllPhp.BcMathRuntime.PhpBcMathOps]::Pow($sa, $sb, $false, 0, $true, $true, 'BcMath\Number::pow', 'exponent', 'exponent', $null, $null) }
            }
            return (Complete-PhpBcMathResult $bcRes $true)
        }
        function Invoke-PhpBcMathUnaryOp($v, [string]$op) {
            if (Is-PhpRefCell $v) { $v = $v.Value }
            $sv = Get-PhpBcMathObjectText $v
            if ($op -ceq '-') {
                $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Negate($sv)
                return (Complete-PhpBcMathResult $bcRes $true)
            }
            $scaleV = if ($v.Props.ContainsKey('scale')) { [long]$v.Props['scale'] } else { [long]0 }
            return (New-PhpBcMathNumberObject $sv $scaleV)
        }
        function Invoke-PhpBcMathCompare($a, $b) {
            if (Is-PhpRefCell $a) { $a = $a.Value }
            if (Is-PhpRefCell $b) { $b = $b.Value }
            $aIsBc = Test-PhpBcMathNumber $a
            $bIsBc = Test-PhpBcMathNumber $b
            if ($aIsBc -and $bIsBc) {
                $sa = Get-PhpBcMathObjectText $a
                $sb = Get-PhpBcMathObjectText $b
                $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Comp($sa, $sb, $false, 0, 'BcMath\Number::compare', 'num', 'num', $null)
                return [int]$bcRes.Compare
            }
            $bcObj = if ($aIsBc) { $a } else { $b }
            $other = if ($aIsBc) { $b } else { $a }
            if ($null -eq $other -or ($other -is [bool])) {
                $tBc = if (Is-Truthy $bcObj) { 1 } else { 0 }
                $tOt = if (Is-Truthy $other) { 1 } else { 0 }
                return $(if ($aIsBc) { $tBc.CompareTo($tOt) } else { $tOt.CompareTo($tBc) })
            }
            $sBc = Get-PhpBcMathObjectText $bcObj
            $sOt = $null
            if ($other -is [long] -or $other -is [int]) {
                $sOt = ([long]$other).ToString([Globalization.CultureInfo]::InvariantCulture)
            } elseif ($other -is [double]) {
                if ([double]::IsNaN($other) -or [double]::IsInfinity($other) -or $other -ge 9223372036854775808.0 -or $other -lt -9223372036854775808.0) {
                    return [int]::MaxValue
                }
                if (($isCli -or $PhpDiagnostics) -and -not $state.ParsingInternalPrelude -and [Math]::Truncate($other) -ne $other) {
                    Write-PhpDiagnostic 8192 ('Implicit conversion from float ' + (Format-PhpFloat $other 0) + ' to int loses precision')
                }
                $sOt = ([long][Math]::Truncate($other)).ToString([Globalization.CultureInfo]::InvariantCulture)
            } elseif (Is-PhpStringValue $other) {
                $cand = Get-PhpHostText $other
                $pCand = [AllPhp.BcMathRuntime.PhpBcMathOps]::ParseNumber($cand)
                if (-not $pCand.IsValid) { return [int]::MaxValue }
                $sOt = $cand
            } else {
                return [int]::MaxValue
            }
            $bcCmp = [AllPhp.BcMathRuntime.PhpBcMathOps]::Comp($sBc, $sOt, $false, 0, 'BcMath\Number::compare', 'num', 'num', $null)
            $cVal = [int]$bcCmp.Compare
            return $(if ($aIsBc) { $cVal } else { -$cVal })
        }
        function Resolve-PhpGmpOpBigInt($val, [string]$op) {
            if (Is-PhpRefCell $val) { $val = $val.Value }
            if (Test-PhpGmpObject $val) { return (Get-PhpGmpBigInt $val) }
            if ($val -is [long] -or $val -is [int]) {
                return [System.Numerics.BigInteger]::new([long]$val)
            }
            if ($val -is [bool]) {
                return $(if ($val) { [System.Numerics.BigInteger]::One } else { [System.Numerics.BigInteger]::Zero })
            }
            if ($val -is [double]) {
                if ([double]::IsNaN($val) -or [double]::IsInfinity($val) -or $val -ge 9223372036854775808.0 -or $val -lt -9223372036854775808.0) {
                    Throw-PhpError 'TypeError' 'Number must be of type GMP|string|int, float given'
                }
                if (($isCli -or $PhpDiagnostics) -and -not $state.ParsingInternalPrelude -and $op -cnotin @('**','<<','>>') -and [Math]::Truncate($val) -ne $val) {
                    Write-PhpDiagnostic 8192 ('Implicit conversion from float ' + (Format-PhpFloat $val 0) + ' to int loses precision')
                }
                return [System.Numerics.BigInteger]::new([long][Math]::Truncate($val))
            }
            if (Is-PhpStringValue $val) {
                $txt = Get-PhpHostText $val
                [System.Numerics.BigInteger]$parsedBi = [System.Numerics.BigInteger]::Zero
                if (-not [AllPhp.GmpRuntime.PhpGmpOps]::TryParseString($txt, 0, [ref]$parsedBi)) {
                    Throw-PhpError 'ValueError' 'Number is not an integer string'
                }
                return $parsedBi
            }
            $tName = if ($null -eq $val) { 'null' } else { Get-PhpBuiltinTypeName $val }
            Throw-PhpError 'TypeError' ('Number must be of type GMP|string|int, ' + $tName + ' given')
        }
        function Invoke-PhpGmpBinaryOp($a, $b, [string]$op) {
            if (Is-PhpRefCell $a) { $a = $a.Value }
            if (Is-PhpRefCell $b) { $b = $b.Value }
            if ($op -cnotin @('+','-','*','/','%','&','|','^')) {
                $aOk = (Test-PhpGmpObject $a) -or ($a -is [long]) -or ($a -is [int]) -or ($a -is [bool]) -or ($a -is [double]) -or (Is-PhpStringValue $a)
                $bOk = (Test-PhpGmpObject $b) -or ($b -is [long]) -or ($b -is [int]) -or ($b -is [bool]) -or ($b -is [double]) -or (Is-PhpStringValue $b)
                if (-not $aOk -or -not $bOk) {
                    Throw-PhpError 'TypeError' ('Unsupported operand types: ' + (Get-PhpBuiltinTypeName $a) + ' ' + $op + ' ' + (Get-PhpBuiltinTypeName $b))
                }
            }
            $ba = Resolve-PhpGmpOpBigInt $a $op
            $bb = Resolve-PhpGmpOpBigInt $b $op
            $resBi = switch ($op) {
                '+' { [AllPhp.GmpRuntime.PhpGmpOps]::Add($ba, $bb) }
                '-' { [AllPhp.GmpRuntime.PhpGmpOps]::Sub($ba, $bb) }
                '*' { [AllPhp.GmpRuntime.PhpGmpOps]::Mul($ba, $bb) }
                '/' {
                    $qr = [AllPhp.GmpRuntime.PhpGmpOps]::DivQR($ba, $bb, 0, '')
                    if (-not $qr.Success) { Throw-PhpError $qr.ErrorType $qr.ErrorMessage }
                    $qr.IntResult
                }
                '%' {
                    $mr = [AllPhp.GmpRuntime.PhpGmpOps]::Mod($ba, $bb, 'Modulo by zero')
                    if (-not $mr.Success) { Throw-PhpError $mr.ErrorType $mr.ErrorMessage }
                    $mr.IntResult
                }
                '**' {
                    if ($bb.Sign -lt 0) { Throw-PhpError 'ValueError' 'Exponent must be greater than or equal to 0' }
                    if ($bb -gt [System.Numerics.BigInteger]::new([int]::MaxValue)) { Throw-PhpError 'ValueError' 'Exponent is too large' }
                    [AllPhp.GmpRuntime.PhpGmpOps]::Pow($ba, [int]$bb)
                }
                '&' { [AllPhp.GmpRuntime.PhpGmpOps]::BitwiseAnd($ba, $bb) }
                '|' { [AllPhp.GmpRuntime.PhpGmpOps]::BitwiseOr($ba, $bb) }
                '^' { [AllPhp.GmpRuntime.PhpGmpOps]::BitwiseXor($ba, $bb) }
                '<<' {
                    if ($bb.Sign -lt 0) { Throw-PhpError 'ValueError' 'Shift must be greater than or equal to 0' }
                    if ($bb -gt [System.Numerics.BigInteger]::new([int]::MaxValue)) { Throw-PhpError 'ValueError' 'Shift is too large' }
                    [AllPhp.GmpRuntime.PhpGmpOps]::ShiftLeft($ba, [int]$bb)
                }
                '>>' {
                    if ($bb.Sign -lt 0) { Throw-PhpError 'ValueError' 'Shift must be greater than or equal to 0' }
                    if ($bb -gt [System.Numerics.BigInteger]::new([int]::MaxValue)) {
                        if ($ba.Sign -lt 0) { [System.Numerics.BigInteger]::MinusOne } else { [System.Numerics.BigInteger]::Zero }
                    } else {
                        [AllPhp.GmpRuntime.PhpGmpOps]::ShiftRight($ba, [int]$bb)
                    }
                }
            }
            return (New-PhpGmpObject $resBi)
        }
        function Invoke-PhpGmpUnaryOp($v, [string]$op) {
            if (Is-PhpRefCell $v) { $v = $v.Value }
            $bv = Get-PhpGmpBigInt $v
            switch ($op) {
                '+' { return (New-PhpGmpObject $bv) }
                '-' { return (New-PhpGmpObject ([AllPhp.GmpRuntime.PhpGmpOps]::Neg($bv))) }
                '~' { return (New-PhpGmpObject ([AllPhp.GmpRuntime.PhpGmpOps]::BitwiseNot($bv))) }
            }
            return (New-PhpGmpObject $bv)
        }
        function Invoke-PhpGmpCompare($a, $b) {
            if (Is-PhpRefCell $a) { $a = $a.Value }
            if (Is-PhpRefCell $b) { $b = $b.Value }
            $aIsGmp = Test-PhpGmpObject $a
            $bIsGmp = Test-PhpGmpObject $b
            if ($aIsGmp -and $bIsGmp) {
                return [int][AllPhp.GmpRuntime.PhpGmpOps]::Cmp((Get-PhpGmpBigInt $a), (Get-PhpGmpBigInt $b))
            }
            $gmpObj = if ($aIsGmp) { $a } else { $b }
            $other = if ($aIsGmp) { $b } else { $a }
            if ($null -eq $other -or ($other -is [bool])) {
                $tGmp = if (Is-Truthy $gmpObj) { 1 } else { 0 }
                $tOt = if (Is-Truthy $other) { 1 } else { 0 }
                return $(if ($aIsGmp) { $tGmp.CompareTo($tOt) } else { $tOt.CompareTo($tGmp) })
            }
            $bg = Get-PhpGmpBigInt $gmpObj
            $bo = Resolve-PhpGmpOpBigInt $other '<=>'
            $cVal = [int][AllPhp.GmpRuntime.PhpGmpOps]::Cmp($bg, $bo)
            return $(if ($aIsGmp) { $cVal } else { -$cVal })
        }
        function Assert-PhpBinaryNumericOperands($left, $right, [string]$op) {
            if (Is-PhpRefCell $left) { $left = $left.Value }
            if (Is-PhpRefCell $right) { $right = $right.Value }
            if (($isCli -or $PhpDiagnostics) -and (-not (Test-PhpCanConvertToNumber $left) -or -not (Test-PhpCanConvertToNumber $right))) {
                Throw-PhpError 'TypeError' ('Unsupported operand types: ' + (Get-PhpBuiltinTypeName $left) + ' ' + $op + ' ' + (Get-PhpBuiltinTypeName $right)) 'ALL PHP: Unsupported numeric operand'
            }
        }
        function Convert-PhpBinaryNumericOperands($left, $right, [string]$op) {
            if (Is-PhpRefCell $left) { $left = $left.Value }
            if (Is-PhpRefCell $right) { $right = $right.Value }
            if (($isCli -or $PhpDiagnostics) -and (-not (Test-PhpCanConvertToNumber $left) -or -not (Test-PhpCanConvertToNumber $right))) {
                Throw-PhpError 'TypeError' ('Unsupported operand types: ' + (Get-PhpBuiltinTypeName $left) + ' ' + $op + ' ' + (Get-PhpBuiltinTypeName $right)) 'ALL PHP: Unsupported numeric operand'
            }
            return ,@((To-Number $left), (To-Number $right))
        }
        function Convert-PhpUnaryNumericOperand($value, [string]$op) {
            if (Is-PhpRefCell $value) { $value = $value.Value }
            if (($isCli -or $PhpDiagnostics) -and -not (Test-PhpCanConvertToNumber $value)) {
                if ($op -in @('+','-')) {
                    Throw-PhpError 'TypeError' ('Unsupported operand types: ' + (Get-PhpBuiltinTypeName $value) + ' * int') 'ALL PHP: Unsupported numeric operand'
                }
                Throw-PhpError 'TypeError' ('Cannot perform bitwise not on ' + (Get-PhpBuiltinTypeName $value)) 'ALL PHP: Unsupported numeric operand'
            }
            return (To-Number $value)
        }
        function Step-PhpIncrementDecrement($value, [string]$op) {
            if (Is-PhpRefCell $value) { $value = $value.Value }
            if (Test-PhpBcMathNumber $value) {
                if ($op -ceq '++') { return (Invoke-PhpBcMathBinaryOp $value ([long]1) '+') }
                return (Invoke-PhpBcMathBinaryOp $value ([long]1) '-')
            }
            if (Test-PhpGmpObject $value) {
                if ($op -ceq '++') { return (Invoke-PhpGmpBinaryOp $value ([long]1) '+') }
                return (Invoke-PhpGmpBinaryOp $value ([long]1) '-')
            }
            if ($value -is [long]) {
                if ($op -ceq '++') { return (Php-Add $value ([long]1)) }
                return (Php-Sub $value ([long]1))
            }
            if ($value -is [double]) {
                if ($op -ceq '++') { return [double]($value + 1.0) }
                return [double]($value - 1.0)
            }
            if ($null -eq $value) {
                if ($op -ceq '++') { return [long]1 }
                Write-PhpDiagnostic 2 'Decrement on type null has no effect, this will change in the next major version of PHP'
                return $null
            }
            if ($value -is [bool]) {
                $act = if ($op -ceq '++') { 'Increment' } else { 'Decrement' }
                Write-PhpDiagnostic 2 ($act + ' on type bool has no effect, this will change in the next major version of PHP')
                return $value
            }
            if (Is-PhpStringValue $value) {
                $parsed = ConvertFrom-PhpNumericString $value $false
                if ($null -ne $parsed) {
                    if ($op -ceq '++') { return (Php-Add $parsed ([long]1)) }
                    return (Php-Sub $parsed ([long]1))
                }
                $bytesObj = To-PhpBytes $value
                if ($op -ceq '--') {
                    if ($bytesObj.Length -eq 0) {
                        Write-PhpDiagnostic 8192 'Decrement on empty string is deprecated as non-numeric'
                        return [long]-1
                    }
                    Write-PhpDiagnostic 8192 'Decrement on non-numeric string has no effect and is deprecated'
                    return $bytesObj
                }
                Write-PhpDiagnostic 8192 'Increment on non-numeric string is deprecated, use str_increment() instead'
                $raw = $bytesObj.ToArray()
                if ($raw.Length -eq 0) { return (To-PhpBytes '1') }
                $lastB = [int]$raw[$raw.Length - 1]
                $lastIsAlnum = (($lastB -ge 48 -and $lastB -le 57) -or ($lastB -ge 65 -and $lastB -le 90) -or ($lastB -ge 97 -and $lastB -le 122))
                if (-not $lastIsAlnum) { return [AllPhp.ByteValues.PhpBytes]::FromBytes($raw) }
                $out = [byte[]]$raw.Clone()
                $carry = $true
                $carryByte = [byte]0
                for ($idx = $out.Length - 1; $idx -ge 0 -and $carry; $idx--) {
                    $b = [int]$out[$idx]
                    if ($b -ge 48 -and $b -le 56) { $out[$idx] = [byte]($b + 1); $carry = $false }
                    elseif ($b -eq 57) { $out[$idx] = [byte]48; $carryByte = [byte]49 }
                    elseif ($b -ge 97 -and $b -le 121) { $out[$idx] = [byte]($b + 1); $carry = $false }
                    elseif ($b -eq 122) { $out[$idx] = [byte]97; $carryByte = [byte]97 }
                    elseif ($b -ge 65 -and $b -le 89) { $out[$idx] = [byte]($b + 1); $carry = $false }
                    elseif ($b -eq 90) { $out[$idx] = [byte]65; $carryByte = [byte]65 }
                    else { $carry = $false }
                }
                if ($carry) {
                    $prepended = [byte[]]::new($out.Length + 1)
                    $prepended[0] = $carryByte
                    [Array]::Copy($out, 0, $prepended, 1, $out.Length)
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($prepended)
                }
                return [AllPhp.ByteValues.PhpBytes]::FromBytes($out)
            }
            $typeLabel = if ($value -is [pscustomobject] -and (($value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'resource') -or ($value.PSObject.Properties['IsPhpResource'] -and [bool]$value.IsPhpResource))) { 'resource' } else { Get-PhpBuiltinTypeName $value }
            $opVerb = if ($op -ceq '++') { 'increment' } else { 'decrement' }
            Throw-PhpError 'TypeError' ('Cannot ' + $opVerb + ' ' + $typeLabel) 'ALL PHP: Unsupported numeric operand'
        }
        function To-Number($value) {
            if (Is-PhpRefCell $value) { $value=$value.Value }
            if ($value -is [long] -or $value -is [double]) { return $value }
            if ($null -eq $value) { return [long]0 }
            if ($value -is [bool]) {
                if ($value) { return [long]1 }
                return [long]0
            }
            if (Test-PhpSxeObject $value) {
                $sxSt = Get-PhpSxeState $value
                $sxTxt = if ($null -ne $sxSt) { [string]$sxSt.GetDirectText() } else { '' }
                $sxBytes = To-PhpBytes $sxTxt
                $parsed = ConvertFrom-PhpNumericString $sxBytes $false
                if ($null -ne $parsed) { return $parsed }
                $leading = ConvertFrom-PhpNumericString $sxBytes $true
                if ($null -ne $leading) {
                    if ($isCli -or $PhpDiagnostics) { Write-PhpDiagnostic 2 'A non-numeric value encountered' }
                    return $leading
                }
                return [long]0
            }
            if ((Is-PhpStringValue $value)) {
                $parsed = ConvertFrom-PhpNumericString $value $false
                if ($null -ne $parsed) { return $parsed }
                if ($isCli -or $PhpDiagnostics) {
                    $leading = ConvertFrom-PhpNumericString $value $true
                    if ($null -ne $leading) {
                        Write-PhpDiagnostic 2 'A non-numeric value encountered'
                        return $leading
                    }
                    Throw-PhpError 'TypeError' 'Unsupported operand types: string' 'ALL PHP: Unsupported numeric operand'
                }
            } elseif ($isCli -or $PhpDiagnostics) {
                if (Is-PhpArray $value) { Throw-PhpError 'TypeError' 'Unsupported operand types: array' 'ALL PHP: Unsupported numeric operand' }
                if (Is-PhpObject $value) { Throw-PhpError 'TypeError' ('Unsupported operand types: ' + $value.Class) 'ALL PHP: Unsupported numeric operand' }
            }
            throw 'ALL PHP: Unsupported numeric operand'
        }
        function Is-Truthy($value) {
            if (Is-PhpRefCell $value) { $value=$value.Value }
            if ($null -eq $value) { return $false }
            if ($value -is [bool]) { return $value }
            if ($value -is [long] -or $value -is [double]) { return ($value -ne 0) }
            if (Is-PhpStringValue $value) { return (To-PhpBytes $value).Truthy }
            if (Is-PhpArray $value) { return ($value.Items.Count -gt 0) }
            if (Test-PhpBcMathNumber $value) {
                return (-not [AllPhp.BcMathRuntime.PhpBcMathOps]::IsZeroString((Get-PhpBcMathObjectText $value)))
            }
            if (Test-PhpGmpObject $value) {
                return (-not (Get-PhpGmpBigInt $value).IsZero)
            }
            if (Test-PhpSxeObject $value) {
                $sxT = Get-PhpSxeState $value
                if ($null -eq $sxT) { return $false }
                return [bool]$sxT.IsTruthy()
            }
            return $true
        }
        function To-PhpKey($value, [bool]$ForUnset=$false, [string]$ContainerType='array', [bool]$SuppressDiag=$false) {
            if ($value -is [AllPhp.ByteValues.PhpKey]) { return $value }
            if (Is-PhpRefCell $value) { $value=$value.Value }
            if ($value -is [bool]) {
                if ($value) { return (New-PhpIntegerKey 1) }
                return (New-PhpIntegerKey 0)
            }
            if ($null -eq $value) {
                if (-not $ForUnset -and $isCli -and $state.QuietDepth -eq 0 -and -not $state.ParsingInternalPrelude) {
                    Write-PhpDiagnostic 8192 'Using null as an array offset is deprecated, use an empty string instead'
                }
                return [AllPhp.ByteValues.PhpKey]::FromString([AllPhp.ByteValues.PhpBytes]::Empty)
            }
            if ($value -is [long] -or $value -is [int]) { return (New-PhpIntegerKey ([long]$value)) }
            if ($value -is [double]) {
                if ([double]::IsNaN($value) -or [double]::IsInfinity($value) -or
                    $value -ge 9223372036854775808.0 -or $value -lt -9223372036854775808.0) {
                    if (($isCli -or $PhpDiagnostics) -and -not $state.ParsingInternalPrelude -and -not $SuppressDiag) {
                        Write-PhpDiagnostic 2 ('The float ' + (Format-PhpFloat $value 0) + ' is not representable as an int, cast occurred')
                    }
                } elseif (($isCli -or $PhpDiagnostics) -and -not $state.ParsingInternalPrelude -and -not $SuppressDiag -and
                    [Math]::Truncate($value) -ne $value) {
                    Write-PhpDiagnostic 8192 ('Implicit conversion from float ' + (Format-PhpFloat $value 0) + ' to int loses precision')
                }
                return (New-PhpIntegerKey (To-PhpInt $value))
            }
            if (Is-PhpStringValue $value) { return [AllPhp.ByteValues.PhpKey]::FromString((To-PhpBytes $value)) }
            if ($null -ne $value -and $value -is [pscustomobject] -and (($value.PSObject.Properties['IsPhpResource'] -and [bool]$value.IsPhpResource) -or ($value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'resource'))) {
                $rid = if ($value.PSObject.Properties['ResourceId']) { [long]$value.ResourceId } else { [long]$value.Id }
                if ($state.QuietDepth -eq 0) {
                    Write-PhpDiagnostic 2 ('Resource ID#' + $rid + ' used as offset, casting to integer (' + $rid + ')')
                }
                return (New-PhpIntegerKey $rid)
            }
            if ($ForUnset) {
                Throw-PhpError 'TypeError' ('Cannot unset offset of type ' + (Get-PhpBuiltinTypeName $value) + ' on ' + $ContainerType) 'ALL PHP: Unsupported array key type'
            }
            Throw-PhpError 'TypeError' ('Cannot access offset of type ' + (Get-PhpBuiltinTypeName $value) + ' on ' + $ContainerType) 'ALL PHP: Unsupported array key type'
        }
        function Set-PhpArrayItem($array, $key, $value, [bool]$append) {
            if (-not (Is-PhpArray $array)) {
                if (Is-PhpObject $array) {
                    Throw-PhpError 'Error' ('Cannot use object of type ' + $array.Class + ' as array') 'ALL PHP: Index assignment requires array'
                }
                Throw-PhpError 'Error' 'Cannot use a scalar value as an array' 'ALL PHP: Index assignment requires array'
            }
            $copiedIncoming = $false
            if (Is-PhpArray $value) {
                $value = Copy-PhpValue $value
                $copiedIncoming = $true
            }
            Separate-PhpReferenceBacking $array
            if(Is-PhpRefCell $value){$array.ReferenceCellsKnownAbsent=$false}
            if ($append) {
                $keyString = Allocate-PhpAppendKey $array
            } else {
                $prevKeyEvalTarget = if ($state.ContainsKey('KeyEvalTargetArray')) { $state['KeyEvalTargetArray'] } else { $null }
                $prevKeyEvalCaptured = if ($state.ContainsKey('KeyEvalTargetCaptured')) { [bool]$state['KeyEvalTargetCaptured'] } else { $false }
                $capturedDuringKeyEval = $false
                $state['KeyEvalTargetArray'] = $array
                $state['KeyEvalTargetCaptured'] = $false
                try {
                    $keyString = To-PhpKey $key
                } finally {
                    $capturedDuringKeyEval = [bool]$state['KeyEvalTargetCaptured']
                    $state['KeyEvalTargetArray'] = $prevKeyEvalTarget
                    $state['KeyEvalTargetCaptured'] = $prevKeyEvalCaptured
                }
                if ($capturedDuringKeyEval) { return }
                if ($keyString.IsInteger) {
                    $intKey = [long]$keyString.IntegerValue
                    Update-PhpNextIndex $array $intKey
                }
            }
            if ($array.Items.Contains($keyString) -and
                (Is-PhpRefCell $array.Items[$keyString])) {
                Set-PhpRefCellValue $array.Items[$keyString] $value
            } else {
                $array.Items[$keyString] = if ($copiedIncoming) { $value } else { Copy-PhpValue $value }
            }
            if ((Is-PhpRefCell $value) -or ($value -is [pscustomobject] -and $value.PhpType -in @('array','object','closure','first_class_callable'))) {
                Register-PhpTrackedArray $array
            }
            Add-PhpTraversalEntry $array $keyString
        }
        function ConvertTo-PhpStringOffset($key) {
            if (Is-PhpRefCell $key) { $key=$key.Value }
            if ($key -is [long]) { return $key }
            if (Is-PhpStringValue $key) {
                $number=ConvertFrom-PhpNumericString $key $true
                # PHP permits integer syntax and integer-leading malformed
                # strings, but not floating syntax or integer overflow strings.
                if ($number -is [long]) {
                    $whole=ConvertFrom-PhpNumericString $key $false
                    if ($null -eq $whole -and $state.QuietDepth -eq 0) {
                        $builder=[AllPhp.ByteValues.PhpByteBuilder]::new()
                        $builder.AppendUtf8('Illegal string offset "')
                        $builder.Append((To-PhpBytes $key));$builder.AppendUtf8('"')
                        Write-PhpDiagnostic 2 ($builder.ToPhpBytes())
                    }
                    return $number
                }
                Throw-PhpError 'TypeError' 'Cannot access offset of type string on string'
            }
            if ($null -eq $key -or $key -is [bool] -or $key -is [double]) {
                if ($state.QuietDepth -eq 0) { Write-PhpDiagnostic 2 'String offset cast occurred' }
                return (To-PhpInt $key)
            }
            $type=if(Is-PhpArray $key){'array'}elseif(Is-PhpObject $key){$key.Class}else{'resource'}
            Throw-PhpError 'TypeError' ('Cannot access offset of type '+$type+' on string')
        }
        function Read-PhpStringOffset($value, $key) {
            $result=(To-PhpBytes $value).ReadOffset((ConvertTo-PhpStringOffset $key))
            if ($result.WarningLevel -gt 0 -and $state.QuietDepth -eq 0) {
                Write-PhpDiagnostic $result.WarningLevel $result.Message
            }
            return $result.Value
        }
        function Get-PhpArrayItem($array, $key) {
            if (Is-PhpStringValue $array) { return (Read-PhpStringOffset $array $key) }
            if (Is-PhpObject $array) {
                if (Test-PhpSxeObject $array) {
                    return (Get-PhpSxeIndexValue $array $key)
                }
                if ($state.PreludeLoaded -and (Test-PhpInstanceOf $array.Class 'ArrayAccess')) {
                    return (Invoke-PhpMethod $array 'offsetGet' @($key))
                }
                Throw-PhpError 'Error' ('Cannot use object of type ' + $array.Class + ' as array') 'ALL PHP: Indexing requires array'
            }
            if (-not (Is-PhpArray $array)) {
                if ($isCli -or $PhpDiagnostics) {
                    if ($state.QuietDepth -eq 0) {
                        $tName = if ($null -eq $array) { 'null' } elseif ($array -is [bool]) { if ($array) { 'true' } else { 'false' } } elseif ($array -is [long]) { 'int' } elseif ($array -is [double]) { 'float' } elseif ($array -is [pscustomobject] -and $array.PSObject.Properties['IsPhpResource'] -and [bool]$array.IsPhpResource) { 'resource' } else { 'unknown' }
                        Write-PhpDiagnostic 2 ('Trying to access array offset on ' + $tName)
                    }
                    return $null
                }
                throw 'ALL PHP: Indexing requires array'
            }
            $keyString = To-PhpKey $key
            if (-not $array.Items.Contains($keyString)) {
                if($state.QuietDepth-gt0){return $null}
                if (($PhpDiagnostics -or $isCli) -and $state.QuietDepth -eq 0) {
                    $keyDiagnostic=[AllPhp.ByteValues.PhpByteBuilder]::new()
                    $keyDiagnostic.AppendUtf8('Undefined array key ')
                    if($keyString.IsInteger){$keyDiagnostic.AppendUtf8((Get-PhpKeyHostText $keyString))}
                    else{
                        $displayKey=$keyString.BytesValue
                        $nul=Find-PhpBytes $displayKey ([AllPhp.ByteValues.PhpBytes]::FromBytes([byte[]]@(0))) 0
                        if($nul-ge0){$displayKey=$displayKey.Slice(0,$nul)}
                        $keyDiagnostic.AppendUtf8('"');$keyDiagnostic.Append($displayKey);$keyDiagnostic.AppendUtf8('"')
                    }
                    Write-PhpDiagnostic 2 ($keyDiagnostic.ToPhpBytes())
                    return $null
                }
                $legacyKey = if ($keyString.IsInteger) { 'i:' + (Get-PhpKeyHostText $keyString) } else { 's:' + (Get-PhpKeyHostText $keyString) }
                throw "ALL PHP: Undefined array key '$legacyKey'"
            }
            $value = $array.Items[$keyString]
            if (Is-PhpRefCell $value) { return $value.Value }
            return $value
        }
        function Compare-PhpArrays($a, $b, [bool]$strict, [int]$depth = 0, $activeA = $null, $activeB = $null) {
            if ([object]::ReferenceEquals($a.ReferenceBacking, $b.ReferenceBacking)) { return $true }
            if ($null -eq $activeA) { $activeA = [System.Collections.Generic.List[object]]::new() }
            if ($null -eq $activeB) { $activeB = [System.Collections.Generic.List[object]]::new() }
            foreach ($aaItem in $activeA) {
                if ([object]::ReferenceEquals($aaItem, $a.ReferenceBacking)) {
                    if ($isCli -or $PhpDiagnostics) { Throw-PhpError 'Error' 'Nesting level too deep - recursive dependency?' 'ALL PHP: Array comparison recursion depth exceeded' }
                    throw 'ALL PHP: Array comparison recursion depth exceeded'
                }
            }
            foreach ($abItem in $activeB) {
                if ([object]::ReferenceEquals($abItem, $b.ReferenceBacking)) {
                    if ($isCli -or $PhpDiagnostics) { Throw-PhpError 'Error' 'Nesting level too deep - recursive dependency?' 'ALL PHP: Array comparison recursion depth exceeded' }
                    throw 'ALL PHP: Array comparison recursion depth exceeded'
                }
            }
            if ($depth -ge 64) {
                if ($isCli -or $PhpDiagnostics) { Throw-PhpError 'Error' 'Maximum call stack size reached during comparison' 'ALL PHP: Array comparison recursion depth exceeded' }
                throw 'ALL PHP: Array comparison recursion depth exceeded'
            }
            if ($a.Items.Count -ne $b.Items.Count) { return $false }
            [void]$activeA.Add($a.ReferenceBacking)
            [void]$activeB.Add($b.ReferenceBacking)
            try {
                if ($strict) {
                    $aKeys = @($a.Items.Keys)
                    $bKeys = @($b.Items.Keys)
                    for ($i=0; $i -lt $aKeys.Count; $i++) {
                        if (-not $aKeys[$i].Equals($bKeys[$i])) { return $false }
                        $x = $a.Items[$aKeys[$i]]
                        $y = $b.Items[$bKeys[$i]]
                        if (-not (Php-Equal $x $y $true ($depth + 1) $activeA $activeB)) { return $false }
                    }
                    return $true
                }
                foreach ($key in $a.Items.Keys) {
                    if (-not $b.Items.Contains($key)) { return $false }
                    if (-not (Php-Equal $a.Items[$key] $b.Items[$key] $false ($depth + 1) $activeA $activeB)) {
                        return $false
                    }
                }
                return $true
            } finally {
                $activeA.RemoveAt($activeA.Count - 1)
                $activeB.RemoveAt($activeB.Count - 1)
            }
        }
        function Php-Equal($a, $b, [bool]$strict, [int]$depth = 0, $activeA = $null, $activeB = $null) {
            if ($a -is [long] -and $b -is [long]) { return ($a -eq $b) }
            $aPs = ($a -is [pscustomobject])
            $bPs = ($b -is [pscustomobject])
            if ($aPs -and (Is-PhpRefCell $a)) { $a=$a.Value; $aPs = ($a -is [pscustomobject]) }
            if ($bPs -and (Is-PhpRefCell $b)) { $b=$b.Value; $bPs = ($b -is [pscustomobject]) }
            if ($aPs -or $bPs) {
                if (($aPs -and (Is-PhpArray $a)) -or ($bPs -and (Is-PhpArray $b))) {
                    if ($aPs -and $bPs -and (Is-PhpArray $a) -and (Is-PhpArray $b)) {
                        return (Compare-PhpArrays $a $b $strict $depth $activeA $activeB)
                    }
                    if (-not $strict) {
                        $other = if ($aPs -and (Is-PhpArray $a)) { $b } else { $a }
                        if ($other -is [bool] -or $null -eq $other) {
                            return ((Is-Truthy $a) -eq (Is-Truthy $b))
                        }
                    }
                    return $false
                }
                if (($aPs -and (Is-PhpObject $a)) -or ($bPs -and (Is-PhpObject $b))) {
                    if ($strict) {
                        if (-not ($aPs -and (Is-PhpObject $a)) -or -not ($bPs -and (Is-PhpObject $b))) { return $false }
                        return [object]::ReferenceEquals($a, $b)
                    }
                    if ((Test-PhpBcMathNumber $a) -or (Test-PhpBcMathNumber $b)) {
                        return ((Invoke-PhpBcMathCompare $a $b) -eq 0)
                    }
                    if ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) {
                        return ((Invoke-PhpGmpCompare $a $b) -eq 0)
                    }
                    if (-not ($aPs -and (Is-PhpObject $a)) -or -not ($bPs -and (Is-PhpObject $b))) {
                        if (-not $strict) {
                            $other = if ($aPs -and (Is-PhpObject $a)) { $b } else { $a }
                            if ($other -is [bool] -or $null -eq $other) {
                                return ((Is-Truthy $a) -eq (Is-Truthy $b))
                            }
                            if ($other -is [long] -or $other -is [double]) {
                                return ((Compare-Values $a $b) -eq 0)
                            }
                            if ((Is-PhpStringValue $other) -and ((Test-PhpSxeObject $a) -or (Test-PhpSxeObject $b))) {
                                return ((Compare-Values $a $b) -eq 0)
                            }
                        }
                        return $false
                    }
                    if ($strict) { return [object]::ReferenceEquals($a, $b) }
                    if (-not (Test-PhpNameEqual $a.Class $b.Class)) { return $false }
                    return ((Compare-Values $a $b) -eq 0)
                }
            }
            if ($strict) {
                if ($null -eq $a -or $null -eq $b) {
                    return ($null -eq $a -and $null -eq $b)
                }
                if ((Is-PhpStringValue $a) -or (Is-PhpStringValue $b)) {
                    if (-not (Is-PhpStringValue $a) -or -not (Is-PhpStringValue $b)) { return $false }
                    return (To-PhpBytes $a).Equals((To-PhpBytes $b))
                }
                if ($a.GetType() -ne $b.GetType()) { return $false }
                return ($a -eq $b)
            }
            return ((Compare-Values $a $b) -eq 0)
        }
        function Get-PhpIntStringOverflowSign($text) {
            $m = $phpNumericStringRx.Match((Get-PhpNumericView $text))
            if (-not $m.Success) { return 0 }
            $body = $m.Groups[1].Value
            if ($body.IndexOfAny([char[]]'.eE') -lt 0) {
                $unusedL = [long]0
                if (-not [long]::TryParse($body, [System.Globalization.NumberStyles]::AllowLeadingSign, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$unusedL)) {
                    if ($body.StartsWith('-')) { return -1 }
                    return 1
                }
            }
            return 0
        }
        function Compare-Values($a, $b, [int]$depth = 0, $activeA = $null, $activeB = $null) {
            if ($depth -ge 64) {
                if ($isCli -or $PhpDiagnostics) { Throw-PhpError 'Error' 'Nesting level too deep - recursive dependency?' }
                throw 'ALL PHP: Array comparison recursion depth exceeded'
            }
            if ($a -is [long] -and $b -is [long]) {
                if ($a -lt $b) { return -1 }
                if ($a -gt $b) { return 1 }
                return 0
            }
            if ($a -is [pscustomobject] -and (Is-PhpRefCell $a)) { $a=$a.Value }
            if ($b -is [pscustomobject] -and (Is-PhpRefCell $b)) { $b=$b.Value }
            if ((Test-PhpBcMathNumber $a) -or (Test-PhpBcMathNumber $b)) {
                return (Invoke-PhpBcMathCompare $a $b)
            }
            if ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) {
                return (Invoke-PhpGmpCompare $a $b)
            }
            if ((Test-PhpSxeObject $a) -and ((Is-PhpStringValue $b) -or ($b -is [long]) -or ($b -is [double]))) {
                $saTxt = To-PhpBytes ([string](Get-PhpSxeState $a).GetDirectText())
                return (Compare-Values $saTxt $b ($depth + 1) $activeA $activeB)
            }
            if ((Test-PhpSxeObject $b) -and ((Is-PhpStringValue $a) -or ($a -is [long]) -or ($a -is [double]))) {
                $sbTxt = To-PhpBytes ([string](Get-PhpSxeState $b).GetDirectText())
                return (Compare-Values $a $sbTxt ($depth + 1) $activeA $activeB)
            }
            if ($a -is [long] -and $b -is [long]) {
                if ($a -lt $b) { return -1 }
                if ($a -gt $b) { return 1 }
                return 0
            }
            if ($null -eq $a -and $null -eq $b) { return 0 }
            if ($a -is [bool] -or $b -is [bool] -or
                $null -eq $a -or $null -eq $b) {
                $av = [int][bool](Is-Truthy $a)
                $bv = [int][bool](Is-Truthy $b)
                return $av.CompareTo($bv)
            }
            $aNum = ($a -is [long] -or $a -is [double])
            $bNum = ($b -is [long] -or $b -is [double])
            if ($aNum -and $bNum) { return (Compare-PhpNumbers $a $b) }
            if ((Is-PhpStringValue $a) -and (Is-PhpStringValue $b)) {
                $x = ConvertFrom-PhpNumericString $a $false
                if ($null -ne $x) {
                    $y = ConvertFrom-PhpNumericString $b $false
                    if ($null -ne $y) {
                        if ($x -is [long] -and $y -is [double]) {
                            $oy = Get-PhpIntStringOverflowSign $b
                            if ($oy -ne 0) { return $(if ($oy -gt 0) { -1 } else { 1 }) }
                        } elseif ($x -is [double] -and $y -is [long]) {
                            $ox = Get-PhpIntStringOverflowSign $a
                            if ($ox -ne 0) { return $(if ($ox -gt 0) { 1 } else { -1 }) }
                        } elseif ($x -is [double] -and $y -is [double]) {
                            $cmpDbl = Compare-PhpNumbers $x $y
                            if ($cmpDbl -ne 0) { return $cmpDbl }
                            if (([double]::IsNaN($x) -or [double]::IsInfinity($x)) -or ((Get-PhpIntStringOverflowSign $a) -ne 0 -and (Get-PhpIntStringOverflowSign $b) -ne 0)) {
                                return (To-PhpBytes $a).CompareBinary((To-PhpBytes $b))
                            }
                            return 0
                        }
                        return (Compare-PhpNumbers $x $y)
                    }
                }
                return (To-PhpBytes $a).CompareBinary((To-PhpBytes $b))
            }
            if (($aNum -and (Is-PhpStringValue $b)) -or ((Is-PhpStringValue $a) -and $bNum)) {
                if ((Is-PhpStringValue $a)) {
                    $x = ConvertFrom-PhpNumericString $a $false
                    if ($null -ne $x) { return (Compare-PhpNumbers $x $b) }
                    if ($b -is [double] -and [double]::IsNaN($b)) { return 1 }
                } else {
                    $y = ConvertFrom-PhpNumericString $b $false
                    if ($null -ne $y) { return (Compare-PhpNumbers $a $y) }
                    if ($a -is [double] -and [double]::IsNaN($a)) { return 1 }
                }
                return (To-PhpBytes $a).CompareBinary((To-PhpBytes $b))
            }
            if ($isCli -or $PhpDiagnostics) {
                $aObj = (Is-PhpObject $a) -or ($null -ne $a -and $a.PSObject.Properties['PhpType'] -and $a.PhpType -in @('closure','first_class_callable'))
                $bObj = (Is-PhpObject $b) -or ($null -ne $b -and $b.PSObject.Properties['PhpType'] -and $b.PhpType -in @('closure','first_class_callable'))
                if ($aObj -and $bObj) {
                    if ([object]::ReferenceEquals($a, $b)) { return 0 }
                    if ($null -ne $a.PSObject.Properties['PhpType'] -and $a.PhpType -ceq 'first_class_callable' -and
                        $null -ne $b.PSObject.Properties['PhpType'] -and $b.PhpType -ceq 'first_class_callable') {
                        if ($a.Mode -cne $b.Mode -or -not (Test-PhpNameEqual ([string]$a.Name) ([string]$b.Name))) { return [int]::MaxValue }
                        $aSc = if ($a.PSObject.Properties['ScopeClass']) { [string]$a.ScopeClass } else { '' }
                        $bSc = if ($b.PSObject.Properties['ScopeClass']) { [string]$b.ScopeClass } else { '' }
                        if (-not (Test-PhpNameEqual $aSc $bSc)) { return [int]::MaxValue }
                        $aCc = if ($a.PSObject.Properties['CalledClass']) { [string]$a.CalledClass } else { '' }
                        $bCc = if ($b.PSObject.Properties['CalledClass']) { [string]$b.CalledClass } else { '' }
                        if (-not (Test-PhpNameEqual $aCc $bCc)) { return [int]::MaxValue }
                        $aThis = if ($a.PSObject.Properties['BoundThis']) { $a.BoundThis } else { $null }
                        $bThis = if ($b.PSObject.Properties['BoundThis']) { $b.BoundThis } else { $null }
                        if (-not [object]::ReferenceEquals($aThis, $bThis)) { return [int]::MaxValue }
                        $aMc = ($a.PSObject.Properties['UseMagicCall'] -and [bool]$a.UseMagicCall)
                        $bMc = ($b.PSObject.Properties['UseMagicCall'] -and [bool]$b.UseMagicCall)
                        if ($aMc -ne $bMc) { return [int]::MaxValue }
                        $aMs = ($a.PSObject.Properties['UseMagicStatic'] -and [bool]$a.UseMagicStatic)
                        $bMs = ($b.PSObject.Properties['UseMagicStatic'] -and [bool]$b.UseMagicStatic)
                        if ($aMs -ne $bMs) { return [int]::MaxValue }
                        return 0
                    }
                    if (-not (Is-PhpObject $a) -or -not (Is-PhpObject $b)) { return [int]::MaxValue }
                    if ($a.PSObject.Properties['EnumCase'] -or $b.PSObject.Properties['EnumCase']) { return [int]::MaxValue }
                    if (-not (Test-PhpNameEqual $a.Class $b.Class)) { return [int]::MaxValue }
                    [void](Initialize-PhpLazyObject $a)
                    [void](Initialize-PhpLazyObject $b)
                    $ra = Resolve-PhpRealObject $a
                    $rb = Resolve-PhpRealObject $b
                    if ([object]::ReferenceEquals($ra, $rb)) { return 0 }
                    if (($ra.PSObject.Properties['PhpSocketHandle'] -and $rb.PSObject.Properties['PhpSocketHandle'])) {
                        if ([object]::ReferenceEquals($ra.PhpSocketHandle, $rb.PhpSocketHandle)) { return 0 }
                        return 1
                    }
                    if (($ra.PSObject.Properties['PhpAddrInfo'] -and $rb.PSObject.Properties['PhpAddrInfo'])) {
                        if ([object]::ReferenceEquals($ra.PhpAddrInfo, $rb.PhpAddrInfo)) { return 0 }
                        return 1
                    }
                    if ((Test-PhpSxeObject $ra) -and (Test-PhpSxeObject $rb)) {
                        $sa = Get-PhpSxeState $ra
                        $sb = Get-PhpSxeState $rb
                        if ($null -eq $sa -or $null -eq $sb) {
                            return 1
                        }
                        if ($sa.Kind -eq [AllPhp.SimpleXmlRuntime.SxeNodeKind]::Uninitialized -or $sb.Kind -eq [AllPhp.SimpleXmlRuntime.SxeNodeKind]::Uninitialized) {
                            return 1
                        }
                        if ([object]::ReferenceEquals($sa.Doc, $sb.Doc) -and [object]::ReferenceEquals($sa.Node, $sb.Node) -and $sa.Kind -eq $sb.Kind) {
                            return 0
                        }
                        return 1
                    }
                    $aEntries = @((Get-PhpObjectDumpEntries $ra) | Where-Object { $_.Present })
                    $bEntries = @((Get-PhpObjectDumpEntries $rb) | Where-Object { $_.Present })
                    if ($aEntries.Count -ne $bEntries.Count) { return $aEntries.Count.CompareTo($bEntries.Count) }
                    for ($ei = 0; $ei -lt $aEntries.Count; $ei++) {
                        $ae = $aEntries[$ei]
                        $be = $null
                        foreach ($candBe in $bEntries) {
                            if ($candBe.Name -ceq $ae.Name -and $candBe.Suffix -ceq $ae.Suffix) { $be = $candBe; break }
                        }
                        if ($null -eq $be) { return [int]::MaxValue }
                        $pc = Compare-Values $ae.Value $be.Value ($depth + 1)
                        if ($pc -ne 0) { return $pc }
                    }
                    return 0
                }
                    if ($aObj -and $bNum) {
                        if (Test-PhpSxeObject $a) {
                            $sxNum = Convert-PhpCast (To-PhpBytes ([string](Get-PhpSxeState $a).GetDirectText())) $(if ($b -is [double]) { 'float' } else { 'int' })
                            return (Compare-PhpNumbers $sxNum $b)
                        }
                        $oCls = if (Is-PhpObject $a) { Format-PhpClassDisplayName ([string]$a.Class) } else { 'Closure' }
                        Write-PhpDiagnostic 8 ('Object of class ' + $oCls + ' could not be converted to ' + $(if ($b -is [double]) { 'float' } else { 'int' }))
                        $oNum = if ($b -is [double]) { [double]1.0 } else { [long]1 }
                        return (Compare-PhpNumbers $oNum $b)
                    }
                    if ($aNum -and $bObj) {
                        if (Test-PhpSxeObject $b) {
                            $sxNum = Convert-PhpCast (To-PhpBytes ([string](Get-PhpSxeState $b).GetDirectText())) $(if ($a -is [double]) { 'float' } else { 'int' })
                            return (Compare-PhpNumbers $a $sxNum)
                        }
                        $oCls = if (Is-PhpObject $b) { Format-PhpClassDisplayName ([string]$b.Class) } else { 'Closure' }
                        Write-PhpDiagnostic 8 ('Object of class ' + $oCls + ' could not be converted to ' + $(if ($a -is [double]) { 'float' } else { 'int' }))
                        $oNum = if ($a -is [double]) { [double]1.0 } else { [long]1 }
                        return (Compare-PhpNumbers $a $oNum)
                    }
                    if ($aObj -and (Is-PhpStringValue $b) -and (Is-PhpObject $a) -and $null -ne (Find-OptionalPhpMethod $a.Class '__toString')) {
                        return (Compare-Values (To-PhpBytes $a) $b ($depth + 1))
                    }
                    if ($bObj -and (Is-PhpStringValue $a) -and (Is-PhpObject $b) -and $null -ne (Find-OptionalPhpMethod $b.Class '__toString')) {
                        return (Compare-Values $a (To-PhpBytes $b) ($depth + 1))
                    }
                    if ($aObj) { return 1 }
                    if ($bObj) { return -1 }
                $aArr = Is-PhpArray $a
                $bArr = Is-PhpArray $b
                if ($aArr -and $bArr) {
                    if ([object]::ReferenceEquals($a.ReferenceBacking, $b.ReferenceBacking)) { return 0 }
                    if ($a.Items.Count -ne $b.Items.Count) { return $a.Items.Count.CompareTo($b.Items.Count) }
                    if ($null -ne $state -and $state.ContainsKey('ActiveSortBackings') -and $null -ne $state['ActiveSortBackings'] -and $state['ActiveSortBackings'].Count -gt 0) {
                        foreach ($sb in $state['ActiveSortBackings']) {
                            if ([object]::ReferenceEquals($sb, $b.ReferenceBacking)) { return 1 }
                        }
                    }
                    if ($null -eq $activeA) { $activeA = [System.Collections.Generic.List[object]]::new() }
                    if ($null -eq $activeB) { $activeB = [System.Collections.Generic.List[object]]::new() }
                    foreach ($aaItem in $activeA) {
                        if ([object]::ReferenceEquals($aaItem, $a.ReferenceBacking)) {
                            if ($isCli -or $PhpDiagnostics) { Throw-PhpError 'Error' 'Nesting level too deep - recursive dependency?' 'ALL PHP: Array comparison recursion depth exceeded' }
                            throw 'ALL PHP: Array comparison recursion depth exceeded'
                        }
                    }
                    foreach ($abItem in $activeB) {
                        if ([object]::ReferenceEquals($abItem, $b.ReferenceBacking)) {
                            if ($isCli -or $PhpDiagnostics) { Throw-PhpError 'Error' 'Nesting level too deep - recursive dependency?' 'ALL PHP: Array comparison recursion depth exceeded' }
                            throw 'ALL PHP: Array comparison recursion depth exceeded'
                        }
                    }
                    [void]$activeA.Add($a.ReferenceBacking)
                    [void]$activeB.Add($b.ReferenceBacking)
                    try {
                        foreach ($ak in $a.Items.Keys) {
                            if (-not $b.Items.Contains($ak)) { return [int]::MaxValue }
                            $ac = Compare-Values $a.Items[$ak] $b.Items[$ak] ($depth + 1) $activeA $activeB
                            if ($ac -ne 0) { return $ac }
                        }
                        return 0
                    } finally {
                        $activeA.RemoveAt($activeA.Count - 1)
                        $activeB.RemoveAt($activeB.Count - 1)
                    }
                }
                if ($aArr) { return 1 }
                if ($bArr) { return -1 }
            }
            throw 'ALL PHP: Comparison for these types is not supported'
        }
        function Test-PhpRelation($a, $b, [string]$op) {
            if ($a -is [long] -and $b -is [long]) {
                switch ($op) {
                    '<' { return ($a -lt $b) }
                    '<=' { return ($a -le $b) }
                    '>' { return ($a -gt $b) }
                    default { return ($a -ge $b) }
                }
            }
            $aNan = Test-PhpNan $a; $bNan = Test-PhpNan $b
            if ($aNan -or $bNan) {
                $other = if ($aNan -and -not $bNan) { $b } elseif ($bNan -and -not $aNan) { $a } else { $null }
                if ($aNan -and $bNan) { return $false }
                if (Is-PhpRefCell $other) { $other = $other.Value }
                $otherIsSpecial = ($null -eq $other) -or ($other -is [bool]) -or (Is-PhpArray $other) -or (Is-PhpObject $other) -or ($null -ne $other -and $other.PSObject.Properties['PhpType'] -and $other.PhpType -in @('closure','first_class_callable'))
                if (-not $otherIsSpecial) { return $false }
            }
            $c = Compare-Values $a $b
            if ($c -eq [int]::MaxValue) { return $false }
            switch ($op) {
                '<' { return ($c -lt 0) }
                '<=' { return ($c -le 0) }
                '>' { return ($c -gt 0) }
                default { return ($c -ge 0) }
            }
        }
        function Is-StrictEqual($a, $b) {
            return (Php-Equal $a $b $true)
        }
        function Resolve-PhpClass([string]$name, [bool]$forClassNameConst = $false) {
            if ($name -in @('self','parent','static')) {
                $inConstScope = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
                if ($null -eq $state.ClassContext) {
                    if ($forClassNameConst) {
                        Throw-PhpError 'Error' ('Cannot use "' + $name + '" when no class scope is active') ("ALL PHP: '$name' used outside class context")
                    }
                    Throw-PhpError 'Error' ('Cannot access "' + $name + '" when no class scope is active') ("ALL PHP: '$name' used outside class context")
                }
                if ($name -eq 'self') { return $state.ClassContext }
                if ($name -eq 'parent') {
                    $base=$state.Classes[$state.ClassContext]
                    if ($null -eq $base -or $null -eq $base.Parent) {
                        $pMsg = if ($inConstScope) { 'Cannot access "parent" when current class scope has no parent' } else { 'Cannot use "parent" when current class scope has no parent' }
                        Throw-PhpError 'Error' $pMsg 'ALL PHP: No parent class'
                    }
                    return $base.Parent
                }
                if ($state.ContainsKey('CalledClass') -and -not [string]::IsNullOrEmpty([string]$state['CalledClass'])) {
                    return [string]$state['CalledClass']
                }
                if ($state.Vars.ContainsKey('this')) { return (Get-PhpVariableValue 'this').Class }
                return $state.ClassContext
            }
            return $name
        }
        function Test-PhpTypeAtom($value, [string]$type) {
            if (Is-PhpRefCell $value) { $value=$value.Value }
            switch ((ConvertTo-PhpAsciiLower $type)) {
                'mixed' { return $true }
                'null' { return ($null -eq $value) }
                'true' { return ($value -is [bool] -and $value) }
                'false' { return ($value -is [bool] -and -not $value) }
                'bool' { return ($value -is [bool]) }
                'string' { return (Is-PhpStringValue $value) }
                'int' {
                    return ($value -is [long])
                }
                'float' { return ($value -is [double]) }
                'array' { return (Is-PhpArray $value) }
                'object' { return ((Is-PhpObject $value) -or ($null -ne $value -and $value -is [pscustomobject] -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -in @('closure','first_class_callable'))) }
                'iterable' {
                    if (Is-PhpArray $value) { return $true }
                    if (Is-PhpObject $value) {
                        Ensure-PhpPrelude
                        return ($value.Class -ieq 'Generator' -or (Test-PhpInstanceOf $value.Class 'Traversable'))
                    }
                    return $false
                }
                'callable' {
                    if ($null -eq $value -or $value -is [bool] -or $value -is [long] -or $value -is [double]) { return $false }
                    if ($value.PSObject.Properties['PhpType'] -and $value.PhpType -in @('closure','first_class_callable')) { return $true }
                    $prevInvCb = [bool]$script:LastInvalidCallableThrow
                    $script:LastInvalidCallableThrow = $false
                    try {
                        [void](Assert-PhpValueCallable $value '')
                        return $true
                    } catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        if ([bool]$script:LastInvalidCallableThrow) {
                            Remove-PhpCaughtThrown $_
                            return $false
                        }
                        throw
                    } finally {
                        $script:LastInvalidCallableThrow = $prevInvCb
                    }
                }
                'void' { return ($null -eq $value) }
                'never' { return $false }
                default {
                    if ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and
                        $value.PhpType -in @('closure','first_class_callable') -and
                        (Test-PhpNameEqual $type 'Closure')) { return $true }
                    if (-not (Is-PhpObject $value)) { return $false }
                    $className=$type
                    if ($type -in @('self','parent','static')) {
                        if ($state.ContainsKey('InTraitStaticTypeCheck') -and [bool]$state['InTraitStaticTypeCheck']) {
                            return $false
                        }
                        if ($type -ieq 'static' -and $null -eq $state.ClassContext -and [string]::IsNullOrEmpty([string]$state['CalledClass'])) {
                            return $false
                        }
                        $className=Resolve-PhpClass $type
                    }
                    return (Test-PhpInstanceOf $value.Class $className)
                }
            }
        }
        function Test-PhpTypeSpecAcceptsFloat([string]$typeSpec) {
            if ([string]::IsNullOrEmpty($typeSpec)) { return $true }
            foreach ($atom in ($typeSpec -split '[\?\s\|&\(\)]+')) {
                $aLow = $atom.Trim().ToLowerInvariant()
                if ($aLow -ceq 'float' -or $aLow -ceq 'mixed') { return $true }
            }
            return $false
        }
        function Write-PhpTypedArgumentDeprecation([string]$msg, $typeContext) {
            if ($null -ne $typeContext -and ($typeContext.Role -ceq 'argument' -or $typeContext.Role -ceq 'parameter') -and
                $null -ne $typeContext.Definition -and $typeContext.Definition.PSObject.Properties['DefinitionLine'] -and $null -ne $typeContext.Definition.DefinitionLine) {
                $savedLineDep = $state.Line
                $state.Line = [long]$typeContext.Definition.DefinitionLine
                try { Write-PhpDiagnostic 8192 $msg } finally { $state.Line = $savedLineDep }
                return
            }
            Write-PhpDiagnostic 8192 $msg
        }
        function Convert-PhpTypedValue($value, [string]$typeName, [string]$location, [bool]$strict=$false, $typeContext=$null) {
            $value=ConvertTo-PhpOwnedValue $value
            $declaredTypeName=$typeName
            if ([string]::IsNullOrEmpty($typeName)) { return $value }
            if ($typeName.StartsWith('?')) {
                if ($null -eq $value) { return $null }
                $typeName=$typeName.Substring(1)
            }
            $union = $typeName.Split([char]'|')
            foreach ($variant in $union) {
                $vClean = $variant.Trim()
                if ($vClean.StartsWith('(') -and $vClean.EndsWith(')')) {
                    $vClean = $vClean.Substring(1, $vClean.Length - 2)
                }
                $parts=$vClean.Split([char]'&')
                $all=$true
                foreach ($part in $parts) {
                    if (-not (Test-PhpTypeAtom $value $part)) { $all=$false; break }
                }
                if ($all) { return $value }
            }
            # An int is always accepted where float is allowed (and becomes a float).
            if ($value -is [long]) {
                foreach ($variant in $union) {
                    if ($variant -ieq 'float') { return [double]$value }
                }
            }
            if($strict){Throw-PhpDeclaredTypeError $value $declaredTypeName $location $typeContext}
            # Weak-mode coercion into a union: PHP prefers int, then float, then string, then bool.
            if ($null -eq $value -and $union.Count -gt 1 -and $null -ne $typeContext -and
                $typeContext.Role -in @('argument','parameter') -and
                $typeContext.Display -like 'BcMath\Number::*') {
                foreach ($variant in $union) {
                    if ($variant.Trim() -ieq 'string') {
                        if ($isCli -or $PhpDiagnostics) {
                            Write-PhpTypedArgumentDeprecation ($typeContext.Display + '(): Passing null to parameter #' + $typeContext.Number + ' ($' + $typeContext.Parameter + ') of type ' + (Get-PhpDeclaredTypeDisplay $declaredTypeName) + ' is deprecated') $typeContext
                        }
                        return [AllPhp.ByteValues.PhpBytes]::Empty
                    }
                }
            }
            if ($union.Count -gt 1 -and $null -ne $value) {
                $hasInt = $false; $hasFloat = $false; $hasString = $false; $hasBool = $false
                foreach ($variant in $union) {
                    switch ((ConvertTo-PhpAsciiLower $variant)) {
                        'int' { $hasInt = $true }
                        'float' { $hasFloat = $true }
                        'string' { $hasString = $true }
                        'bool' { $hasBool = $true }
                    }
                }
                if ($value -is [double]) {
                    if ($hasInt -and -not [double]::IsNaN($value) -and -not [double]::IsInfinity($value) -and
                        $value -ge -9223372036854775808.0 -and $value -lt 9223372036854775808.0) {
                        if (($isCli -or $PhpDiagnostics) -and [Math]::Truncate($value) -ne $value) {
                            Write-PhpTypedArgumentDeprecation ('Implicit conversion from float ' + (Format-PhpFloat $value 0) + ' to int loses precision') $typeContext
                        }
                        return (To-PhpInt $value)
                    }
                    if ($hasString) {
                        if (($isCli -or $PhpDiagnostics) -and [double]::IsNaN($value)) {
                            Write-PhpDiagnostic 2 'unexpected NAN value was coerced to string'
                        }
                        return (To-PhpBytes $value)
                    }
                    if ($hasBool) {
                        if (($isCli -or $PhpDiagnostics) -and [double]::IsNaN($value)) {
                            Write-PhpDiagnostic 2 'unexpected NAN value was coerced to bool'
                        }
                        return (Is-Truthy $value)
                    }
                } elseif ($value -is [long]) {
                    if ($hasString) { return (To-PhpBytes $value) }
                    if ($hasBool) { return (Is-Truthy $value) }
                } elseif ((Is-PhpStringValue $value)) {
                    $parsed = ConvertFrom-PhpNumericString $value $false
                    if ($parsed -is [long] -and $hasInt) { return $parsed }
                    if ($null -ne $parsed -and $hasFloat) { return [double]$parsed }
                    if ($parsed -is [double] -and $hasInt -and [Math]::Truncate($parsed) -eq $parsed -and
                        $parsed -ge -9223372036854775808.0 -and $parsed -lt 9223372036854775808.0) {
                        return (To-PhpInt $parsed)
                    }
                    if ($hasBool) { return (Is-Truthy $value) }
                } elseif ($value -is [bool]) {
                    if ($hasInt) { if ($value) { return [long]1 }; return [long]0 }
                    if ($hasFloat) { if ($value) { return [double]1 }; return [double]0 }
                    if ($hasString) { return (To-PhpBytes $value) }
                } elseif ((Is-PhpObject $value) -and $hasString -and $null -ne (Find-OptionalPhpMethod $value.Class '__toString')) {
                    return (To-PhpBytes $value)
                }
            }
            # Weak PHP scalar conversions for a single primitive annotation.
            if ($union.Count -eq 1 -and -not $typeName.Contains('&') -and
                $null -ne $value) {
                switch ((ConvertTo-PhpAsciiLower $typeName)) {
                    'string' {
                        if ((Is-PhpNum $value) -or $value -is [bool] -or
                            ((Is-PhpObject $value)-and$null-ne(Find-OptionalPhpMethod $value.Class '__toString'))) {
                            if (($isCli -or $PhpDiagnostics) -and $value -is [double] -and [double]::IsNaN($value)) {
                                Write-PhpDiagnostic 2 'unexpected NAN value was coerced to string'
                            }
                            return (To-PhpBytes $value)
                        }
                    }
                    'bool' {
                        if ((Is-PhpNum $value) -or (Is-PhpStringValue $value)) {
                            if (($isCli -or $PhpDiagnostics) -and $value -is [double] -and [double]::IsNaN($value)) {
                                Write-PhpDiagnostic 2 'unexpected NAN value was coerced to bool'
                            }
                            return (Is-Truthy $value)
                        }
                    }
                    'int' {
                        if ($value -is [bool]) {
                            if ($value) { return [long]1 }
                            return [long]0
                        }
                        if ($value -is [double] -and -not [double]::IsNaN($value) -and
                            -not [double]::IsInfinity($value) -and
                            $value -ge -9223372036854775808.0 -and $value -lt 9223372036854775808.0) {
                            if (($isCli -or $PhpDiagnostics) -and [Math]::Truncate($value) -ne $value) {
                                Write-PhpTypedArgumentDeprecation ('Implicit conversion from float ' + (Format-PhpFloat $value 0) + ' to int loses precision') $typeContext
                            }
                            return (To-PhpInt $value)
                        }
                        if ((Is-PhpStringValue $value)) {
                            $parsed = ConvertFrom-PhpNumericString $value $false
                            if ($parsed -is [long]) { return $parsed }
                            if ($parsed -is [double] -and -not [double]::IsNaN($parsed) -and
                                -not [double]::IsInfinity($parsed) -and
                                $parsed -ge -9223372036854775808.0 -and $parsed -lt 9223372036854775808.0) {
                                if (($isCli -or $PhpDiagnostics) -and [Math]::Truncate($parsed) -ne $parsed) {
                                    Write-PhpTypedArgumentDeprecation ('Implicit conversion from float-string "' + (Get-PhpHostText (To-PhpBytes $value)) + '" to int loses precision') $typeContext
                                }
                                return (To-PhpInt $parsed)
                            }
                        }
                    }
                    'float' {
                        if ($value -is [bool]) {
                            if ($value) { return [double]1 }
                            return [double]0
                        }
                        if ((Is-PhpStringValue $value)) {
                            $parsed = ConvertFrom-PhpNumericString $value $false
                            if ($null -ne $parsed) { return [double]$parsed }
                        }
                    }
                }
            }
            Throw-PhpDeclaredTypeError $value $declaredTypeName $location $typeContext
        }
        function Assert-PhpPropertyDefault($value, [string]$typeName, [string]$propertyName) {
            if ([string]::IsNullOrEmpty($typeName)) { return }
            if ($typeName.StartsWith('?') -and $null -eq $value) { return }
            if ($typeName.StartsWith('?')) { $typeName=$typeName.Substring(1) }
            foreach ($variant in $typeName.Split([char]'|')) {
                $vClean = $variant.Trim()
                if ($vClean.StartsWith('(') -and $vClean.EndsWith(')')) {
                    $vClean = $vClean.Substring(1, $vClean.Length - 2)
                }
                $all=$true
                foreach ($part in $vClean.Split([char]'&')) {
                    if (-not (Test-PhpTypeAtom $value $part)) { $all=$false; break }
                }
                if ($all) { return }
                if ($value -is [long] -and $vClean -ieq 'float') { return }
            }
            throw "ALL PHP: Type mismatch at property $propertyName (expected $typeName)"
        }
        function Copy-PhpTraitMethod($method, [string]$newName, [string]$visibility, [bool]$isFinal = $false) {
            if ([string]::IsNullOrEmpty($visibility)) { $visibility=$method.Visibility }
            $traitOwner = if ($method.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$method.TraitOwner)) { [string]$method.TraitOwner } else { [string]$method.Owner }
            $origMethodName = if ($method.PSObject.Properties['OrigMethodName'] -and -not [string]::IsNullOrEmpty([string]$method.OrigMethodName)) { [string]$method.OrigMethodName } else { [string]$method.Name }
            $origAst = if ($method.PSObject.Properties['OriginAst'] -and $null -ne $method.OriginAst) { $method.OriginAst } else { $method }
            $srcPath = if ($method.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$method.SourcePath)) { [string]$method.SourcePath } elseif (-not [string]::IsNullOrEmpty($traitOwner) -and $state.Traits.ContainsKey($traitOwner) -and $state.Traits[$traitOwner].PSObject.Properties['SourcePath']) { [string]$state.Traits[$traitOwner].SourcePath } else { [string]$state.ScriptName }
            $endLn = if ($method.PSObject.Properties['EndLine']) { $method.EndLine } else { $method.DefinitionLine }
            return [pscustomobject]@{
                Kind='functiondef'; Name=$newName; OrigMethodName=$origMethodName
                Params=$method.Params; Body=$method.Body; Expr=$method.Expr
                Visibility=$visibility; Static=$method.Static
                Owner=$method.Owner; TraitOwner=$traitOwner; Abstract=$method.Abstract; Final=([bool]$method.Final -or $isFinal)
                ReturnByRef=$method.ReturnByRef; ReturnType=$method.ReturnType
                Attributes=$(if($method.PSObject.Properties['Attributes']){$method.Attributes}else{@()})
                IsGenerator=$(if($method.PSObject.Properties['IsGenerator']){$method.IsGenerator}else{$false})
                StrictSourceUnit=(Get-PhpDefinitionUnit $method); DefinitionLine=$method.DefinitionLine
                EndLine=$endLn; SourcePath=$srcPath; OriginAst=$origAst
            }
        }
        function Evaluate-PhpTraitConstExpr($expr, [string]$ownerScope) {
            $prevConst = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
            $prevCtx = $state.ClassContext
            $state['InConstExpr'] = $true
            if (-not [string]::IsNullOrEmpty($ownerScope)) { $state.ClassContext = $ownerScope }
            try {
                return (Invoke-PhpExpr $expr)
            } finally {
                $state.ClassContext = $prevCtx
                $state['InConstExpr'] = $prevConst
            }
        }
        function Test-PhpTraitDefaultExpressionsCompatible($expr1, [string]$ctx1, $expr2, [string]$ctx2) {
            if ($null -eq $expr1 -and $null -eq $expr2) { return $true }
            if ($null -eq $expr1 -or $null -eq $expr2) { return $false }
            $s1 = Format-PhpAstExpression $expr1
            $s2 = Format-PhpAstExpression $expr2
            if ($s1 -ceq $s2) { return $true }
            if ($state.ParsingInternalPrelude) { return $false }
            $v1 = Evaluate-PhpTraitConstExpr $expr1 $ctx1
            $v2 = Evaluate-PhpTraitConstExpr $expr2 $ctx2
            return (Is-StrictEqual $v1 $v2)
        }
        function Test-PhpTraitConstantsCompatible($c1, [string]$ctx1, $c2, [string]$ctx2, [string]$ownerClassName) {
            $v1 = if ($c1.PSObject.Properties['Visibility']) { [string]$c1.Visibility } else { 'public' }
            $v2 = if ($c2.PSObject.Properties['Visibility']) { [string]$c2.Visibility } else { 'public' }
            if ($v1 -cne $v2) { return $false }
            $f1 = ($c1.PSObject.Properties['Final'] -and [bool]$c1.Final)
            $f2 = ($c2.PSObject.Properties['Final'] -and [bool]$c2.Final)
            if ($f1 -ne $f2) { return $false }
            $t1 = if ($c1.PSObject.Properties['TypeName']) { [string]$c1.TypeName } else { '' }
            $t2 = if ($c2.PSObject.Properties['TypeName']) { [string]$c2.TypeName } else { '' }
            if (-not (Test-PhpPropertyTypesInvariant $t1 $t2 $ownerClassName $ownerClassName)) { return $false }
            $e1 = if ($c1.PSObject.Properties['Expr'] -and $null -ne $c1.Expr) { $c1.Expr } else { $c1.Value }
            $e2 = if ($c2.PSObject.Properties['Expr'] -and $null -ne $c2.Expr) { $c2.Expr } else { $c2.Value }
            return (Test-PhpTraitDefaultExpressionsCompatible $e1 $ctx1 $e2 $ctx2)
        }
        function Assert-PhpRuleTraitName([string]$traitName, [long]$ruleLine, [string]$ownerDisp, $useNames, $allClassTraits) {
            if (-not $state.Traits.ContainsKey($traitName) -and -not $state.Classes.ContainsKey($traitName) -and -not $state.Interfaces.ContainsKey($traitName)) {
                [void](Invoke-PhpAutoload $traitName)
            }
            if ($state.Classes.ContainsKey($traitName) -or $state.Interfaces.ContainsKey($traitName)) {
                Throw-PhpStrictCompileError ('Class ' + (Format-PhpClassDisplayName $traitName) + " is not a trait, Only traits may be used in 'as' and 'insteadof' statements") $ruleLine
            }
            if (-not $state.Traits.ContainsKey($traitName)) {
                Throw-PhpStrictCompileError ('Could not find trait ' + (Format-PhpClassDisplayName $traitName)) $ruleLine
            }
            if ((-not (Test-PhpNameIn $traitName $useNames)) -and (-not (Test-PhpNameIn $traitName $allClassTraits))) {
                Throw-PhpStrictCompileError ('Required Trait ' + (Format-PhpClassDisplayName $traitName) + " wasn't added to " + $ownerDisp) $ruleLine
            }
        }
        function Get-PhpTraitComposition($declaration) {
            $ownerName = [string]$declaration.Name
            $ownerDisp = Format-PhpClassDisplayName $ownerName
            $compLine = if ($declaration.PSObject.Properties['Line'] -and $null -ne $declaration.Line) { [long]$declaration.Line } else { [long]$state.Line }
            $isInHoist = ($state.ContainsKey('InTypeHoist') -and [bool]$state['InTypeHoist'])
            $resultMethods=[System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            $abstractFallbacks=[System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            $abstractRequirements=[System.Collections.Generic.List[object]]::new()
            $resultProperties=[System.Collections.Generic.List[object]]::new()
            $resultConstants=[System.Collections.Generic.List[object]]::new()
            $traitAliases=[System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::Ordinal)
            $ownMethodNames=[System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            if ($declaration.PSObject.Properties['Methods'] -and $null -ne $declaration.Methods) {
                foreach ($ownM in @($declaration.Methods)) { [void]$ownMethodNames.Add([string]$ownM.Name) }
            }
            $allClassTraits = @($declaration.Traits)
            $uniqueUsedTraits = [System.Collections.Generic.List[string]]::new()
            $seenTraitSet = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            foreach ($use in $declaration.TraitUses) {
                foreach ($traitName in $use.Names) {
                    if (-not $state.Traits.ContainsKey($traitName)) {
                        throw "ALL PHP: Undefined trait '$traitName'"
                    }
                    if ($seenTraitSet.Add([string]$traitName)) {
                        [void]$uniqueUsedTraits.Add([string]$traitName)
                    }
                }
            }
            $excluded=[System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            foreach ($use in $declaration.TraitUses) {
                foreach ($rule in $use.Adaptations) {
                    if ($rule.Kind -ne 'insteadof') { continue }
                    $rLine = if ($rule.PSObject.Properties['Line'] -and $null -ne $rule.Line) { [long]$rule.Line } else { $compLine }
                    Assert-PhpRuleTraitName ([string]$rule.Trait) $rLine $ownerDisp $use.Names $allClassTraits
                    $winner=$state.Traits[$rule.Trait]
                    $winnerMethod=@($winner.Methods | Where-Object { (Test-PhpNameEqual $_.Name $rule.Method) })
                    if ($winnerMethod.Count -eq 0) {
                        Throw-PhpStrictCompileError ('A precedence rule was defined for ' + (Format-PhpClassDisplayName $rule.Trait) + '::' + $rule.Method + ' but this method does not exist') $rLine
                    }
                    foreach ($loserName in $rule.Excluded) {
                        Assert-PhpRuleTraitName ([string]$loserName) $rLine $ownerDisp $use.Names $allClassTraits
                        if (Test-PhpNameEqual $loserName $rule.Trait) {
                            Throw-PhpStrictCompileError ('Inconsistent insteadof definition. The method ' + $rule.Method + ' is to be used from ' + (Format-PhpClassDisplayName $rule.Trait) + ', but ' + (Format-PhpClassDisplayName $rule.Trait) + ' is also on the exclude list') $rLine
                        }
                        $exKey = $rule.Method + '|' + $loserName
                        if (-not $excluded.Add($exKey)) {
                            Throw-PhpStrictCompileError ('Failed to evaluate a trait precedence (' + $rule.Method + '). Method of trait ' + (Format-PhpClassDisplayName $loserName) + ' was defined to be excluded multiple times') $rLine
                        }
                    }
                }
            }
            $modOverrides=[System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            $aliasedList=[System.Collections.Generic.List[object]]::new()
            foreach ($use in $declaration.TraitUses) {
                foreach ($rule in $use.Adaptations) {
                    if ($rule.Kind -ne 'alias') { continue }
                    $rLine = if ($rule.PSObject.Properties['Line'] -and $null -ne $rule.Line) { [long]$rule.Line } else { $compLine }
                    $rHasFinal = ($rule.PSObject.Properties['Final'] -and [bool]$rule.Final)
                    $origin=$null
                    $originTrait=''
                    if ($null -ne $rule.Trait) {
                        Assert-PhpRuleTraitName ([string]$rule.Trait) $rLine $ownerDisp $use.Names $allClassTraits
                        foreach ($method in $state.Traits[$rule.Trait].Methods) {
                            if (Test-PhpNameEqual $method.Name $rule.Method) {
                                $origin = $method
                                $originTrait = [string]$rule.Trait
                                break
                            }
                        }
                        if ($null -eq $origin) {
                            Throw-PhpStrictCompileError ('An alias was defined for ' + (Format-PhpClassDisplayName $rule.Trait) + '::' + $rule.Method + ' but this method does not exist') $rLine
                        }
                    } else {
                        $matchesFound = [System.Collections.Generic.List[object]]::new()
                        foreach ($traitName in $uniqueUsedTraits) {
                            foreach ($method in $state.Traits[$traitName].Methods) {
                                if (-not (Test-PhpNameEqual $method.Name $rule.Method)) { continue }
                                $mOrigAst = if ($method.PSObject.Properties['OriginAst'] -and $null -ne $method.OriginAst) { $method.OriginAst } else { $method }
                                $dupAst = $false
                                foreach ($mf in $matchesFound) {
                                    $mfAst = if ($mf.Method.PSObject.Properties['OriginAst'] -and $null -ne $mf.Method.OriginAst) { $mf.Method.OriginAst } else { $mf.Method }
                                    if ([object]::ReferenceEquals($mfAst, $mOrigAst)) { $dupAst = $true; break }
                                }
                                if (-not $dupAst) {
                                    [void]$matchesFound.Add([pscustomobject]@{ Trait=$traitName; Method=$method })
                                }
                            }
                        }
                        if ($matchesFound.Count -eq 0) {
                            if ($null -ne $rule.Alias) {
                                Throw-PhpStrictCompileError ('An alias (' + $rule.Alias + ') was defined for method ' + $rule.Method + '(), but this method does not exist') $rLine
                            }
                            Throw-PhpStrictCompileError ('The modifiers of the trait method ' + $rule.Method + '() are changed, but this method does not exist. Error') $rLine
                        }
                        if ($matchesFound.Count -gt 1) {
                            $t1Disp = Format-PhpClassDisplayName ([string]$matchesFound[0].Trait)
                            $t2Disp = Format-PhpClassDisplayName ([string]$matchesFound[1].Trait)
                            Throw-PhpStrictCompileError ('An alias was defined for method ' + $rule.Method + '(), which exists in both ' + $t1Disp + ' and ' + $t2Disp + '. Use ' + $t1Disp + '::' + $rule.Method + ' or ' + $t2Disp + '::' + $rule.Method + ' to resolve the ambiguity') $rLine
                        }
                        $origin = $matchesFound[0].Method
                        $originTrait = [string]$matchesFound[0].Trait
                    }
                    $effVis = if ($null -ne $rule.Visibility) { [string]$rule.Visibility } else { [string]$origin.Visibility }
                    $targetAliasName = if ($null -ne $rule.Alias) { [string]$rule.Alias } else { [string]$origin.Name }
                    if ($rHasFinal -and $effVis -ceq 'private' -and $targetAliasName -ine '__construct') {
                        if ($isInHoist) {
                            if (-not $state.ContainsKey('PendingHoistWarnings') -or $null -eq $state['PendingHoistWarnings']) {
                                $state['PendingHoistWarnings'] = [System.Collections.Generic.List[object]]::new()
                            }
                            [void]$state['PendingHoistWarnings'].Add([pscustomobject]@{
                                Level=[long]2; Message='Private methods cannot be final as they are never overridden by other classes'; Line=$rLine
                            })
                        } else {
                            $savedWarnLine = $state.Line
                            $state.Line = $rLine
                            try { Write-PhpDiagnostic 2 'Private methods cannot be final as they are never overridden by other classes' }
                            finally { $state.Line = $savedWarnLine }
                        }
                    }
                    if ($null -eq $rule.Alias) {
                        $modKey = $originTrait + '|' + $origin.Name
                        if ($modOverrides.ContainsKey($modKey)) {
                            $prevMod = $modOverrides[$modKey]
                            if ($null -ne $rule.Visibility) { $prevMod.Visibility = [string]$rule.Visibility }
                            if ($rHasFinal) { $prevMod.Final = $true }
                        } else {
                            $modOverrides[$modKey] = [pscustomobject]@{ Visibility=$rule.Visibility; Final=$rHasFinal }
                        }
                    } else {
                        [void]$aliasedList.Add([pscustomobject]@{
                            Method=$origin; OriginTrait=$originTrait; Alias=[string]$rule.Alias
                            Visibility=$effVis; Final=([bool]$origin.Final -or $rHasFinal)
                        })
                        $tAliSrc = if ($origin.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$origin.TraitOwner)) { [string]$origin.TraitOwner } else { $originTrait }
                        $origNm = if ($origin.PSObject.Properties['OrigMethodName'] -and -not [string]::IsNullOrEmpty([string]$origin.OrigMethodName)) { [string]$origin.OrigMethodName } else { [string]$origin.Name }
                        $traitAliases[[string]$rule.Alias] = (Format-PhpClassDisplayName $tAliSrc) + '::' + $origNm
                    }
                }
            }
            $registerConcreteOrAbstract = {
                param($methodCopy, [string]$srcTraitName)
                if ([bool]$methodCopy.Abstract) {
                    [void]$abstractRequirements.Add($methodCopy)
                    if (-not $abstractFallbacks.ContainsKey($methodCopy.Name)) {
                        $abstractFallbacks[$methodCopy.Name] = $methodCopy
                    }
                    return
                }
                if ($ownMethodNames.Contains($methodCopy.Name)) {
                    return
                }
                if ($resultMethods.ContainsKey($methodCopy.Name)) {
                    $existing = $resultMethods[$methodCopy.Name]
                    $exAst = if ($existing.PSObject.Properties['OriginAst'] -and $null -ne $existing.OriginAst) { $existing.OriginAst } else { $existing }
                    $newAst = if ($methodCopy.PSObject.Properties['OriginAst'] -and $null -ne $methodCopy.OriginAst) { $methodCopy.OriginAst } else { $methodCopy }
                    if ([object]::ReferenceEquals($exAst, $newAst) -and
                        ([string]$existing.Visibility -ceq [string]$methodCopy.Visibility) -and
                        ([bool]$existing.Final -eq [bool]$methodCopy.Final)) {
                        return
                    }
                    $exTraitDisp = Format-PhpClassDisplayName $(if ($existing.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$existing.TraitOwner)) { [string]$existing.TraitOwner } else { [string]$existing.Owner })
                    $newTraitDisp = Format-PhpClassDisplayName $(if ($methodCopy.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$methodCopy.TraitOwner)) { [string]$methodCopy.TraitOwner } else { $srcTraitName })
                    $exAppliedM = [string]$existing.Name
                    $newOrigM = if ($methodCopy.PSObject.Properties['OrigMethodName'] -and -not [string]::IsNullOrEmpty([string]$methodCopy.OrigMethodName)) { [string]$methodCopy.OrigMethodName } else { [string]$methodCopy.Name }
                    Throw-PhpStrictCompileError ('Trait method ' + $newTraitDisp + '::' + $newOrigM + ' has not been applied as ' + $ownerDisp + '::' + $methodCopy.Name + ', because of collision with ' + $exTraitDisp + '::' + $exAppliedM) $compLine
                }
                $resultMethods[$methodCopy.Name] = $methodCopy
            }
            foreach ($traitName in $uniqueUsedTraits) {
                $trait = $state.Traits[$traitName]
                foreach ($alItem in $aliasedList) {
                    if (-not (Test-PhpNameEqual ([string]$alItem.OriginTrait) $traitName)) { continue }
                    $alCopy = Copy-PhpTraitMethod $alItem.Method $alItem.Alias $alItem.Visibility ([bool]$alItem.Final)
                    & $registerConcreteOrAbstract $alCopy $alItem.OriginTrait
                }
                foreach ($method in $trait.Methods) {
                    if ($excluded.Contains(($method.Name + '|' + $traitName))) { continue }
                    $modVis = ''
                    $modFin = $false
                    $modKey = $traitName + '|' + $method.Name
                    if ($modOverrides.ContainsKey($modKey)) {
                        $mo = $modOverrides[$modKey]
                        if ($null -ne $mo.Visibility) { $modVis = [string]$mo.Visibility }
                        $modFin = [bool]$mo.Final
                    }
                    $methodCopy = Copy-PhpTraitMethod $method $method.Name $modVis $modFin
                    & $registerConcreteOrAbstract $methodCopy $traitName
                }
                foreach ($prop in $trait.Properties) {
                    $matchedCompatible = $false
                    $propSrc = if ($prop.PSObject.Properties['TraitSourceName'] -and -not [string]::IsNullOrEmpty([string]$prop.TraitSourceName)) { [string]$prop.TraitSourceName } else { $traitName }
                    foreach ($prior in $resultProperties) {
                        if ((Test-PhpRawNameEqual $prior.Name $prop.Name)) {
                            $p1SetVis = if ($prior.PSObject.Properties['SetVisibility']) { [string]$prior.SetVisibility } else { '' }
                            $p2SetVis = if ($prop.PSObject.Properties['SetVisibility']) { [string]$prop.SetVisibility } else { '' }
                            $priorTrait = if ($prior.PSObject.Properties['TraitSourceName'] -and -not [string]::IsNullOrEmpty([string]$prior.TraitSourceName)) { [string]$prior.TraitSourceName } else { [string]$prior.Owner }
                            $sameVis = ($prior.Visibility -ceq $prop.Visibility -and $p1SetVis -ceq $p2SetVis -and [bool]$prior.Static -eq [bool]$prop.Static -and [bool]$prior.Readonly -eq [bool]$prop.Readonly)
                            $sameType = Test-PhpPropertyTypesInvariant ([string]$prior.TypeName) ([string]$prop.TypeName) $ownerName $ownerName
                            $sameDef = $false
                            if ($sameVis -and $sameType) {
                                $sameDef = Test-PhpTraitDefaultExpressionsCompatible $prior.Default $priorTrait $prop.Default $propSrc
                            }
                            if ($sameVis -and $sameType -and $sameDef) {
                                $matchedCompatible = $true
                                break
                            }
                            Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $priorTrait) + ' and ' + (Format-PhpClassDisplayName $traitName) + ' define the same property ($' + $prop.Name + ') in the composition of ' + $ownerDisp + '. However, the definition differs and is considered incompatible. Class was composed') $compLine "ALL PHP: Conflicting trait property '$($prop.Name)'"
                        }
                    }
                    if (-not $matchedCompatible) {
                        $prop | Add-Member -NotePropertyName TraitSourceName -NotePropertyValue $propSrc -Force
                        [void]$resultProperties.Add($prop)
                    }
                }
                foreach ($tc in @($trait.Constants)) {
                    $tcSrc = if ($tc.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$tc.TraitOwner)) { [string]$tc.TraitOwner } else { $traitName }
                    $matchedConst = $false
                    foreach ($priorC in $resultConstants) {
                        if ((Test-PhpRawNameEqual $priorC.Name $tc.Name)) {
                            $priorCOwner = if ($priorC.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$priorC.TraitOwner)) { [string]$priorC.TraitOwner } else { $traitName }
                            if (Test-PhpTraitConstantsCompatible $priorC $priorCOwner $tc $tcSrc $ownerName) {
                                $matchedConst = $true
                                break
                            }
                            Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $priorCOwner) + ' and ' + (Format-PhpClassDisplayName $traitName) + ' define the same constant (' + $tc.Name + ') in the composition of ' + $ownerDisp + '. However, the definition differs and is considered incompatible. Class was composed') $compLine
                        }
                    }
                    if (-not $matchedConst) {
                        [void]$resultConstants.Add([pscustomobject]@{
                            Name=$tc.Name; Value=$tc.Value; Visibility=$tc.Visibility
                            Final=$(if($tc.PSObject.Properties['Final']){[bool]$tc.Final}else{$false})
                            TypeName=$(if($tc.PSObject.Properties['TypeName']){[string]$tc.TypeName}else{''})
                            Attributes=$(if($tc.PSObject.Properties['Attributes']){$tc.Attributes}else{@()})
                            Line=$(if($tc.PSObject.Properties['Line']){$tc.Line}else{$null})
                            DocComment=$(if($tc.PSObject.Properties['DocComment']){[string]$tc.DocComment}else{''})
                            TraitOwner=$tcSrc
                        })
                    }
                }
            }
            foreach ($absK in $abstractFallbacks.Keys) {
                if (-not $resultMethods.ContainsKey($absK)) {
                    $resultMethods[$absK] = $abstractFallbacks[$absK]
                }
            }
            return [pscustomobject]@{
                Methods=@($resultMethods.Values)
                AbstractRequirements=$abstractRequirements.ToArray()
                Properties=$resultProperties.ToArray()
                Constants=$resultConstants.ToArray()
                TraitAliases=$traitAliases
            }
        }
        function Test-PhpValidAutoloadClassName([string]$name) {
            if ([string]::IsNullOrEmpty($name)) { return $false }
            return ($name -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z0-9_\x80-\uffff]*(\\[A-Za-z_\x80-\uffff][A-Za-z0-9_\x80-\uffff]*)*$')
        }
        function Invoke-PhpAutoload([string]$rawName) {
            if ([string]::IsNullOrEmpty($rawName)) { return $false }
            if ($state.ParsingInternalPrelude) { return $false }
            if ($state.ContainsKey('InTypeHoist') -and [bool]$state['InTypeHoist']) { return $false }
            $clean = $rawName.TrimStart('\')
            if ($clean -ieq 'stdClass') { return $true }
            if ($phpPreludeTriggers.Contains($clean)) { Ensure-PhpPrelude }
            if ($state.Classes.ContainsKey($clean) -or $state.Interfaces.ContainsKey($clean) -or $state.Traits.ContainsKey($clean) -or $state.ClassAliases.ContainsKey($clean)) {
                return $true
            }
            if (-not (Test-PhpValidAutoloadClassName $clean)) { return $false }
            if ($null -eq $state.Autoloaders -or $state.Autoloaders.Count -eq 0) { return $false }
            if (-not $state.AutoloadInProgress.Add($clean)) { return $false }
            try {
                foreach ($loader in @($state.Autoloaders.ToArray())) {
                    if ($loader -eq '__default_spl_autoload__') {
                        Invoke-PhpDefaultSplAutoload $clean
                    } else {
                        [void](Invoke-PhpValueCallable $loader @((To-PhpBytes $clean)) '' (New-PhpInternalCallPolicy $false))
                    }
                    if ($state.Classes.ContainsKey($clean) -or $state.Interfaces.ContainsKey($clean) -or $state.Traits.ContainsKey($clean) -or $state.ClassAliases.ContainsKey($clean)) {
                        return $true
                    }
                }
            } finally {
                [void]$state.AutoloadInProgress.Remove($clean)
            }
            return ($state.Classes.ContainsKey($clean) -or $state.Interfaces.ContainsKey($clean) -or $state.Traits.ContainsKey($clean) -or $state.ClassAliases.ContainsKey($clean))
        }
        function Invoke-PhpDefaultSplAutoload([string]$className, [string]$extCsv = '') {
            $clean = $className.TrimStart('\')
            if (-not (Test-PhpValidAutoloadClassName $clean)) { return }
            $relBase = $clean.ToLowerInvariant().Replace('\', [string][IO.Path]::DirectorySeparatorChar)
            $exts = if ([string]::IsNullOrEmpty($extCsv)) { [string]$state.AutoloadExtensions } else { $extCsv }
            foreach ($extRaw in ($exts -split ',')) {
                $ext = $extRaw.Trim()
                if ($ext.Length -eq 0) { continue }
                $cand = $relBase + $ext
                $phys = Resolve-PhpLocalSourcePath $cand
                if ($null -ne $phys -and [IO.File]::Exists($phys)) {
                    $inp = Read-PhpLoadedSource $phys
                    Add-PhpIncludedSource $phys
                    $comp = Compile-PhpNestedSourceUnit $inp.Text $phys $false
                    if (-not $comp.Succeeded) { Raise-PhpLoadedCompileFailure $comp }
                    $comp | Add-Member -NotePropertyName RawSourceBytes -NotePropertyValue $inp.Bytes
                    [void](Invoke-PhpLoadedUnit $comp $false 'include' (To-PhpBytes $cand))
                    if ($state.Classes.ContainsKey($clean) -or $state.Interfaces.ContainsKey($clean) -or $state.Traits.ContainsKey($clean)) {
                        return
                    }
                }
            }
        }
        function Get-PhpClassChain([string]$className) {
            $name=Resolve-PhpClass $className
            if ($name -ieq 'stdClass') { return ,@() }
            $chain=[System.Collections.Generic.List[object]]::new()
            for ($depth=0; $depth -lt 64 -and $null -ne $name; $depth++) {
                if ($phpPreludeTriggers.Contains($name)) { Ensure-PhpPrelude }
                if (-not $state.Classes.ContainsKey($name)) {
                    [void](Invoke-PhpAutoload $name)
                }
                if (-not $state.Classes.ContainsKey($name)) {
                    Throw-PhpError 'Error' ('Class "' + $name + '" not found') "ALL PHP: Undefined class '$name'"
                }
                $item=$state.Classes[$name]
                foreach ($prior in $chain) {
                    if ((Test-PhpNameEqual $prior.Name $item.Name)) { throw 'ALL PHP: Cyclic class inheritance' }
                }
                [void]$chain.Add($item)
                $name=$item.Parent
            }
            if ($null -ne $name) { throw 'ALL PHP: Class inheritance depth exceeded' }
            return ,($chain.ToArray())
        }
        function Get-PhpInterfaceChain([string]$name) {
            $result=[System.Collections.Generic.List[object]]::new()
            $pending=[System.Collections.Generic.Queue[string]]::new()
            $seen=[System.Collections.Generic.HashSet[string]]::new(
                [AllPhp.ValidTextSymbols.Comparers]::Ascii)
            $pending.Enqueue($name)
            while ($pending.Count -gt 0) {
                $item=$pending.Dequeue()
                if ($phpPreludeTriggers.Contains($item)) { Ensure-PhpPrelude }
                if (-not $state.Interfaces.ContainsKey($item)) {
                    [void](Invoke-PhpAutoload $item)
                }
                if (-not $state.Interfaces.ContainsKey($item)) {
                    Throw-PhpError 'Error' ('Interface "' + $item + '" not found') "ALL PHP: Undefined interface '$item'"
                }
                if (-not $seen.Add($item)) { continue }
                $iface=$state.Interfaces[$item]
                [void]$result.Add($iface)
                foreach ($parent in $iface.Parents) { $pending.Enqueue($parent) }
            }
            return ,($result.ToArray())
        }
