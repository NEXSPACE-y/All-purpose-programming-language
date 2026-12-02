        function Assert-PhpStringBuiltinArity([string]$function, $arguments, [int]$minimum, [int]$maximum) {
            $actual=$arguments.Count
            if ($actual -ge $minimum -and $actual -le $maximum) { return }
            $mode=if($minimum -eq $maximum){'exactly'}elseif($actual -lt $minimum){'at least'}else{'at most'}
            $expected=if($actual -gt $maximum){$maximum}else{$minimum}
            $noun=if($expected -eq 1){'argument'}else{'arguments'}
            Throw-PhpError 'ArgumentCountError' ($function+'() expects '+$mode+' '+$expected+' '+$noun+', '+$actual+' given')
        }
        function Assert-PhpBuiltinArrayArg($value, [string]$function, [int]$number, [string]$parameter='array') {
            $v = if (Is-PhpRefCell $value) { $value.Value } else { $value }
            if (-not (Is-PhpArray $v)) {
                Throw-PhpError 'TypeError' ($function + '(): Argument #' + $number + ' ($' + $parameter + ') must be of type array, ' + (Get-PhpBuiltinTypeName $v) + ' given')
            }
            return $v
        }
        function Get-PhpGlobalMt19937 {
            $mt = $state['GlobalMt19937']
            if ($null -eq $mt) {
                $mt = [AllPhp.RandomRuntime.PhpMt19937Engine]::new()
                $state['GlobalMt19937'] = $mt
            }
            return $mt
        }
        function Get-PhpGlobalLcg {
            $lcg = $state['GlobalLcg']
            if ($null -eq $lcg) {
                $lcg = [AllPhp.RandomRuntime.PhpLcgState]::new()
                $state['GlobalLcg'] = $lcg
            }
            return $lcg
        }
        $script:ALLPhpFilterIdByName = @{
            'int' = [long]257; 'boolean' = [long]258; 'float' = [long]259
            'validate_regexp' = [long]272; 'validate_url' = [long]273; 'validate_email' = [long]274
            'validate_ip' = [long]275; 'validate_mac' = [long]276; 'validate_domain' = [long]277
            'string' = [long]513; 'stripped' = [long]513; 'encoded' = [long]514
            'special_chars' = [long]515; 'unsafe_raw' = [long]516; 'email' = [long]517
            'url' = [long]518; 'number_int' = [long]519; 'number_float' = [long]520
            'full_special_chars' = [long]522; 'add_slashes' = [long]523; 'callback' = [long]1024
        }
        $script:ALLPhpFilterNameById = @{
            [long]257 = 'int'; [long]258 = 'boolean'; [long]259 = 'float'
            [long]272 = 'validate_regexp'; [long]273 = 'validate_url'; [long]274 = 'validate_email'
            [long]275 = 'validate_ip'; [long]276 = 'validate_mac'; [long]277 = 'validate_domain'
            [long]513 = 'stripped'; [long]514 = 'encoded'
            [long]515 = 'special_chars'; [long]516 = 'unsafe_raw'; [long]517 = 'email'
            [long]518 = 'url'; [long]519 = 'number_int'; [long]520 = 'number_float'
            [long]522 = 'full_special_chars'; [long]523 = 'add_slashes'; [long]1024 = 'callback'
        }
        $script:ALLPhpFilterOrderedNames = @(
            'int','boolean','float','validate_regexp','validate_domain','validate_url','validate_email','validate_ip','validate_mac',
            'string','stripped','encoded','special_chars','full_special_chars','unsafe_raw','email','url','number_int','number_float','add_slashes','callback'
        )
        function Get-PhpFilterDebugScalarType($val) {
            if ($null -eq $val) { return 'null' }
            if ($val -is [bool]) { return 'bool' }
            if ($val -is [long]) { return 'int' }
            if ($val -is [double]) { return 'float' }
            if (Is-PhpStringValue $val) { return 'string' }
            if (Is-PhpArray $val) { return 'array' }
            if (Is-PhpObject $val) { return (Format-PhpClassDisplayName ([string]$val.Class)) }
            return (Get-PhpBuiltinTypeName $val)
        }
        $script:ALLPhpFilterOptKeys = @{}
        foreach ($fkOptName in @('flags','options','default','filter','min_range','max_range','decimal','thousand','separator','regexp')) {
            $script:ALLPhpFilterOptKeys[$fkOptName] = To-PhpKey (To-PhpBytes $fkOptName)
        }
        function Try-PhpFilterArrayField($arr, [string]$fieldName, [ref]$valOut) {
            $valOut.Value = $null
            if ($null -eq $arr -or -not (Is-PhpArray $arr)) { return $false }
            $pk = if ($script:ALLPhpFilterOptKeys.ContainsKey($fieldName)) { $script:ALLPhpFilterOptKeys[$fieldName] } else { To-PhpKey (To-PhpBytes $fieldName) }
            if (-not $arr.Items.Contains($pk)) { return $false }
            $v = $arr.Items[$pk]
            if (Is-PhpRefCell $v) { $v = $v.Value }
            $valOut.Value = $v
            return $true
        }
        function Resolve-PhpDefaultFilterSettings {
            $defName = if ($state.Ini.ContainsKey('filter.default') -and -not [string]::IsNullOrEmpty([string]$state.Ini['filter.default'])) {
                ([string]$state.Ini['filter.default']).Trim()
            } else { 'unsafe_raw' }
            $fid = if ($script:ALLPhpFilterIdByName.ContainsKey($defName)) {
                [long]$script:ALLPhpFilterIdByName[$defName]
            } elseif ($defName -ceq 'raw') {
                [long]516
            } else {
                [long]516
            }
            $dFlags = [long]0
            if ($state.Ini.ContainsKey('filter.default_flags') -and $null -ne $state.Ini['filter.default_flags']) {
                $rawFl = ([string]$state.Ini['filter.default_flags']).Trim()
                if ($rawFl.Length -gt 0) {
                    $parsedFl = [long]0
                    if ([long]::TryParse($rawFl, [ref]$parsedFl)) { $dFlags = $parsedFl }
                }
            }
            return @{ Id = $fid; Flags = $dFlags; Name = $defName }
        }
        function Invoke-PhpFilterValueToBytes($val, [string]$callerFn, [bool]$forValidation, [ref]$failReasonOut) {
            $failReasonOut.Value = ''
            if ($null -eq $val) { return [AllPhp.ByteValues.PhpBytes]::Empty }
            if ($val -is [bool]) {
                if ($val) { return (To-PhpBytes '1') }
                return [AllPhp.ByteValues.PhpBytes]::Empty
            }
            if ($val -is [long]) {
                return (To-PhpBytes ($val.ToString([System.Globalization.CultureInfo]::InvariantCulture)))
            }
            if ($val -is [double]) {
                if ([double]::IsNaN($val)) {
                    Write-PhpDiagnostic 2 'unexpected NAN value was coerced to string'
                    return (To-PhpBytes 'NAN')
                }
                return (To-PhpBytes $val)
            }
            if (Is-PhpStringValue $val) {
                return (To-PhpBytes $val)
            }
            if (Is-PhpObject $val) {
                if ($null -eq (Find-OptionalPhpMethod $val.Class '__toString')) {
                    $cDisp = Format-PhpClassDisplayName ([string]$val.Class)
                    $failReasonOut.Value = ('object of type ' + $cDisp + ' has no __toString() method')
                    return $null
                }
                return (To-PhpBytes $val)
            }
            if (Is-PhpResource $val) {
                return (To-PhpBytes $val)
            }
            $failReasonOut.Value = ('not a scalar value (got ' + (Get-PhpFilterDebugScalarType $val) + ')')
            return $null
        }
        function Test-PhpFilterRegexp([string]$rawPat, [byte[]]$subjBytes, [string]$callerFn) {
            $trimmedPat = $rawPat.TrimStart([char[]]@(' ', "`t", "`r", "`n", "`v", "`f"))
            if ($trimmedPat.Length -eq 0) {
                Write-PhpDiagnostic 2 ($callerFn + '(): Empty regular expression')
                return $false
            }
            $delim = $trimmedPat[0]
            if ($delim -cmatch '^[A-Za-z0-9\\]$' -or $delim -eq [char]0) {
                Write-PhpDiagnostic 2 ($callerFn + '(): Delimiter must not be alphanumeric, backslash, or NUL byte')
                return $false
            }
            if ($trimmedPat.Length -lt 2) {
                Write-PhpDiagnostic 2 ($callerFn + "(): No ending delimiter '$delim' found")
                return $false
            }
            $closeDelim = switch ($delim) { '(' {')'} '[' {']'} '{' {'}'} '<' {'>'} default {$delim} }
            $lastIdx = $trimmedPat.LastIndexOf($closeDelim)
            if ($lastIdx -le 0) {
                Write-PhpDiagnostic 2 ($callerFn + "(): No ending delimiter '$closeDelim' found")
                return $false
            }
            $innerPat = $trimmedPat.Substring(1, $lastIdx - 1)
            $mods = $trimmedPat.Substring($lastIdx + 1)
            $opts = [Text.RegularExpressions.RegexOptions]::None
            if ($mods.Contains('i')) { $opts = $opts -bor [Text.RegularExpressions.RegexOptions]::IgnoreCase }
            if ($mods.Contains('m')) { $opts = $opts -bor [Text.RegularExpressions.RegexOptions]::Multiline }
            if ($mods.Contains('s')) { $opts = $opts -bor [Text.RegularExpressions.RegexOptions]::Singleline }
            if ($mods.Contains('x')) { $opts = $opts -bor [Text.RegularExpressions.RegexOptions]::IgnorePatternWhitespace }
            try {
                $rxObj = [regex]::new($innerPat, $opts)
                $subjText = if ($mods.Contains('u')) { [System.Text.Encoding]::UTF8.GetString($subjBytes) } else { [System.Text.Encoding]::GetEncoding(28591).GetString($subjBytes) }
                return $rxObj.IsMatch($subjText)
            } catch {
                Write-PhpDiagnostic 2 ($callerFn + '(): Compilation failed: ' + $_.Exception.Message)
                return $false
            }
        }
        function Get-PhpFilterFailureResult([long]$flags, [bool]$hasDefault, $defaultVal, [string]$failDetail, [string]$callerFn) {
            if ($hasDefault) { return (Copy-PhpValue $defaultVal) }
            if (($flags -band [long]268435456) -ne 0) {
                if (-not $state.Classes.ContainsKey('Filter\FilterFailedException')) { Ensure-PhpPrelude }
                Throw-PhpError 'Filter\FilterFailedException' $failDetail
            }
            if (($flags -band [long]134217728) -ne 0) { return $null }
            return $false
        }
        function Invoke-PhpFilterLeaf($rawVal, [long]$filterId, [long]$flags, $optsDict, [bool]$hasDefault, $defaultVal, [string]$callerFn) {
            if ($filterId -eq [long]1024) {
                if ($null -eq $optsDict -or -not (Invoke-PhpFunctionCore 'is_callable' @($optsDict))) {
                    Throw-PhpError 'TypeError' ($callerFn + '(): Option must be a valid callback')
                }
                return (Invoke-PhpValueCallable $optsDict @($rawVal) $callerFn (New-PhpInternalCallPolicy $false))
            }

            $failReason = ''
            $inBytesObj = Invoke-PhpFilterValueToBytes $rawVal $callerFn $true ([ref]$failReason)
            if ($null -eq $inBytesObj) {
                return (Get-PhpFilterFailureResult $flags $hasDefault $defaultVal ('filter validation failed: ' + $failReason) $callerFn)
            }
            [byte[]]$inBytes = $inBytesObj.ToArray()

            $budget = if ($state.MemoryLimitBytes -lt 0) { [long]::MaxValue } else { [long][Math]::Max([long]0, [long]($state.MemoryLimitBytes - $state.MemoryBytes)) }
            $res = $null

            switch ($filterId) {
                257 { # FILTER_VALIDATE_INT
                    $hasMin = $false; $minR = [long]0
                    $hasMax = $false; $maxR = [long]0
                    $mv = $null; $xv = $null
                    if (Try-PhpFilterArrayField $optsDict 'min_range' ([ref]$mv)) {
                        if ($mv -is [long]) { $hasMin = $true; $minR = $mv }
                        elseif ($mv -is [double] -and -not [double]::IsNaN($mv) -and -not [double]::IsInfinity($mv)) { $hasMin = $true; $minR = [long]$mv }
                        elseif (Is-PhpStringValue $mv) {
                            $parsedMn = [long]0
                            if ([long]::TryParse((Get-PhpHostText $mv).Trim(), [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$parsedMn)) {
                                $hasMin = $true; $minR = $parsedMn
                            }
                        }
                    }
                    if (Try-PhpFilterArrayField $optsDict 'max_range' ([ref]$xv)) {
                        if ($xv -is [long]) { $hasMax = $true; $maxR = $xv }
                        elseif ($xv -is [double] -and -not [double]::IsNaN($xv) -and -not [double]::IsInfinity($xv)) { $hasMax = $true; $maxR = [long]$xv }
                        elseif (Is-PhpStringValue $xv) {
                            $parsedMx = [long]0
                            if ([long]::TryParse((Get-PhpHostText $xv).Trim(), [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$parsedMx)) {
                                $hasMax = $true; $maxR = $parsedMx
                            }
                        }
                    }
                    if ($rawVal -is [long]) {
                        if (($hasMin -and $rawVal -lt $minR) -or ($hasMax -and $rawVal -gt $maxR)) {
                            $res = [AllPhp.FilterRuntime.FilterResult]::Fail()
                        } else {
                            $res = [AllPhp.FilterRuntime.FilterResult]::FromInt($rawVal)
                        }
                    } else {
                        $res = [AllPhp.FilterRuntime.PhpFilterOps]::ValidateInt($inBytes, $flags, $hasMin, $minR, $hasMax, $maxR)
                    }
                }
                258 { # FILTER_VALIDATE_BOOLEAN / BOOL
                    $res = [AllPhp.FilterRuntime.PhpFilterOps]::ValidateBoolean($inBytes)
                }
                259 { # FILTER_VALIDATE_FLOAT
                    $decChar = [char]'.'
                    $thChar = [char]','
                    $hasMin = $false; $minD = 0.0
                    $hasMax = $false; $maxD = 0.0
                    $dv = $null; $tv = $null; $mv = $null; $xv = $null
                    if (Try-PhpFilterArrayField $optsDict 'decimal' ([ref]$dv)) {
                        [byte[]]$dBytes = if (Is-PhpStringValue $dv) { (To-PhpBytes $dv).ToArray() } else { [byte[]]::new(0) }
                        if ($dBytes.Length -ne 1) {
                            Throw-PhpError 'ValueError' ($callerFn + '(): "decimal" option must be one character long')
                        }
                        $decChar = [char]$dBytes[0]
                    }
                    if (Try-PhpFilterArrayField $optsDict 'thousand' ([ref]$tv)) {
                        [byte[]]$tBytes = if (Is-PhpStringValue $tv) { (To-PhpBytes $tv).ToArray() } else { [byte[]]::new(0) }
                        if ($tBytes.Length -eq 0) {
                            Throw-PhpError 'ValueError' ($callerFn + '(): "thousand" option must not be empty')
                        }
                        $thChar = [char]$tBytes[0]
                    }
                    if (Try-PhpFilterArrayField $optsDict 'min_range' ([ref]$mv)) {
                        if ($mv -is [long]) { $hasMin = $true; $minD = [double]$mv }
                        elseif ($mv -is [double]) { $hasMin = $true; $minD = $mv }
                        elseif (Is-PhpStringValue $mv) {
                            $pd = 0.0
                            if ([double]::TryParse((Get-PhpHostText $mv).Trim(), [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$pd)) {
                                $hasMin = $true; $minD = $pd
                            }
                        }
                    }
                    if (Try-PhpFilterArrayField $optsDict 'max_range' ([ref]$xv)) {
                        if ($xv -is [long]) { $hasMax = $true; $maxD = [double]$xv }
                        elseif ($xv -is [double]) { $hasMax = $true; $maxD = $xv }
                        elseif (Is-PhpStringValue $xv) {
                            $pd = 0.0
                            if ([double]::TryParse((Get-PhpHostText $xv).Trim(), [System.Globalization.NumberStyles]::Float, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$pd)) {
                                $hasMax = $true; $maxD = $pd
                            }
                        }
                    }
                    if ($rawVal -is [long] -or $rawVal -is [double]) {
                        $dvVal = [double]$rawVal
                        if ([double]::IsNaN($dvVal) -or [double]::IsInfinity($dvVal) -or ($hasMin -and $dvVal -lt $minD) -or ($hasMax -and $dvVal -gt $maxD)) {
                            $res = [AllPhp.FilterRuntime.FilterResult]::Fail()
                        } else {
                            $res = [AllPhp.FilterRuntime.FilterResult]::FromFloat($dvVal)
                        }
                    } else {
                        $res = [AllPhp.FilterRuntime.PhpFilterOps]::ValidateFloat($inBytes, $flags, $decChar, $thChar, $hasMin, $minD, $hasMax, $maxD)
                    }
                }
                272 { # FILTER_VALIDATE_REGEXP
                    $rxVal = $null
                    if (-not (Try-PhpFilterArrayField $optsDict 'regexp' ([ref]$rxVal))) {
                        Throw-PhpError 'ValueError' ($callerFn + '(): "regexp" option is missing')
                    }
                    $rxStr = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $rxVal $callerFn 3 'options')
                    if (Test-PhpFilterRegexp $rxStr $inBytes $callerFn) {
                        $res = [AllPhp.FilterRuntime.FilterResult]::FromBytes($inBytes)
                    } else {
                        $res = [AllPhp.FilterRuntime.FilterResult]::Fail()
                    }
                }
                273 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::ValidateUrl($inBytes, $flags) }
                274 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::ValidateEmail($inBytes, $flags) }
                275 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::ValidateIp($inBytes, $flags) }
                276 {
                    $hasSep = $false; $sepB = [byte]0
                    $sv = $null
                    if (Try-PhpFilterArrayField $optsDict 'separator' ([ref]$sv)) {
                        [byte[]]$sBytes = if (Is-PhpStringValue $sv) { (To-PhpBytes $sv).ToArray() } else { [byte[]]::new(0) }
                        if ($sBytes.Length -ne 1) {
                            Throw-PhpError 'ValueError' ($callerFn + '(): "separator" option must be one character long')
                        }
                        $hasSep = $true; $sepB = $sBytes[0]
                    }
                    $res = [AllPhp.FilterRuntime.PhpFilterOps]::ValidateMac($inBytes, $hasSep, $sepB)
                }
                277 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::ValidateDomain($inBytes, $flags) }
                513 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::SanitizeString($inBytes, $flags, $budget) }
                514 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::SanitizeEncoded($inBytes, $flags, $budget) }
                515 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::SanitizeSpecialChars($inBytes, $flags, $budget) }
                516 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::SanitizeUnsafeRaw($inBytes, $flags, $budget) }
                517 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::SanitizeEmail($inBytes) }
                518 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::SanitizeUrl($inBytes) }
                519 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::SanitizeNumberInt($inBytes) }
                520 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::SanitizeNumberFloat($inBytes, $flags) }
                522 {
                    $defCs = if ($state.Ini.ContainsKey('default_charset') -and -not [string]::IsNullOrEmpty([string]$state.Ini['default_charset'])) { [string]$state.Ini['default_charset'] } else { 'UTF-8' }
                    $isUtf8 = -not ($defCs -imatch '^(cp1252|windows-1252|iso-8859-1|iso8859-1|latin1)$')
                    $res = [AllPhp.FilterRuntime.PhpFilterOps]::SanitizeFullSpecialChars($inBytes, $flags, $isUtf8, $budget)
                }
                523 { $res = [AllPhp.FilterRuntime.PhpFilterOps]::SanitizeAddSlashes($inBytes, $budget) }
                default { $res = [AllPhp.FilterRuntime.FilterResult]::Fail() }
            }

            if ($res.Kind -eq 8) {
                $limB = [long]$state.MemoryLimitBytes
                Throw-PhpRuntimeFatalError ('Allowed memory size of ' + $limB + ' bytes exhausted (tried to allocate ' + $res.NeededBytes + ' bytes)')
            }
            if ($res.Kind -eq 6) { Throw-PhpError 'ValueError' ($callerFn + '(): ' + $res.ErrorMessage) }
            if ($res.Kind -eq 1) { return [AllPhp.ByteValues.PhpBytes]::FromBytes($res.BytesVal) }
            if ($res.Kind -eq 2) { return [long]$res.IntVal }
            if ($res.Kind -eq 3) { return [double]$res.FloatVal }
            if ($res.Kind -eq 4) { return [bool]$res.BoolVal }
            if ($res.Kind -eq 5) { return $null }

            $fName = if ($script:ALLPhpFilterNameById.ContainsKey($filterId)) { $script:ALLPhpFilterNameById[$filterId] } else { [string]$filterId }
            $inPreview = [System.Text.Encoding]::GetEncoding(28591).GetString($inBytes)
            return (Get-PhpFilterFailureResult $flags $hasDefault $defaultVal ("filter validation failed: filter $fName not satisfied by '$inPreview'") $callerFn)
        }
        function Invoke-PhpFilterRecurse($val, [long]$filterId, [long]$flags, $optsDict, [bool]$hasDefault, $defaultVal, [string]$callerFn, [bool]$allowImplicitArray = $false) {
            $childFlags = $flags -band (-bnot ([long]16777216 -bor [long]67108864))
            if (Is-PhpRefCell $val) {
                $inner = $val.Value
                if (Is-PhpArray $inner) {
                    if ($filterId -eq [long]1024) {
                        if (($flags -band [long]33554432) -ne 0) {
                            return (Get-PhpFilterFailureResult $flags $hasDefault $defaultVal 'filter validation failed: not a scalar value (got an array)' $callerFn)
                        }
                    } elseif (-not $allowImplicitArray -and ($flags -band ([long]16777216 -bor [long]67108864)) -eq 0) {
                        return (Get-PhpFilterFailureResult $flags $hasDefault $defaultVal 'filter validation failed: not a scalar value (got an array)' $callerFn)
                    }
                    $newArr = New-PhpArray
                    foreach ($ak in @($inner.Items.Keys)) {
                        $subRes = Invoke-PhpFilterRecurse $inner.Items[$ak] $filterId $childFlags $optsDict $hasDefault $defaultVal $callerFn $true
                        $inner.Items[$ak] = $subRes
                        Set-PhpArrayItem $newArr (Get-PhpKeyValue $ak) $subRes $false
                    }
                    return $val
                }
            }
            $uVal = if (Is-PhpRefCell $val) { $val.Value } else { $val }
            if (Is-PhpArray $uVal) {
                if ($filterId -eq [long]1024) {
                    if (($flags -band [long]33554432) -ne 0) {
                        return (Get-PhpFilterFailureResult $flags $hasDefault $defaultVal 'filter validation failed: not a scalar value (got an array)' $callerFn)
                    }
                } elseif (-not $allowImplicitArray -and ($flags -band ([long]16777216 -bor [long]67108864)) -eq 0) {
                    return (Get-PhpFilterFailureResult $flags $hasDefault $defaultVal 'filter validation failed: not a scalar value (got an array)' $callerFn)
                }
                $outArr = New-PhpArray
                foreach ($ak in @($uVal.Items.Keys)) {
                    $elem = $uVal.Items[$ak]
                    $subRes = Invoke-PhpFilterRecurse $elem $filterId $childFlags $optsDict $hasDefault $defaultVal $callerFn $true
                    Set-PhpArrayItem $outArr (Get-PhpKeyValue $ak) $subRes $false
                }
                return $outArr
            }
            if (($flags -band [long]16777216) -ne 0) {
                $gotT = Get-PhpFilterDebugScalarType $uVal
                return (Get-PhpFilterFailureResult $flags $hasDefault $defaultVal ("filter validation failed: not an array (got $gotT)") $callerFn)
            }
            $leafRes = Invoke-PhpFilterLeaf $uVal $filterId $childFlags $optsDict $hasDefault $defaultVal $callerFn
            if (($flags -band [long]67108864) -ne 0) {
                $wrapped = New-PhpArray
                Set-PhpArrayItem $wrapped $null $leafRes $true
                return $wrapped
            }
            return $leafRes
        }
        function Parse-PhpFilterOptionsArg($optionsArg, [long]$filterId, [string]$callerFn, [int]$optParamNum) {
            $uOpt = if (Is-PhpRefCell $optionsArg) { $optionsArg.Value } else { $optionsArg }
            $flags = [long]0
            $optsDict = $null
            $hasDefault = $false
            $defaultVal = $null
            if ($null -eq $uOpt) {
                $flags = [long]0
            } elseif (Is-PhpArray $uOpt) {
                $fv = $null
                if (Try-PhpFilterArrayField $uOpt 'flags' ([ref]$fv)) {
                    if ($null -ne $fv) { $flags = ConvertTo-PhpBuiltinInteger $fv $callerFn $optParamNum 'options' }
                }
                $ov = $null
                if (Try-PhpFilterArrayField $uOpt 'options' ([ref]$ov)) {
                    if ($filterId -eq [long]1024) {
                        $optsDict = $ov
                    } elseif (Is-PhpArray $ov) {
                        $optsDict = $ov
                        $dv = $null
                        if (Try-PhpFilterArrayField $ov 'default' ([ref]$dv)) {
                            $hasDefault = $true
                            $defaultVal = $dv
                        }
                    }
                }
            } else {
                $flags = ConvertTo-PhpBuiltinInteger $uOpt $callerFn $optParamNum 'options'
            }
            if ((($flags -band [long]134217728) -ne 0) -and (($flags -band [long]268435456) -ne 0)) {
                Throw-PhpError 'ValueError' ($callerFn + '(): Argument #' + $optParamNum + ' ($options) cannot use both FILTER_NULL_ON_FAILURE and FILTER_THROW_ON_FAILURE')
            }
            return @{ Flags = $flags; OptsDict = $optsDict; HasDefault = $hasDefault; DefaultVal = $defaultVal }
        }
        function Invoke-PhpFilterVarCore($val, [long]$filterId, $optionsArg, [string]$callerFn, [int]$optParamNum, [bool]$isInput, [bool]$inputExists, [string]$inputVarName) {
            $parsed = Parse-PhpFilterOptionsArg $optionsArg $filterId $callerFn $optParamNum
            $flags = $parsed.Flags
            $optsDict = $parsed.OptsDict
            $hasDefault = $parsed.HasDefault
            $defaultVal = $parsed.DefaultVal

            if ($isInput -and -not $inputExists) {
                if ($hasDefault) { return (Copy-PhpValue $defaultVal) }
                if (($flags -band [long]268435456) -ne 0) {
                    if (-not $state.Classes.ContainsKey('Filter\FilterFailedException')) { Ensure-PhpPrelude }
                    Throw-PhpError 'Filter\FilterFailedException' ("input value '$inputVarName' not found")
                }
                if (($flags -band [long]134217728) -ne 0) { return $false }
                return $null
            }
            if (-not $script:ALLPhpFilterNameById.ContainsKey($filterId)) {
                Write-PhpDiagnostic 2 ($callerFn + '(): Unknown filter with ID ' + $filterId)
                return $false
            }
            return (Invoke-PhpFilterRecurse $val $filterId $flags $optsDict $hasDefault $defaultVal $callerFn $false)
        }
        function Get-PhpRawInputSourceArray([long]$inputType, [string]$callerFn) {
            $rawMap = if ($state.ContainsKey('FilterInputRaw')) { $state['FilterInputRaw'] } else { $null }
            switch ($inputType) {
                0 { if ($null -ne $rawMap -and $rawMap.ContainsKey('_POST')) { return $rawMap['_POST'] }; return $state.Globals['_POST'] }
                1 { if ($null -ne $rawMap -and $rawMap.ContainsKey('_GET')) { return $rawMap['_GET'] }; return $state.Globals['_GET'] }
                2 { if ($null -ne $rawMap -and $rawMap.ContainsKey('_COOKIE')) { return $rawMap['_COOKIE'] }; return $state.Globals['_COOKIE'] }
                4 { if ($null -ne $rawMap -and $rawMap.ContainsKey('_ENV')) { return $rawMap['_ENV'] }; return $state.Globals['_ENV'] }
                5 { if ($null -ne $rawMap -and $rawMap.ContainsKey('_SERVER')) { return $rawMap['_SERVER'] }; return $state.Globals['_SERVER'] }
                default {
                    $pName = if ($callerFn -ceq 'filter_has_var') { 'input_type' } else { 'type' }
                    Throw-PhpError 'ValueError' ($callerFn + '(): Argument #1 ($' + $pName + ') must be an INPUT_* constant')
                }
            }
        }
        function Invoke-PhpFilterArrayCore($srcArr, $optionsArg, [bool]$addEmpty, [string]$callerFn, [bool]$isInput) {
            $uOpt = if (Is-PhpRefCell $optionsArg) { $optionsArg.Value } else { $optionsArg }
            if (-not (Is-PhpArray $uOpt)) {
                if ($uOpt -is [long]) {
                    $fid = [long]$uOpt
                } elseif ((Is-PhpStringValue $uOpt) -and ((Get-PhpHostText $uOpt) -match '^\s*[+-]?\d+\s*$')) {
                    $fid = [long](Get-PhpHostText $uOpt).Trim()
                } else {
                    $actualT = Get-PhpFilterDebugScalarType $uOpt
                    Throw-PhpError 'TypeError' ($callerFn + '(): Argument #2 ($options) must be of type array|int, ' + $actualT + ' given')
                }
                if (-not $script:ALLPhpFilterNameById.ContainsKey($fid)) {
                    Write-PhpDiagnostic 2 ($callerFn + '(): Unknown filter with ID ' + $fid)
                    return $false
                }
                if ($null -eq $srcArr -or $srcArr.Items.Count -eq 0) {
                    if ($isInput) { return $null }
                    return (New-PhpArray)
                }
                $outArr = New-PhpArray
                foreach ($sk in @($srcArr.Items.Keys)) {
                    $el = $srcArr.Items[$sk]
                    $elRes = Invoke-PhpFilterRecurse $el $fid ([long]0) $null $false $null $callerFn $true
                    Set-PhpArrayItem $outArr (Get-PhpKeyValue $sk) $elRes $false
                }
                return $outArr
            }

            $isEmptySrc = ($null -eq $srcArr -or $srcArr.Items.Count -eq 0)
            $outArr = New-PhpArray
            foreach ($dk in @($uOpt.Items.Keys)) {
                $dkStr = Get-PhpKeyHostText $dk
                if ($dkStr.Length -eq 0) {
                    Throw-PhpError 'ValueError' ($callerFn + '(): Argument #2 ($options) cannot contain empty keys')
                }
                $dkKey = Get-PhpKeyValue $dk
                $spec = $uOpt.Items[$dk]; if (Is-PhpRefCell $spec) { $spec = $spec.Value }
                $fid = [long]516
                $flags = [long]0
                $optsDict = $null
                $hasDefault = $false
                $defaultVal = $null

                if (Is-PhpArray $spec) {
                    $fv = $null
                    if (Try-PhpFilterArrayField $spec 'filter' ([ref]$fv)) {
                        if ($fv -is [long] -or $fv -is [double] -or ((Is-PhpStringValue $fv) -and ((Get-PhpHostText $fv) -match '^-?\d+$'))) {
                            $fid = To-PhpInt $fv
                        } else {
                            $fid = [long]516
                        }
                    }
                    $pSpec = Parse-PhpFilterOptionsArg $spec $fid $callerFn 2
                    $flags = $pSpec.Flags
                    $optsDict = $pSpec.OptsDict
                    $hasDefault = $pSpec.HasDefault
                    $defaultVal = $pSpec.DefaultVal
                } else {
                    if ($spec -is [long]) { $fid = $spec }
                    elseif ($spec -is [double]) { $fid = [long]$spec }
                    elseif ((Is-PhpStringValue $spec) -and ((Get-PhpHostText $spec) -match '^\s*[+-]?\d+\s*$')) { $fid = [long](Get-PhpHostText $spec).Trim() }
                    else { $fid = [long]0 }
                }

                $exists = (-not $isEmptySrc) -and $srcArr.Items.Contains($dk)
                if (-not $exists) {
                    if ($hasDefault) {
                        Set-PhpArrayItem $outArr $dkKey (Copy-PhpValue $defaultVal) $false
                    } elseif ($addEmpty) {
                        Set-PhpArrayItem $outArr $dkKey $null $false
                    }
                    continue
                }

                $rawEl = $srcArr.Items[$dk]
                if (-not $script:ALLPhpFilterNameById.ContainsKey($fid)) {
                    Write-PhpDiagnostic 2 ($callerFn + '(): Unknown filter with ID ' + $fid)
                    Set-PhpArrayItem $outArr $dkKey (Copy-PhpValue $rawEl) $false
                    continue
                }
                $elRes = Invoke-PhpFilterRecurse $rawEl $fid $flags $optsDict $hasDefault $defaultVal $callerFn $false
                Set-PhpArrayItem $outArr $dkKey $elRes $false
            }
            if ($isInput -and $isEmptySrc) { return $null }
            return $outArr
        }
        function ConvertTo-PhpBuiltinBytes($value, [string]$function, [int]$number, [string]$parameter, [string]$accepted='string') {
            if (Is-PhpRefCell $value) { $value=$value.Value }
            if((Get-PhpBuiltinCallPolicy).ArgumentStrict-and-not(Is-PhpStringValue $value)){Throw-PhpBuiltinStrictTypeError $value $function $number $parameter $accepted}
            if ($null -eq $value) {
                Write-PhpDiagnostic 8192 ($function+'(): Passing null to parameter #'+$number+' ($'+$parameter+') of type '+$accepted+' is deprecated')
                return [AllPhp.ByteValues.PhpBytes]::Empty
            }
            if ((Is-PhpStringValue $value) -or (Is-PhpNum $value) -or $value -is [bool]) { return (To-PhpBytes $value) }
            if ((Is-PhpObject $value) -and $null -ne (Find-OptionalPhpMethod $value.Class '__toString')) { return (To-PhpBytes $value) }
            Throw-PhpError 'TypeError' ($function+'(): Argument #'+$number+' ($'+$parameter+') must be of type '+$accepted+', '+(Get-PhpBuiltinTypeName $value)+' given')
        }
        function ConvertTo-PhpBuiltinInteger($value, [string]$function, [int]$number, [string]$parameter, [bool]$nullable=$false) {
            if (Is-PhpRefCell $value) { $value=$value.Value }
            if ($value -is [long]) { return $value }
            $expectedTypeName = if ($nullable) { '?int' } else { 'int' }
            if((Get-PhpBuiltinCallPolicy).ArgumentStrict){Throw-PhpBuiltinStrictTypeError $value $function $number $parameter $expectedTypeName}
            if ($null -eq $value) {
                if ($nullable) { return [long]0 }
                Write-PhpDiagnostic 8192 ($function+'(): Passing null to parameter #'+$number+' ($'+$parameter+') of type int is deprecated')
                return [long]0
            }
            if ($value -is [bool]) { if($value){return [long]1};return [long]0 }
            $numeric=$null;$fromString=Is-PhpStringValue $value
            if ($fromString) { $numeric=ConvertFrom-PhpNumericString $value $false }
            elseif ($value -is [double]) { $numeric=$value }
            if ($null -ne $numeric) {
                if ($numeric -is [long]) { return $numeric }
                if (-not [double]::IsNaN($numeric) -and -not [double]::IsInfinity($numeric) -and
                    $numeric -ge -9223372036854775808.0 -and $numeric -lt 9223372036854775808.0) {
                    $integer=To-PhpInt $numeric
                    if ([double]$integer -ne $numeric) {
                        $shown=if($fromString){'float-string "'+(Get-PhpHostText (To-PhpBytes $value))+'"'}else{'float '+(Format-PhpFloat $numeric 14)}
                        Write-PhpDiagnostic 8192 ('Implicit conversion from '+$shown+' to int loses precision')
                    }
                    return [long]$integer
                }
            }
            Throw-PhpError 'TypeError' ($function+'(): Argument #'+$number+' ($'+$parameter+') must be of type '+$expectedTypeName+', '+(Get-PhpBuiltinTypeName $value)+' given')
        }
        function Test-PhpBytesAt($haystack, $needle, [long]$position) {
            if ($position -lt 0 -or $position -gt $haystack.Length -or $needle.Length -gt $haystack.Length-$position) { return $false }
            return $haystack.Slice($position,$needle.Length).Equals($needle)
        }
        function Find-PhpBytes($haystack, $needle, [long]$start) {
            if ($start -lt 0 -or $start -gt $haystack.Length) { throw 'ALL PHP byte builtin: invalid internal search start' }
            if ($needle.Length -eq 0) { return [long]$start }
            if ($needle.Length -gt $haystack.Length-$start) { return [long]-1 }
            $first=[byte]$needle.GetByte(0);$buffer=[byte[]]::new(65536)
            $last=[long]($haystack.Length-$needle.Length);$position=[long]$start
            while ($position -le $last) {
                $count=[int][Math]::Min([long]65536,$last-$position+1)
                $haystack.CopyTo($position,$buffer,0,$count);$cursor=0
                while ($cursor -lt $count) {
                    $found=[Array]::IndexOf($buffer,$first,[int]$cursor,[int]($count-$cursor))
                    if ($found -lt 0) { break }
                    $absolute=[long]($position+$found)
                    if (Test-PhpBytesAt $haystack $needle $absolute) { return $absolute }
                    $cursor=$found+1
                }
                $position+=$count
            }
            return [long]-1
        }
        function New-PhpTrimMask($characters, [bool]$hasCharacters) {
            $mask=[bool[]]::new(256)
            if (-not $hasCharacters) { foreach($b in @(0,9,10,11,13,32)){$mask[$b]=$true};return ,$mask }
            $length=$characters.Length
            for($i=[long]0;$i -lt $length;$i++) {
                $byte=[int]$characters.GetByte($i)
                if($i+3 -lt $length -and $characters.GetByte($i+1)-eq46 -and $characters.GetByte($i+2)-eq46 -and $byte-le$characters.GetByte($i+3)) {
                    $end=[int]$characters.GetByte($i+3)
                    for($b=$byte;$b-le$end;$b++){$mask[$b]=$true}
                    $i+=3;continue
                }
                $mask[$byte]=$true
                if($byte-eq46 -and $i+1-lt$length -and $characters.GetByte($i+1)-eq46) {
                    $detail=''
                    if($i-eq0){$detail=", no character to the left of '..'"}
                    elseif($i+2-ge$length){$detail=", no character to the right of '..'"}
                    elseif($characters.GetByte($i-1)-gt$characters.GetByte($i+2)){$detail=", '..'-range needs to be incrementing"}
                    Write-PhpDiagnostic 2 ("trim(): Invalid '..'-range"+$detail)
                    $i++
                }
            }
            return ,$mask
        }
        function Trim-PhpBytes($value, $mask) {
            $start=[long]0;$end=[long]$value.Length;$buffer=[byte[]]::new(65536)
            while($start-lt$end) {
                $count=[int][Math]::Min([long]65536,$end-$start);$value.CopyTo($start,$buffer,0,$count);$i=0
                while($i-lt$count -and $mask[[int]$buffer[$i]]){$i++}
                $start+=$i;if($i-lt$count){break}
            }
            while($end-gt$start) {
                $count=[int][Math]::Min([long]65536,$end-$start);$value.CopyTo($end-$count,$buffer,0,$count);$i=$count-1
                while($i-ge0 -and $mask[[int]$buffer[$i]]){$i--}
                $end-=($count-1-$i);if($i-ge0){break}
            }
            return $value.Slice($start,$end-$start)
        }
        function Replace-PhpByteSequence($subject, $needle, $replacement, $countOut = $null) {
            if ($needle.Length-eq0) { return $subject }
            [string]$sTxt = $null; [string]$nTxt = $null; [string]$rTxt = $null
            if ($subject.TryDecodeUtf8([ref]$sTxt) -and $needle.TryDecodeUtf8([ref]$nTxt) -and $replacement.TryDecodeUtf8([ref]$rTxt)) {
                if ($sTxt.IndexOf($nTxt, [StringComparison]::Ordinal) -lt 0) { return $subject }
                if ($null -ne $countOut) {
                    $cPos = 0
                    while ($true) {
                        $fIdx = $sTxt.IndexOf($nTxt, $cPos, [StringComparison]::Ordinal)
                        if ($fIdx -lt 0) { break }
                        $countOut.Value = [long]$countOut.Value + 1
                        $cPos = $fIdx + $nTxt.Length
                    }
                }
                return [AllPhp.ByteValues.PhpBytes]::FromUtf8($sTxt.Replace($nTxt, $rTxt))
            }
            $builder=[AllPhp.ByteValues.PhpByteBuilder]::new();$start=[long]0
            while($start-le$subject.Length) {
                $found=Find-PhpBytes $subject $needle $start
                if($found-lt0){$builder.Append($subject.Slice($start,$null));break}
                if ($null -ne $countOut) { $countOut.Value = [long]$countOut.Value + 1 }
                $builder.Append($subject.Slice($start,$found-$start));$builder.Append($replacement)
                $start=$found+$needle.Length
            }
            return $builder.ToPhpBytes()
        }
        function Invoke-PhpByteReplace($search, $replace, $subject, $countOut = $null) {
            $searchArray=Is-PhpArray $search;$replaceArray=Is-PhpArray $replace
            if(-not $searchArray -and $replaceArray) {
                Throw-PhpError 'TypeError' 'str_replace(): Argument #2 ($replace) must be of type string when argument #1 ($search) is a string'
            }
            $subjectArray=Is-PhpArray $subject
            if (-not $searchArray -and -not $replaceArray -and -not $subjectArray) {
                $nb = ConvertTo-PhpBuiltinBytes $search 'str_replace' 1 'search' 'array|string'
                $rb = ConvertTo-PhpBuiltinBytes $replace 'str_replace' 2 'replace' 'array|string'
                $sb = ConvertTo-PhpBuiltinBytes $subject 'str_replace' 3 'subject' 'array|string'
                if ($nb.Length -eq 0 -or (Find-PhpBytes $sb $nb 0) -lt 0) { return $sb }
                return (Replace-PhpByteSequence $sb $nb $rb $countOut)
            }
            $needles=[Collections.Generic.List[object]]::new();$replacements=[Collections.Generic.List[object]]::new()
            if($searchArray){foreach($k in $search.Items.Keys){[void]$needles.Add((To-PhpBytes $search.Items[$k]))}}
            else{[void]$needles.Add((ConvertTo-PhpBuiltinBytes $search 'str_replace' 1 'search' 'array|string'))}
            if($replaceArray){foreach($k in $replace.Items.Keys){[void]$replacements.Add((To-PhpBytes $replace.Items[$k]))}}
            else{[void]$replacements.Add((ConvertTo-PhpBuiltinBytes $replace 'str_replace' 2 'replace' 'array|string'))}
            if($subjectArray){$out=New-PhpArray;$keys=@($subject.Items.Keys)}else{$keys=@($null)}
            foreach($key in $keys) {
                $entry=if($subjectArray){To-PhpBytes $subject.Items[$key]}else{ConvertTo-PhpBuiltinBytes $subject 'str_replace' 3 'subject' 'array|string'}
                for($i=0;$i-lt$needles.Count;$i++) {
                    $replacement=if(-not$replaceArray){$replacements[0]}elseif($i-lt$replacements.Count){$replacements[$i]}else{[AllPhp.ByteValues.PhpBytes]::Empty}
                    $entry=Replace-PhpByteSequence $entry $needles[$i] $replacement $countOut
                }
                if($subjectArray){Set-PhpArrayItem $out (Get-PhpKeyValue $key) $entry $false}else{return $entry}
            }
            return $out
        }
        function Register-PhpOpenResource($resObj) {
            if ($null -eq $state -or $null -eq $resObj) { return $resObj }
            if (-not $state.ContainsKey('OpenResources') -or $null -eq $state['OpenResources']) {
                $state['OpenResources'] = [System.Collections.Generic.List[object]]::new()
            }
            [void]$state['OpenResources'].Add($resObj)
            return $resObj
        }
        function New-PhpResourceId {
            $state['ResourceSeq'] = [long]$state['ResourceSeq'] + 1
            return [long]$state['ResourceSeq']
        }
        function Get-PhpCwd {
            if ($state.ContainsKey('Cwd') -and -not [string]::IsNullOrEmpty([string]$state['Cwd'])) {
                return [string]$state['Cwd']
            }
            return [Environment]::CurrentDirectory
        }
        function Get-PhpCanonicalPath([string]$rawPath, [string]$baseDir = $null) {
            $sep = [IO.Path]::DirectorySeparatorChar
            $base = if (-not [string]::IsNullOrEmpty($baseDir)) { $baseDir } else { Get-PhpCwd }
            $p = $rawPath.Replace('/', $sep)
            if ([IO.Path]::PathSeparator -ceq ';') {
                if ($p.Length -ge 1 -and $p[0] -eq $sep -and -not ($p.Length -ge 2 -and $p[1] -eq $sep)) {
                    $root = [IO.Path]::GetPathRoot($base)
                    $combined = $root + $p.Substring(1)
                } elseif ([IO.Path]::IsPathRooted($p)) {
                    $combined = $p
                } else {
                    $combined = [IO.Path]::Combine($base, $p)
                }
            } else {
                $combined = if ([IO.Path]::IsPathRooted($p)) { $p } else { [IO.Path]::Combine($base, $p) }
            }
            $full = $null
            try {
                $full = [IO.Path]::GetFullPath($combined)
            } catch {
                $parts = [System.Collections.Generic.List[string]]::new()
                foreach ($seg in $combined.Split([char[]]@('\','/'))) {
                    if ($seg -ceq '' -or $seg -ceq '.') { continue }
                    if ($seg -ceq '..') { if ($parts.Count -gt 1) { $parts.RemoveAt($parts.Count - 1) } }
                    else { [void]$parts.Add($seg) }
                }
                $full = ($parts -join $sep)
            }
            $rootFull = [IO.Path]::GetPathRoot($full)
            if (-not [string]::IsNullOrEmpty($rootFull) -and $full.Length -gt $rootFull.Length) {
                $full = $full.TrimEnd([char[]]@('\','/'))
            }
            return $full
        }
        function Test-PhpPathWithinBase([string]$targetNorm, [string]$baseNorm) {
            $cmp = if ([IO.Path]::PathSeparator -ceq ';') { [System.StringComparison]::OrdinalIgnoreCase } else { [System.StringComparison]::Ordinal }
            $baseRoot = [IO.Path]::GetPathRoot($baseNorm)
            if (-not [string]::IsNullOrEmpty($baseRoot) -and $baseNorm.Length -eq $baseRoot.Length) {
                return $targetNorm.StartsWith($baseNorm, $cmp)
            }
            if ($targetNorm.Equals($baseNorm, $cmp)) { return $true }
            $prefix = $baseNorm + [IO.Path]::DirectorySeparatorChar
            return $targetNorm.StartsWith($prefix, $cmp)
        }
        function Initialize-PhpOpenBasedir([string]$spec, [bool]$isStartup) {
            $hasExisting = ($state.ContainsKey('OpenBasedirDynamicDot') -and [bool]$state['OpenBasedirDynamicDot']) -or
                           ($state.ContainsKey('OpenBasedirEntries') -and $null -ne $state['OpenBasedirEntries'] -and $state['OpenBasedirEntries'].Count -gt 0)
            if ([string]::IsNullOrWhiteSpace($spec)) {
                if ($hasExisting) { return $false }
                $state['OpenBasedirEntries'] = $null
                $state['OpenBasedirDisplay'] = ''
                $state['OpenBasedirDynamicDot'] = $false
                return $true
            }
            $rawEntries = $spec.Split([IO.Path]::PathSeparator)
            $newEntries = [System.Collections.Generic.List[string]]::new()
            $dynDot = $false
            foreach ($ent in $rawEntries) {
                $te = $ent.Trim()
                if ($te.Length -eq 0) { continue }
                if ($isStartup -and $te -ceq '.') {
                    $dynDot = $true
                    continue
                }
                $canon = Get-PhpCanonicalPath $te
                if ($hasExisting) {
                    $ok = $false
                    if ([bool]$state['OpenBasedirDynamicDot']) {
                        if (Test-PhpPathWithinBase $canon (Get-PhpCanonicalPath (Get-PhpCwd))) { $ok = $true }
                    }
                    if (-not $ok -and $null -ne $state['OpenBasedirEntries']) {
                        foreach ($curBase in $state['OpenBasedirEntries']) {
                            if (Test-PhpPathWithinBase $canon $curBase) { $ok = $true; break }
                        }
                    }
                    if (-not $ok) { return $false }
                }
                [void]$newEntries.Add($canon)
            }
            $state['OpenBasedirDynamicDot'] = $dynDot
            $state['OpenBasedirEntries'] = $newEntries
            if ($isStartup) {
                $state['OpenBasedirDisplay'] = $spec
            } else {
                $state['OpenBasedirDisplay'] = ($newEntries -join [IO.Path]::PathSeparator)
            }
            return $true
        }
        function Test-PhpOpenBasedir([string]$rawPath, [string]$caller, [bool]$emitWarning = $true, [string]$diagPath = '') {
            $maxPathLen = if ([IO.Path]::PathSeparator -ceq ';') { [long]2048 } else { [long]4096 }
            if ($rawPath.Length -ge $maxPathLen) {
                if ($emitWarning) {
                    Write-PhpDiagnostic 2 ($caller + '(): File name is longer than the maximum allowed path length on this platform (' + $maxPathLen + '): ' + $rawPath)
                }
                return $false
            }
            $hasOb = ($state.ContainsKey('OpenBasedirDynamicDot') -and [bool]$state['OpenBasedirDynamicDot']) -or
                     ($state.ContainsKey('OpenBasedirEntries') -and $null -ne $state['OpenBasedirEntries'] -and $state['OpenBasedirEntries'].Count -gt 0)
            if (-not $hasOb) { return $true }
            $canon = Get-PhpCanonicalPath $rawPath
            if ($canon.Length -ge $maxPathLen) {
                if ($emitWarning) {
                    Write-PhpDiagnostic 2 ($caller + '(): File name is longer than the maximum allowed path length on this platform (' + $maxPathLen + '): ' + $rawPath)
                }
                return $false
            }
            if ([bool]$state['OpenBasedirDynamicDot']) {
                if (Test-PhpPathWithinBase $canon (Get-PhpCanonicalPath (Get-PhpCwd))) { return $true }
            }
            if ($null -ne $state['OpenBasedirEntries']) {
                foreach ($baseEnt in $state['OpenBasedirEntries']) {
                    if (Test-PhpPathWithinBase $canon $baseEnt) { return $true }
                }
            }
            if ($emitWarning) {
                $shown = if (-not [string]::IsNullOrEmpty($diagPath)) { $diagPath } else { $rawPath }
                Write-PhpDiagnostic 2 ($caller + '(): open_basedir restriction in effect. File(' + $shown + ') is not within the allowed path(s): (' + [string]$state['OpenBasedirDisplay'] + ')')
            }
            return $false
        }
        function Resolve-PhpFilesystemPath([string]$rawPath, [bool]$forWrite = $false) {
            if (-not $forWrite -and $rawPath -ceq [string]$state.ScriptName -and -not (Test-Path -LiteralPath $rawPath -PathType Leaf) -and
                $rawPath.EndsWith('.php', [System.StringComparison]::OrdinalIgnoreCase)) {
                $phptSame = [IO.Path]::ChangeExtension($rawPath, '.phpt')
                if (Test-Path -LiteralPath $phptSame -PathType Leaf) { return $phptSame }
                $phptCwd = [IO.Path]::GetFileNameWithoutExtension($rawPath) + '.phpt'
                if (Test-Path -LiteralPath $phptCwd -PathType Leaf) { return $phptCwd }
            }
            if ([IO.Path]::PathSeparator -ceq ';' -and $rawPath.Length -ge 1 -and ($rawPath[0] -eq '/' -or $rawPath[0] -eq '\') -and -not ($rawPath.Length -ge 2 -and ($rawPath[1] -eq '/' -or $rawPath[1] -eq '\'))) {
                $rootD = [IO.Path]::GetPathRoot((Get-PhpCwd))
                return ($rootD + $rawPath.Substring(1).Replace('/', '\'))
            }
            if ([IO.Path]::IsPathRooted($rawPath)) { return $rawPath }
            $baseCwd = Get-PhpCwd
            if (-not [string]::IsNullOrEmpty($baseCwd)) {
                return [IO.Path]::Combine($baseCwd, $rawPath)
            }
            return $rawPath
        }
        function Resolve-PhpIniBitwiseExpr([string]$exprText, [ref]$outInt) {
            $outInt.Value = [long]0
            if ([string]::IsNullOrWhiteSpace($exprText)) { return $false }
            if ($exprText.IndexOfAny([char[]]@('&','|','^','~','!')) -lt 0) { return $false }
            $iniExprPos = 0
            $iniExprLen = $exprText.Length
            $skipWs = {
                while ($iniExprPos -lt $iniExprLen -and [char]::IsWhiteSpace($exprText[$iniExprPos])) { $script:iniExprPos++ }
            }
            $script:iniExprPos = 0
            $parseOr = $null; $parseXor = $null; $parseAnd = $null; $parseUnary = $null
            $parseUnary = {
                while ($script:iniExprPos -lt $iniExprLen -and [char]::IsWhiteSpace($exprText[$script:iniExprPos])) { $script:iniExprPos++ }
                if ($script:iniExprPos -ge $iniExprLen) { return $null }
                $ch = $exprText[$script:iniExprPos]
                if ($ch -ceq '~') {
                    $script:iniExprPos++
                    $uv = & $parseUnary
                    if ($null -eq $uv) { return $null }
                    return [long](-bnot [long]$uv)
                }
                if ($ch -ceq '!') {
                    $script:iniExprPos++
                    $uv = & $parseUnary
                    if ($null -eq $uv) { return $null }
                    return $(if ([long]$uv -eq 0) { [long]1 } else { [long]0 })
                }
                if ($ch -ceq '+' -or $ch -ceq '-') {
                    $script:iniExprPos++
                    $uv = & $parseUnary
                    if ($null -eq $uv) { return $null }
                    return $(if ($ch -ceq '-') { [long](-[long]$uv) } else { [long]$uv })
                }
                if ($ch -ceq '(') {
                    $script:iniExprPos++
                    $iv = & $parseOr
                    if ($null -eq $iv) { return $null }
                    while ($script:iniExprPos -lt $iniExprLen -and [char]::IsWhiteSpace($exprText[$script:iniExprPos])) { $script:iniExprPos++ }
                    if ($script:iniExprPos -ge $iniExprLen -or $exprText[$script:iniExprPos] -cne ')') { return $null }
                    $script:iniExprPos++
                    return [long]$iv
                }
                if ($ch -ge '0' -and $ch -le '9') {
                    $numSt = $script:iniExprPos
                    while ($script:iniExprPos -lt $iniExprLen -and $exprText[$script:iniExprPos] -cmatch '[0-9A-Za-z]') { $script:iniExprPos++ }
                    $numTok = $exprText.Substring($numSt, $script:iniExprPos - $numSt)
                    [long]$parsedN = 0
                    if ($numTok -cmatch '^0[xX]([0-9A-Fa-f]+)$') {
                        try { return [Convert]::ToInt64($Matches[1], 16) } catch { return $null }
                    }
                    if ($numTok -cmatch '^0[bB]([01]+)$') {
                        try { return [Convert]::ToInt64($Matches[1], 2) } catch { return $null }
                    }
                    if ($numTok -cmatch '^0([0-7]+)$') {
                        try { return [Convert]::ToInt64($Matches[1], 8) } catch { return $null }
                    }
                    if ([long]::TryParse($numTok, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$parsedN)) {
                        return $parsedN
                    }
                    return $null
                }
                return $null
            }
            $parseAnd = {
                $lhs = & $parseUnary
                if ($null -eq $lhs) { return $null }
                while ($true) {
                    while ($script:iniExprPos -lt $iniExprLen -and [char]::IsWhiteSpace($exprText[$script:iniExprPos])) { $script:iniExprPos++ }
                    if ($script:iniExprPos -lt $iniExprLen -and $exprText[$script:iniExprPos] -ceq '&') {
                        $script:iniExprPos++
                        $rhs = & $parseUnary
                        if ($null -eq $rhs) { return $null }
                        $lhs = [long]([long]$lhs -band [long]$rhs)
                    } else { break }
                }
                return $lhs
            }
            $parseXor = {
                $lhs = & $parseAnd
                if ($null -eq $lhs) { return $null }
                while ($true) {
                    while ($script:iniExprPos -lt $iniExprLen -and [char]::IsWhiteSpace($exprText[$script:iniExprPos])) { $script:iniExprPos++ }
                    if ($script:iniExprPos -lt $iniExprLen -and $exprText[$script:iniExprPos] -ceq '^') {
                        $script:iniExprPos++
                        $rhs = & $parseAnd
                        if ($null -eq $rhs) { return $null }
                        $lhs = [long]([long]$lhs -bxor [long]$rhs)
                    } else { break }
                }
                return $lhs
            }
            $parseOr = {
                $lhs = & $parseXor
                if ($null -eq $lhs) { return $null }
                while ($true) {
                    while ($script:iniExprPos -lt $iniExprLen -and [char]::IsWhiteSpace($exprText[$script:iniExprPos])) { $script:iniExprPos++ }
                    if ($script:iniExprPos -lt $iniExprLen -and $exprText[$script:iniExprPos] -ceq '|') {
                        $script:iniExprPos++
                        $rhs = & $parseXor
                        if ($null -eq $rhs) { return $null }
                        $lhs = [long]([long]$lhs -bor [long]$rhs)
                    } else { break }
                }
                return $lhs
            }
            $res = & $parseOr
            if ($null -eq $res) { return $false }
            while ($script:iniExprPos -lt $iniExprLen -and [char]::IsWhiteSpace($exprText[$script:iniExprPos])) { $script:iniExprPos++ }
            if ($script:iniExprPos -ne $iniExprLen) { return $false }
            $outInt.Value = [long]$res
            return $true
        }
        function Invoke-PhpParseIniContent([string]$iniSrc, [bool]$procSec, [long]$scanMode, [string]$iniFileName = 'Unknown') {
            $iniRes = New-PhpArray
            $curTarget = $iniRes
            $iniLines = $iniSrc -split "`r?`n"
            $inRawQuote = $false
            for ($li = 0; $li -lt $iniLines.Count; $li++) {
                $lineNo = $li + 1
                $ln = $iniLines[$li]
                if ($ln -cmatch '\$\{[^}\r\n]*$') {
                    Write-PhpDiagnostic 2 ("syntax error, unexpected end of file, expecting TC_FALLBACK or '}' in " + $iniFileName + " on line " + $lineNo + "`n")
                    return $false
                }
                if ($scanMode -eq 1 -and $inRawQuote) {
                    if ($ln.IndexOf('"') -ge 0) {
                        Write-PhpDiagnostic 2 ("syntax error, unexpected '""' in " + $iniFileName + " on line " + $lineNo + "`n")
                        return $false
                    }
                    continue
                }
                $tln = $ln.Trim()
                if ($tln.Length -eq 0 -or $tln.StartsWith(';')) { continue }
                if ($tln.StartsWith('[') -and $tln.EndsWith(']')) {
                    $secName = $tln.Substring(1, $tln.Length - 2).Trim()
                    if ($secName.Length -ge 2 -and (($secName.StartsWith('"') -and $secName.EndsWith('"')) -or ($secName.StartsWith("'") -and $secName.EndsWith("'")))) {
                        $secName = $secName.Substring(1, $secName.Length - 2)
                    }
                    if ($procSec) {
                        $secArr = New-PhpArray
                        Set-PhpArrayItem $iniRes $secName $secArr $false
                        $curTarget = $iniRes.Items[(To-PhpKey $secName)]
                    }
                    continue
                }
                $eqPos = $tln.IndexOf('=')
                if ($eqPos -lt 0) {
                    Write-PhpDiagnostic 2 ("syntax error, unexpected end of file in " + $iniFileName + " on line " + $lineNo + "`n")
                    return $false
                }
                $kPart = $tln.Substring(0, $eqPos).Trim()
                $vPart = $tln.Substring($eqPos + 1).Trim()
                $isQuotedIni = $false
                if ($scanMode -eq 1 -and $vPart.StartsWith('"') -and $vPart.IndexOf('"', 1) -lt 0) {
                    $inRawQuote = $true
                    continue
                }
                if ($vPart.Length -ge 2 -and ($vPart.StartsWith('"') -or $vPart.StartsWith("'"))) {
                    $qCh = $vPart[0]
                    $closeIdx = $vPart.IndexOf($qCh, 1)
                    if ($closeIdx -gt 0) {
                        $afterQuote = $vPart.Substring($closeIdx + 1).Trim()
                        if ($afterQuote.Length -eq 0 -or $afterQuote.StartsWith(';')) {
                            $vPart = $vPart.Substring(1, $closeIdx - 1)
                            $isQuotedIni = $true
                        }
                    }
                } else {
                    $semiIdx = $vPart.IndexOf(';')
                    if ($semiIdx -ge 0) { $vPart = $vPart.Substring(0, $semiIdx).Trim() }
                }
                [long]$evalBitIni = 0
                $hasEvalBitIni = (-not $isQuotedIni -and $scanMode -ne 1 -and (Resolve-PhpIniBitwiseExpr $vPart ([ref]$evalBitIni)))
                $valObj = if ($hasEvalBitIni) {
                    if ($scanMode -eq 2) { $evalBitIni } else { To-PhpBytes ($evalBitIni.ToString([Globalization.CultureInfo]::InvariantCulture)) }
                } elseif ($scanMode -eq 2) {
                    $vl = $vPart.ToLowerInvariant()
                    if ($vl -in @('true','on','yes')) { $true }
                    elseif ($vl -in @('false','off','no','none')) { $false }
                    elseif ($vl -ceq 'null') { $null }
                    elseif ($vPart -cmatch '^-?(?:0|[1-9][0-9]*)$') { [long]$vPart }
                    elseif ($vPart -cmatch '^-?[0-9]+\.[0-9]+$') { [double]$vPart }
                    else { To-PhpBytes $vPart }
                } elseif ($scanMode -eq 1) {
                    To-PhpBytes $vPart
                } else {
                    $vl = $vPart.ToLowerInvariant()
                    if ($vl -in @('true','on','yes')) { To-PhpBytes '1' }
                    elseif ($vl -in @('false','off','no','none')) { To-PhpBytes '' }
                    else { To-PhpBytes $vPart }
                }
                if ($kPart.EndsWith('[]')) {
                    $arrKeyName = $kPart.Substring(0, $kPart.Length - 2).Trim()
                    $existingArr = $null
                    $kPhp = To-PhpKey $arrKeyName
                    if ($curTarget.Items.Contains($kPhp) -and (Is-PhpArray $curTarget.Items[$kPhp])) {
                        $existingArr = $curTarget.Items[$kPhp]
                    } else {
                        $existingArr = New-PhpArray
                        Set-PhpArrayItem $curTarget $arrKeyName $existingArr $false
                        $existingArr = $curTarget.Items[$kPhp]
                    }
                    Set-PhpArrayItem $existingArr $null $valObj $true
                } else {
                    Set-PhpArrayItem $curTarget $kPart $valObj $false
                }
            }
            return $iniRes
        }
        function New-PhpStatArray([string]$resolved) {
            $isD = [IO.Directory]::Exists($resolved)
            $info = if ($isD) { [IO.DirectoryInfo]::new($resolved) } else { [IO.FileInfo]::new($resolved) }
            $sz = if ($isD) { [long]0 } else { [long]$info.Length }
            $ro = ((-not $isD) -and (($info.Attributes -band [IO.FileAttributes]::ReadOnly) -ne 0))
            $mode = if ($isD) { [long]16895 } elseif ($ro) { [long]33060 } else { [long]33206 }
            $atime = [DateTimeOffset]::new($info.LastAccessTimeUtc).ToUnixTimeSeconds()
            $mtime = [DateTimeOffset]::new($info.LastWriteTimeUtc).ToUnixTimeSeconds()
            $ctime = [DateTimeOffset]::new($info.CreationTimeUtc).ToUnixTimeSeconds()
            $vals = @([long]0, [long]0, $mode, [long]1, [long]0, [long]0, [long]0, $sz, $atime, $mtime, $ctime, [long]-1, [long]-1)
            $keys = @('dev','ino','mode','nlink','uid','gid','rdev','size','atime','mtime','ctime','blksize','blocks')
            $arr = New-PhpArray
            for ($si = 0; $si -lt 13; $si++) { Set-PhpArrayItem $arr ([long]$si) $vals[$si] $false }
            for ($si = 0; $si -lt 13; $si++) { Set-PhpArrayItem $arr $keys[$si] $vals[$si] $false }
            return $arr
        }
        function Open-PhpDirHandle([string]$rawPath, [string]$caller) {
            if ($rawPath -cmatch '^([A-Za-z][A-Za-z0-9+.-]*)://' -and $state.ContainsKey('StreamWrappers') -and $state['StreamWrappers'].ContainsKey($Matches[1])) {
                $swCls = [string]$state['StreamWrappers'][$Matches[1]]
                $wObj = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name=$swCls; Args=@() })
                if ($null -ne (Find-OptionalPhpMethod $swCls 'dir_opendir')) {
                    $okDir = Invoke-PhpMethod $wObj 'dir_opendir' @((To-PhpBytes $rawPath), [long]0)
                    if (-not (Is-Truthy $okDir)) {
                        Write-PhpDiagnostic 2 ($caller + '(' + $rawPath + '): Failed to open directory: "' + $swCls + '::dir_opendir" call failed')
                        return $null
                    }
                }
                $h = [pscustomobject]@{
                    PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='stream'
                    Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    StreamPath=$rawPath; StreamKind='user'; WrapperObject=$wObj; IsPhpResource=$true
                    DirEntries=[System.Collections.Generic.List[string]]::new(); DirPos=[long]0; DirClosed=$false
                }
                $state['LastDirHandle'] = $h
                return $h
            }
            if (-not (Test-PhpOpenBasedir $rawPath $caller $true)) {
                Write-PhpDiagnostic 2 ($caller + '(' + $rawPath + '): Failed to open directory: Operation not permitted')
                return $null
            }
            $resolved = Resolve-PhpFilesystemPath $rawPath $false
            if (-not [IO.Directory]::Exists($resolved)) {
                Write-PhpDiagnostic 2 ($caller + '(' + $rawPath + '): Failed to open directory: No such file or directory')
                return $null
            }
            $entries = [System.Collections.Generic.List[string]]::new()
            [void]$entries.Add('.')
            [void]$entries.Add('..')
            foreach ($p in [IO.Directory]::GetFileSystemEntries($resolved)) {
                [void]$entries.Add([IO.Path]::GetFileName($p))
            }
            $h = [pscustomobject]@{
                PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='stream'
                Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                IsPhpResource=$true; DirEntries=$entries; DirPos=[long]0; DirClosed=$false
            }
            $state['LastDirHandle'] = $h
            return $h
        }
        function Invoke-PhpFunction([string]$name, $callArgs, $callPolicy=$null) {
            if ($null -ne $state -and $state.ContainsKey('PendingOomBytes') -and [long]$state['PendingOomBytes'] -gt 0) {
                Test-PhpPendingOom
            }
            $argCnt = if ($null -eq $callArgs) { 0 } else { $callArgs.Count }
            $hasDisabled = ($state.ContainsKey('DisabledFunctions') -and $null -ne $state['DisabledFunctions'] -and $state['DisabledFunctions'].Count -gt 0)
            if (-not $hasDisabled -and -not $state.Functions.ContainsKey($name)) {
                $fnLow = [AllPhp.ValidTextSymbols.Comparers]::LowerAscii($name)
                if ($fnLow -ceq 'ob_start' -or $fnLow -ceq 'ob_get_clean' -or $fnLow -ceq 'ob_get_contents' -or $fnLow -ceq 'ob_clean' -or $fnLow -ceq 'var_dump' -or $fnLow -ceq 'str_replace' -or $fnLow -ceq 'dechex') {
                    $hasNamed = $false
                    for ($ai = 0; $ai -lt $argCnt; $ai++) {
                        $ca = $callArgs[$ai]
                        if ($ca -is [pscustomobject] -and $ca.PSObject.Properties['PhpType'] -and $ca.PhpType -ceq 'named_argument') {
                            $hasNamed = $true; break
                        }
                    }
                    if (-not $hasNamed -and -not [bool]$state['InObHandler'] -and -not [bool]$state['ObDeactivated']) {
                        if ($fnLow -ceq 'dechex' -and $argCnt -eq 1 -and $callArgs[0] -is [long]) {
                            $state['DiscardPendingCall'] = $false
                            return ([AllPhp.ByteValues.PhpBytes]::FromUtf8([Convert]::ToString([long]$callArgs[0], 16)))
                        }
                        if ($fnLow -ceq 'ob_start' -and $argCnt -eq 0) {
                            $state['DiscardPendingCall'] = $false
                            [void]$state.OutputBuffers.Add([pscustomobject]@{
                                Builder=[AllPhp.ByteValues.PhpByteBuilder]::new(); Callback=$null
                                Name='default output handler'; HandlerType=[long]0; HandlerIndex=[long]0
                                ChunkSize=[long]0; BufferSize=[long]16384; Flags=[long]112; Started=$false; Disabled=$false
                            })
                            return $true
                        }
                        if ($fnLow -ceq 'ob_get_clean' -and $argCnt -eq 0 -and $state.ContainsKey('OutputBuffers') -and $state.OutputBuffers.Count -gt 0) {
                            $obLastIdx = $state.OutputBuffers.Count - 1
                            $obLast = $state.OutputBuffers[$obLastIdx]
                            $obLastFlags = if ($obLast.PSObject.Properties['Flags']) { [long]$obLast.Flags } else { [long]112 }
                            if ($null -eq $obLast.Callback -and ($obLastFlags -band 16) -ne 0 -and ($obLastFlags -band 64) -ne 0) {
                                $state['DiscardPendingCall'] = $false
                                $state.OutputBuffers.RemoveAt($obLastIdx)
                                $rawOb = $obLast.Builder.ToPhpBytes()
                                if ($state.MemoryLimitBytes -ge 0 -and $rawOb.Length -gt 0) {
                                    Free-PhpMemoryAllocation $rawOb.Length
                                }
                                return $rawOb
                            }
                        }
                        if ($fnLow -ceq 'ob_get_contents' -and $argCnt -eq 0) {
                            $state['DiscardPendingCall'] = $false
                            if (-not $state.ContainsKey('OutputBuffers') -or $state.OutputBuffers.Count -eq 0) { return $false }
                            return $state.OutputBuffers[$state.OutputBuffers.Count - 1].Builder.ToPhpBytes()
                        }
                        if ($fnLow -ceq 'ob_clean' -and $argCnt -eq 0 -and $state.ContainsKey('OutputBuffers') -and $state.OutputBuffers.Count -gt 0 -and $null -eq $state.OutputBuffers[$state.OutputBuffers.Count - 1].Callback) {
                            $obCur = $state.OutputBuffers[$state.OutputBuffers.Count - 1]
                            $obCurFlags = if ($obCur.PSObject.Properties['Flags']) { [long]$obCur.Flags } else { [long]112 }
                            if (($obCurFlags -band 16) -ne 0) {
                                $state['DiscardPendingCall'] = $false
                                $curBytes = $obCur.Builder.ToPhpBytes()
                                if ($state.MemoryLimitBytes -ge 0 -and $curBytes.Length -gt 0) { Free-PhpMemoryAllocation $curBytes.Length }
                                $obCur.Builder = [AllPhp.ByteValues.PhpByteBuilder]::new()
                                return $true
                            }
                        }
                        if ($fnLow -ceq 'var_dump' -and $argCnt -ge 1) {
                            $state['DiscardPendingCall'] = $false
                            if ($argCnt -eq 1) {
                                $v0 = $callArgs[0]
                                if ($null -eq $v0) {
                                    Write-PhpBytes ([AllPhp.ByteValues.PhpBytes]::FromUtf8("NULL`n"))
                                    return $null
                                }
                                if ($v0 -is [bool]) {
                                    Write-PhpBytes ([AllPhp.ByteValues.PhpBytes]::FromUtf8($(if ($v0) { "bool(true)`n" } else { "bool(false)`n" })))
                                    return $null
                                }
                                if ($v0 -is [long]) {
                                    Write-PhpBytes ([AllPhp.ByteValues.PhpBytes]::FromUtf8("int($v0)`n"))
                                    return $null
                                }
                                if ($v0 -is [AllPhp.ByteValues.PhpBytes] -or $v0 -is [string]) {
                                    $vb = if ($v0 -is [AllPhp.ByteValues.PhpBytes]) { $v0 } else { [AllPhp.ByteValues.PhpBytes]::FromUtf8($v0) }
                                    $db = [AllPhp.ByteValues.PhpByteBuilder]::new()
                                    $db.AppendUtf8('string(' + $vb.Length + ') "')
                                    $db.Append($vb)
                                    $db.AppendUtf8("`"`n")
                                    Write-PhpBytes ($db.ToPhpBytes())
                                    return $null
                                }
                            }
                            if ($null -eq $callPolicy) { $callPolicy = Get-PhpDirectCallPolicy }
                            $previousBuiltinPolicy = $state.BuiltinCallPolicy
                            $state.BuiltinCallPolicy = $callPolicy
                            $prevBuiltinFrame = $state.ActiveBuiltinFrame
                            $state.ActiveBuiltinFrame = [pscustomobject]@{
                                Name='var_dump'; Line=[long]$state.Line; SourcePath=[string]$state.ScriptName; Args=@($callArgs)
                            }
                            try {
                                $referenceDumpContext = if (-not (Test-PhpValuesContainRefCell $callArgs)) { New-PhpEmptyReferenceContext } else { New-PhpReferenceContext $callArgs }
                                foreach ($item in $callArgs) {
                                    $state['PendingXmlReaderVarDumpError'] = $false
                                    Write-PhpBytes (Format-PhpBytesDump $item '' $referenceDumpContext $false)
                                    if ([bool]$state['PendingXmlReaderVarDumpError']) {
                                        $state['PendingXmlReaderVarDumpError'] = $false
                                        Throw-PhpError 'Error' 'Failed to read property because no XML data has been read yet'
                                    }
                                }
                                return $null
                            } finally {
                                $state.BuiltinCallPolicy = $previousBuiltinPolicy
                                $state.ActiveBuiltinFrame = $prevBuiltinFrame
                            }
                        }
                        if ($fnLow -ceq 'str_replace' -and $argCnt -eq 3) {
                            $state['DiscardPendingCall'] = $false
                            if ($null -eq $callPolicy) { $callPolicy = Get-PhpDirectCallPolicy }
                            $previousBuiltinPolicy = $state.BuiltinCallPolicy
                            $state.BuiltinCallPolicy = $callPolicy
                            $prevBuiltinFrame = $state.ActiveBuiltinFrame
                            $state.ActiveBuiltinFrame = [pscustomobject]@{
                                Name='str_replace'; Line=[long]$state.Line; SourcePath=[string]$state.ScriptName; Args=@($callArgs)
                            }
                            try {
                                return (Invoke-PhpByteReplace $callArgs[0] $callArgs[1] $callArgs[2])
                            } finally {
                                $state.BuiltinCallPolicy = $previousBuiltinPolicy
                                $state.ActiveBuiltinFrame = $prevBuiltinFrame
                            }
                        }
                    }
                }
            }
            return (Invoke-PhpFunctionCore $name $callArgs $callPolicy)
        }
        function Invoke-PhpFunctionCore([string]$name, $callArgs, $callPolicy=$null) {
            $discardForFunc = [bool]$state['DiscardPendingCall']
            $state['DiscardPendingCall'] = $false
            if($null-eq$callPolicy){$callPolicy=Get-PhpDirectCallPolicy}
            $previousBuiltinPolicy=$state.BuiltinCallPolicy
            $state.BuiltinCallPolicy=$callPolicy
            $prevBuiltinFrame=$state.ActiveBuiltinFrame
            $state.ActiveBuiltinFrame=[pscustomobject]@{
                Name=(Get-PhpNativeName $name)
                Line=[long]$state.Line
                SourcePath=[string]$state.ScriptName
                Args=@($callArgs)
            }
            try {
            if ($isCli -and $name -in @('exit','die')) { Invoke-PhpCliExit $callArgs }
            if ($state.ContainsKey('DisabledFunctions') -and $state['DisabledFunctions'].Count -gt 0) {
                $dfLookup = (ConvertTo-PhpAsciiLower $name).TrimStart('\')
                if ($state['DisabledFunctions'].Contains($dfLookup)) {
                    Throw-PhpError 'Error' ("Call to undefined function $name()")
                }
            }

            if (-not $state.Functions.ContainsKey($name)) {
                $hasNamedBuiltin = $false
                foreach ($arg in $callArgs) {
                    if ($null -ne $arg -and $arg.PSObject.Properties['PhpType'] -and
                        $arg.PhpType -ceq 'named_argument') {
                        $hasNamedBuiltin = $true; break
                    }
                }
                if ($hasNamedBuiltin) {
                    $builtinLower = ConvertTo-PhpAsciiLower $name
                    if ($builtinLower -cin @('base64_encode','base64_decode')) {
                        $callArgs = ConvertTo-PhpBase64Arguments $callArgs $builtinLower
                    } elseif ($builtinLower -in @('clone','is_callable','array_unique','call_user_func','forward_static_call')) {
                        # Handled directly inside the switch handler
                    } elseif (Test-PhpNativeFunction $name) {
                        Throw-PhpNativeUnsupported 'named native arguments are not implemented'
                    } else {
                        try {
                            $callArgs = Resolve-PhpBuiltinNamedArguments $builtinLower $callArgs
                        } finally {
                            $state['BuiltinDisplayOverride'] = ''
                        }
                    }
                    $state['BuiltinDisplayOverride'] = ''
                }
            }
            switch ((ConvertTo-PhpAsciiLower $name)) {
                {$_-cin@('get_included_files','get_required_files')} {
                    Assert-PhpStringBuiltinArity (ConvertTo-PhpAsciiLower $name) $callArgs 0 0
                    $files=New-PhpArray
                    foreach($path in $state.SourceFilesList){Set-PhpArrayItem $files $null ([AllPhp.ByteValues.PhpBytes]::FromUtf8($path)) $true}
                    return $files
                }
                'get_include_path' {
                    Assert-PhpStringBuiltinArity 'get_include_path' $callArgs 0 0
                    return (To-PhpBytes (Get-PhpSourceIncludePath))
                }
                'set_include_path' {
                    Assert-PhpStringBuiltinArity 'set_include_path' $callArgs 1 1
                    $previous=To-PhpBytes (Get-PhpSourceIncludePath)
                    $state.Ini['include_path']=ConvertTo-PhpBuiltinBytes $callArgs[0] 'set_include_path' 1 'include_path'
                    return $previous
                }
                'bin2hex' {
                    Assert-PhpStringBuiltinArity 'bin2hex' $callArgs 1 1
                    $data=ConvertTo-PhpBuiltinBytes $callArgs[0] 'bin2hex' 1 'string'
                    if($data.Length -gt ([long]::MaxValue-shr1)) {
                        Throw-PhpError 'Error' 'Possible integer overflow in memory allocation'
                    }
                    $builder=[AllPhp.ByteValues.PhpByteBuilder]::new()
                    $buffer=[byte[]]::new(65536)
                    $position=[long]0
                    while($position-lt$data.Length) {
                        $count=[int][Math]::Min([long]65536,$data.Length-$position)
                        $data.CopyTo($position,$buffer,0,$count)
                        # BitConverter output is strictly ASCII hex. This lower
                        # operation never consumes a PHP string or symbol.
                        $chunk=[BitConverter]::ToString($buffer,0,$count).Replace('-','').ToLowerInvariant()
                        $builder.AppendAscii($chunk)
                        $position+=$count
                    }
                    return $builder.ToPhpBytes()
                }
                'base64_encode' {
                    Assert-PhpStringBuiltinArity 'base64_encode' $callArgs 1 1
                    $inputBytes=ConvertTo-PhpBase64Input $callArgs[0] 'base64_encode'
                    Initialize-PhpBase64Runtime
                    try{return [AllPhp.ByteCodecs.PhpBase64]::Encode($inputBytes)}
                    catch{
                        $inner=$_.Exception;while($null-ne$inner.InnerException){$inner=$inner.InnerException}
                        if($inner-is[OverflowException]){Throw-PhpError 'Error' 'Possible integer overflow in memory allocation'}
                        throw
                    }
                }
                'base64_decode' {
                    Assert-PhpStringBuiltinArity 'base64_decode' $callArgs 1 2
                    $inputBytes=ConvertTo-PhpBase64Input $callArgs[0] 'base64_decode'
                    $strictDecode=$false
                    if($callArgs.Count-eq2){$strictDecode=ConvertTo-PhpBase64StrictFlag $callArgs[1]}
                    Initialize-PhpBase64Runtime
                    $decodedBytes=$null
                    if(-not[AllPhp.ByteCodecs.PhpBase64]::TryDecode($inputBytes,$strictDecode,[ref]$decodedBytes)){return $false}
                    return $decodedBytes
                }
                'json_encode' {
                    if (-not $isCli -and $callArgs.Count -ne 1) {
                        throw 'ALL PHP: json_encode() supports one argument; options are not implemented'
                    }
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 3) {
                        $mode = if ($callArgs.Count -lt 1) { 'at least 1' } else { 'at most 3' }
                        Throw-PhpError 'ArgumentCountError' ('json_encode() expects ' + $mode + ' arguments, ' + $callArgs.Count + ' given')
                    }
                    $jFlags = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'json_encode' 2 'flags' } else { [long]0 }
                    $jDepthRaw = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'json_encode' 3 'depth' } else { [long]512 }
                    $partialOnErr = (($jFlags -band 512) -ne 0)
                    $throwOnErr = (($jFlags -band 4194304) -ne 0) -and (-not $partialOnErr)
                    if ($jDepthRaw -le 0) {
                        if ($throwOnErr) { Throw-PhpError 'JsonException' 'Maximum stack depth exceeded' '' 1 }
                        $state.JsonError=1;$state.JsonErrorMessage='Maximum stack depth exceeded'
                        return $false
                    }
                    if ($state.Ini.ContainsKey('zend.max_allowed_stack_size')) {
                        $rawMaxStk = [string]$state.Ini['zend.max_allowed_stack_size']
                        $stkBytes = Parse-PhpQuantity $rawMaxStk
                        if ($stkBytes -gt 0 -and $stkBytes -le 524288) {
                            if ($jDepthRaw -gt 1024) { $jDepthRaw = [long]1024 }
                        } elseif ($stkBytes -gt 524288) {
                            $stkCap = [long]([Math]::Max(1024, [long](($stkBytes - ($stkBytes % 512)) / 512)))
                            if ($jDepthRaw -gt $stkCap) { $jDepthRaw = $stkCap }
                        }
                    }
                    [int]$jDepth = if ($jDepthRaw -gt [int]::MaxValue) { [int]::MaxValue } else { [int]$jDepthRaw }
                    $errBox = if ($partialOnErr) { [pscustomobject]@{ Code=[long]0; Message='No error' } } else { $null }
                    try {
                        $encoded = Encode-PhpJson $callArgs[0] 0 $null $jFlags $jDepth $errBox $false
                        if ($partialOnErr -and $errBox.Code -ne 0) {
                            if ($throwOnErr) { Throw-PhpError 'JsonException' $errBox.Message '' ([long]$errBox.Code) }
                            $state.JsonError = [long]$errBox.Code
                            $state.JsonErrorMessage = [string]$errBox.Message
                            return (To-PhpBytes $encoded)
                        }
                        $state.JsonError=0;$state.JsonErrorMessage='No error'
                        return (To-PhpBytes $encoded)
                    } catch {
                        if($isCli-and(Test-PhpCliExit $_)){throw}
                        $cause=$_.Exception
                        while($null-ne$cause-and-not$cause.Data.Contains('AllPhpJsonError')){$cause=$cause.InnerException}
                        if($null-eq$cause){throw}
                        $jErrCode = [long]$cause.Data['AllPhpJsonError']
                        $jErrMsg = [string]$cause.Message
                        if ($throwOnErr) { Throw-PhpError 'JsonException' $jErrMsg '' $jErrCode }
                        $state.JsonError = $jErrCode
                        $state.JsonErrorMessage = $jErrMsg
                        return $false
                    }
                }
                'json_decode' {
                    if (-not $isCli -and -not $PhpDiagnostics -and ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2)) {
                        throw 'ALL PHP: json_decode() supports one or two arguments'
                    }
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 4) {
                        $mode = if ($callArgs.Count -lt 1) { 'at least 1 argument' } else { 'at most 4 arguments' }
                        Throw-PhpError 'ArgumentCountError' ('json_decode() expects ' + $mode + ', ' + $callArgs.Count + ' given')
                    }
                    $rawBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'json_decode' 1 'json').ToArray()
                    $assoc = $false
                    if ($callArgs.Count -ge 2) {
                        if($callPolicy.ArgumentStrict-and$null-ne$callArgs[1]-and$callArgs[1]-isnot[bool]){Throw-PhpBuiltinStrictTypeError $callArgs[1] 'json_decode' 2 'associative' '?bool'}
                        if($null-ne$callArgs[1]){$assoc=Is-Truthy $callArgs[1]}
                    }
                    $jDepth = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'json_decode' 3 'depth' } else { [long]512 }
                    if ($jDepth -le 0) {
                        Throw-PhpError 'ValueError' 'json_decode(): Argument #3 ($depth) must be greater than 0'
                    }
                    if ($jDepth -gt 2147483647) {
                        Throw-PhpError 'ValueError' 'json_decode(): Argument #3 ($depth) must be less than 2147483648'
                    }
                    $jFlags = if ($callArgs.Count -ge 4) { ConvertTo-PhpBuiltinInteger $callArgs[3] 'json_decode' 4 'flags' } else { [long]0 }
                    if (($jFlags -band 1) -ne 0 -and ($callArgs.Count -lt 2 -or $null -eq $callArgs[1])) {
                        $assoc = $true
                    }
                    if ($state.MemoryLimitBytes -ge 0 -and $rawBytes.Length -gt 65536) {
                        $memMult = if (($jFlags -band 2097152) -ne 0) { 10 } else { 6 }
                        Add-PhpMemoryAllocation ([long]$rawBytes.Length * $memMult)
                    }
                    $decRes = [AllPhp.JsonRuntime.JsonCodec]::Parse($rawBytes, [int]$jDepth, $jFlags, $assoc, $false)
                    if ($decRes.ErrorCode -ne 0) {
                        if (($jFlags -band 4194304) -ne 0) {
                            Throw-PhpError 'JsonException' $decRes.ErrorMessage '' ([long]$decRes.ErrorCode)
                        }
                        $state.JsonError = [long]$decRes.ErrorCode
                        $state.JsonErrorMessage = $decRes.ErrorMessage
                        return $null
                    }
                    $state.JsonError = 0
                    $state.JsonErrorMessage = 'No error'
                    return (Convert-JsonNodeToPhp $decRes.Root $assoc)
                }
                'json_validate' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 3) {
                        $mode = if ($callArgs.Count -lt 1) { 'at least 1 argument' } else { 'at most 3 arguments' }
                        Throw-PhpError 'ArgumentCountError' ('json_validate() expects ' + $mode + ', ' + $callArgs.Count + ' given')
                    }
                    $state.JsonError = [long]0
                    $state.JsonErrorMessage = 'No error'
                    $rawBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'json_validate' 1 'json').ToArray()
                    $jDepth = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'json_validate' 2 'depth' } else { [long]512 }
                    $jFlags = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'json_validate' 3 'flags' } else { [long]0 }
                    if ($rawBytes.Length -eq 0) {
                        $state.JsonError = [long]4
                        $state.JsonErrorMessage = 'Syntax error'
                        return $false
                    }
                    if ($jDepth -le 0) {
                        Throw-PhpError 'ValueError' 'json_validate(): Argument #2 ($depth) must be greater than 0'
                    }
                    if ($jDepth -gt 2147483647) {
                        Throw-PhpError 'ValueError' 'json_validate(): Argument #2 ($depth) must be less than 2147483648'
                    }
                    if (($jFlags -band (-bnot [long]1048576)) -ne 0) {
                        Throw-PhpError 'ValueError' 'json_validate(): Argument #3 ($flags) must be a valid flag (allowed flags: JSON_INVALID_UTF8_IGNORE)'
                    }
                    $valRes = [AllPhp.JsonRuntime.JsonCodec]::Parse($rawBytes, [int]$jDepth, $jFlags, $true, $true)
                    $state.JsonError = [long]$valRes.ErrorCode
                    $state.JsonErrorMessage = $valRes.ErrorMessage
                    return ($valRes.ErrorCode -eq 0)
                }
                'json_last_error' {
                    if ($callArgs.Count -ne 0) {
                        Throw-PhpError 'ArgumentCountError' ('json_last_error() expects exactly 0 arguments, ' + $callArgs.Count + ' given') 'ALL PHP: json_last_error() expects no arguments'
                    }
                    return [long]$state.JsonError
                }
                'json_last_error_msg' {
                    if ($callArgs.Count -ne 0) {
                        Throw-PhpError 'ArgumentCountError' ('json_last_error_msg() expects exactly 0 arguments, ' + $callArgs.Count + ' given') 'ALL PHP: json_last_error_msg() expects no arguments'
                    }
                    return $state.JsonErrorMessage
                }
                'quoted_printable_decode' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('quoted_printable_decode() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $qpIn = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'quoted_printable_decode' 1 'string').ToArray()
                    $qpMs = [System.IO.MemoryStream]::new($qpIn.Length)
                    $qi = 0
                    $qlen = $qpIn.Length
                    while ($qi -lt $qlen) {
                        [byte]$qb = $qpIn[$qi]
                        if ($qb -eq 0x3D) {
                            # Soft line break: = [SP/HT]* (\r\n | \n)
                            if ($qi + 1 -lt $qlen -and ($qpIn[$qi + 1] -eq 0x0D -or $qpIn[$qi + 1] -eq 0x0A)) {
                                $qi++
                                if ($qpIn[$qi] -eq 0x0D -and $qi + 1 -lt $qlen -and $qpIn[$qi + 1] -eq 0x0A) { $qi += 2 }
                                else { $qi++ }
                                continue
                            }
                            if ($qi + 2 -lt $qlen) {
                                [byte]$h1 = $qpIn[$qi + 1]; [byte]$h2 = $qpIn[$qi + 2]
                                $d1 = if ($h1 -ge 48 -and $h1 -le 57) { $h1 - 48 } elseif ($h1 -ge 65 -and $h1 -le 70) { $h1 - 55 } elseif ($h1 -ge 97 -and $h1 -le 102) { $h1 - 87 } else { -1 }
                                $d2 = if ($h2 -ge 48 -and $h2 -le 57) { $h2 - 48 } elseif ($h2 -ge 65 -and $h2 -le 70) { $h2 - 55 } elseif ($h2 -ge 97 -and $h2 -le 102) { $h2 - 87 } else { -1 }
                                if ($d1 -ge 0 -and $d2 -ge 0) {
                                    $qpMs.WriteByte([byte](($d1 -shl 4) -bor $d2))
                                    $qi += 3
                                    continue
                                }
                            }
                            $qpMs.WriteByte($qb)
                            $qi++
                        } else {
                            $qpMs.WriteByte($qb)
                            $qi++
                        }
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($qpMs.ToArray())
                }
                { $_ -in @('count','sizeof') } {
                    $fnDisp = [AllPhp.ValidTextSymbols.Comparers]::LowerAscii($name)
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ($fnDisp + '() expects between 1 and 2 arguments, ' + $callArgs.Count + ' given') 'ALL PHP: count() requires one array or Countable argument'
                    }
                    $target = $callArgs[0]
                    if (Is-PhpRefCell $target) { $target = $target.Value }
                    $isCntArr = (Is-PhpArray $target)
                    $isCntObj = ($false)
                    if (-not $isCntArr -and (Is-PhpObject $target)) {
                        Ensure-PhpPrelude
                        $isCntObj = (Test-PhpInstanceOf $target.Class 'Countable')
                    }
                    if (-not $isCntArr -and -not $isCntObj) {
                        Throw-PhpError 'TypeError' ($fnDisp + '(): Argument #1 ($value) must be of type Countable|array, ' + (Get-PhpBuiltinTypeName $target) + ' given') 'ALL PHP: count() requires one array argument'
                    }
                    $mode = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] $fnDisp 2 'mode' } else { [long]0 }
                    if ($mode -ne 0 -and $mode -ne 1) {
                        Throw-PhpError 'ValueError' ($fnDisp + '(): Argument #2 ($mode) must be either COUNT_NORMAL or COUNT_RECURSIVE')
                    }
                    if ($isCntArr) {
                        if ($mode -eq 0) { return [long]$target.Items.Count }
                        $countRecHelper = {
                            param($arr, $seenList)
                            foreach ($sbItem in $seenList) {
                                if ([object]::ReferenceEquals($sbItem, $arr.ReferenceBacking)) {
                                    Write-PhpDiagnostic 2 ($fnDisp + '(): recursion detected')
                                    return [long]0
                                }
                            }
                            [void]$seenList.Add($arr.ReferenceBacking)
                            try {
                                [long]$tot = [long]$arr.Items.Count
                                foreach ($kv in $arr.Items.Values) {
                                    $v = if (Is-PhpRefCell $kv) { $kv.Value } else { $kv }
                                    if (Is-PhpArray $v) {
                                        $tot += (& $countRecHelper $v $seenList)
                                    }
                                }
                                return $tot
                            } finally {
                                $seenList.RemoveAt($seenList.Count - 1)
                            }
                        }
                        $seenList = [System.Collections.Generic.List[object]]::new()
                        return (& $countRecHelper $target $seenList)
                    }
                    return (To-PhpInt (Invoke-PhpMethod $target 'count' @()))
                }
                'strlen' {
                    Assert-PhpStringBuiltinArity 'strlen' $callArgs 1 1
                    return [long](ConvertTo-PhpBuiltinBytes $callArgs[0] 'strlen' 1 'string').Length
                }
                'strtoupper' {
                    Assert-PhpStringBuiltinArity 'strtoupper' $callArgs 1 1
                    return (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strtoupper' 1 'string').UpperAscii()
                }
                'strtolower' {
                    Assert-PhpStringBuiltinArity 'strtolower' $callArgs 1 1
                    return (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strtolower' 1 'string').LowerAscii()
                }
                'trim' {
                    Assert-PhpStringBuiltinArity 'trim' $callArgs 1 2
                    $bytes=ConvertTo-PhpBuiltinBytes $callArgs[0] 'trim' 1 'string'
                    $characters=$null
                    if($callArgs.Count-eq2){$characters=ConvertTo-PhpBuiltinBytes $callArgs[1] 'trim' 2 'characters'}
                    $mask=New-PhpTrimMask $characters ($callArgs.Count-eq2)
                    return (Trim-PhpBytes $bytes $mask)
                }
                'abs' {
                    Assert-PhpStringBuiltinArity 'abs' $callArgs 1 1
                    $number = ConvertTo-PhpBuiltinNumber $callArgs[0] 'abs' 1 'num'
                    if ($number -is [long]) {
                        if ($number -eq [long]::MinValue) { return (-[double]$number) }
                        return [long][Math]::Abs($number)
                    }
                    return [Math]::Abs([double]$number)
                }
                'array_sum' {
                    Assert-PhpStringBuiltinArity 'array_sum' $callArgs 1 1
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_sum' 1 'array'
                    $sum = [long]0
                    foreach ($key in $arr.Items.Keys) {
                        $sum = Php-Add $sum (To-Number $arr.Items[$key])
                    }
                    return $sum
                }
                'array_key_exists' {
                    if ($callArgs.Count -ne 2) {
                        Assert-PhpStringBuiltinArity 'array_key_exists' $callArgs 2 2
                    }
                    if (-not (Is-PhpArray $callArgs[1])) {
                        Throw-PhpError 'TypeError' ('array_key_exists(): Argument #2 ($array) must be of type array, ' + (Get-PhpBuiltinTypeName $callArgs[1]) + ' given')
                    }
                    if ($null -eq $callArgs[0]) {
                        Write-PhpDiagnostic 8192 'Using null as the key parameter for array_key_exists() is deprecated, use an empty string instead'
                        $key = To-PhpKey ''
                    } else {
                        $key = To-PhpKey $callArgs[0]
                    }
                    return $callArgs[1].Items.Contains($key)
                }
                'is_array' {
                    Assert-PhpStringBuiltinArity 'is_array' $callArgs 1 1
                    return (Is-PhpArray $callArgs[0])
                }
                'is_string' {
                    Assert-PhpStringBuiltinArity 'is_string' $callArgs 1 1
                    return (Is-PhpStringValue $callArgs[0])
                }
                'is_bool' {
                    Assert-PhpStringBuiltinArity 'is_bool' $callArgs 1 1
                    return ($callArgs[0] -is [bool])
                }
                'array_push' {
                    Assert-PhpStringBuiltinArity 'array_push' $callArgs 1 ([int]::MaxValue)
                    $apArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_push' 1 'array'
                    for ($i=1; $i -lt $callArgs.Count; $i++) {
                        Set-PhpArrayItem $apArr $null $callArgs[$i] $true
                    }
                    return [long]$apArr.Items.Count
                }
                'array_pop' {
                    Assert-PhpStringBuiltinArity 'array_pop' $callArgs 1 1
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_pop' 1 'array'
                    Separate-PhpReferenceBacking $arr
                    if ($arr.Items.Count -eq 0) { return $null }
                    $keys = @($arr.Items.Keys)
                    $lastKey = $keys[$arr.Items.Count - 1]
                    $lastValue = $arr.Items[$lastKey]
                    Remove-PhpTraversalEntry $arr $lastKey
                    $arr.Items.Remove($lastKey)
                    # Pop retreats only when the removed integer was exactly
                    # next-1. String keys and holes retain prior signed history.
                    if($lastKey.IsInteger-and$arr.NextIndex-ne[long]::MinValue-and
                        $lastKey.IntegerValue-eq($arr.NextIndex-1)){
                        $arr.NextIndex=[long]$lastKey.IntegerValue
                    }
                    if (Is-PhpRefCell $lastValue) { return $lastValue.Value }
                    return $lastValue
                }
                'array_shift' {
                    Assert-PhpStringBuiltinArity 'array_shift' $callArgs 1 1
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_shift' 1 'array'
                    Separate-PhpReferenceBacking $arr
                    if ($arr.Items.Count -eq 0) { return $null }
                    $keys = @($arr.Items.Keys)
                    $firstKey = $keys[0]
                    $firstValue = $arr.Items[$firstKey]
                    Remove-PhpTraversalEntry $arr $firstKey
                    $arr.Items.Remove($firstKey)
                    $replacement = New-PhpArray
                    foreach ($k in $arr.Items.Keys) {
                        $v = $arr.Items[$k]
                        if ($k.IsInteger) {
                            Set-PhpArrayItem $replacement $null $v $true
                        } else {
                            Set-PhpArrayItem $replacement (Get-PhpKeyValue $k) $v $false
                        }
                    }
                    Rebuild-PhpTraversalStorage $arr $replacement 0
                    $arr.Items = $replacement.Items
                    $arr.ReferenceBacking=$replacement.ReferenceBacking
                    $arr.ReferenceCellsKnownAbsent=$replacement.ReferenceCellsKnownAbsent
                    # array_shift reindexes numerics and resets empty/string-
                    # only next-index history to zero as well.
                    $arr.NextIndex = [long][Math]::Max([long]0,[long]$replacement.NextIndex)
                    $arr.InternalPointer = 0
                    if (Is-PhpRefCell $firstValue) { return $firstValue.Value }
                    return $firstValue
                }
                'array_unshift' {
                    Assert-PhpStringBuiltinArity 'array_unshift' $callArgs 1 ([int]::MaxValue)
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_unshift' 1 'array'
                    Separate-PhpReferenceBacking $arr
                    $replacement = New-PhpArray
                    for ($i=1; $i -lt $callArgs.Count; $i++) {
                        Set-PhpArrayItem $replacement $null $callArgs[$i] $true
                    }
                    foreach ($k in $arr.Items.Keys) {
                        $v = $arr.Items[$k]
                        if ($k.IsInteger) {
                            Set-PhpArrayItem $replacement $null $v $true
                        } else {
                            Set-PhpArrayItem $replacement (Get-PhpKeyValue $k) $v $false
                        }
                    }
                    Rebuild-PhpTraversalStorage $arr $replacement ($callArgs.Count-1)
                    $arr.Items = $replacement.Items
                    $arr.ReferenceBacking=$replacement.ReferenceBacking
                    $arr.ReferenceCellsKnownAbsent=$replacement.ReferenceCellsKnownAbsent
                    $arr.NextIndex = $replacement.NextIndex
                    $arr.InternalPointer = 0
                    return [long]$arr.Items.Count
                }
                'array_reverse' {
                    Assert-PhpStringBuiltinArity 'array_reverse' $callArgs 1 2
                    $srcArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_reverse' 1 'array'
                    $preserve = $false
                    if ($callArgs.Count -eq 2) { $preserve = Is-Truthy $callArgs[1] }
                    $out = New-PhpArray
                    $refCtx = if (-not [bool]$srcArr.ReferenceCellsKnownAbsent) { New-PhpReferenceContext @() } else { $null }
                    $keys = @($srcArr.Items.Keys)
                    for ($i=$keys.Count - 1; $i -ge 0; $i--) {
                        $k = $keys[$i]
                        $v = $srcArr.Items[$k]
                        if (Is-PhpRefCell $v) {
                            if ((Get-PhpRefCellCount $refCtx $v) -le 1) { $v = Copy-PhpValue $v.Value }
                        }
                        if (-not $preserve -and $k.IsInteger) {
                            Set-PhpArrayItem $out $null $v $true
                        } else {
                            Set-PhpArrayItem $out (Get-PhpKeyValue $k) $v $false
                        }
                    }
                    return $out
                }
                'array_merge' {
                    $out = New-PhpArray
                    for ($ai = 0; $ai -lt $callArgs.Count; $ai++) {
                        $arr = Assert-PhpBuiltinArrayArg $callArgs[$ai] 'array_merge' ($ai + 1) 'arrays'
                        foreach ($k in $arr.Items.Keys) {
                            $v = $arr.Items[$k]
                            if ($k.IsInteger) {
                                Set-PhpArrayItem $out $null $v $true
                            } else {
                                Set-PhpArrayItem $out (Get-PhpKeyValue $k) $v $false
                            }
                        }
                    }
                    return $out
                }
                'array_merge_recursive' {
                    $mergeRec = $null
                    $mergeRec = {
                        param($dst, $src)
                        foreach ($k in $src.Items.Keys) {
                            $v = $src.Items[$k]
                            if (Is-PhpRefCell $v) { $v = $v.Value }
                            if ($k.IsInteger) {
                                Set-PhpArrayItem $dst $null (Copy-PhpValue $v) $true
                            } elseif ($dst.Items.Contains($k)) {
                                $existing = $dst.Items[$k]
                                if (Is-PhpRefCell $existing) { $existing = $existing.Value }
                                if ((Is-PhpArray $existing) -and (Is-PhpArray $v)) {
                                    Set-PhpArrayItem $dst (Get-PhpKeyValue $k) (& $mergeRec (Copy-PhpValue $existing) $v) $false
                                } elseif (Is-PhpArray $existing) {
                                    $arrCopy = Copy-PhpValue $existing
                                    Set-PhpArrayItem $arrCopy $null (Copy-PhpValue $v) $true
                                    Set-PhpArrayItem $dst (Get-PhpKeyValue $k) $arrCopy $false
                                } elseif (Is-PhpArray $v) {
                                    $arrNew = New-PhpArray
                                    Set-PhpArrayItem $arrNew $null (Copy-PhpValue $existing) $true
                                    Set-PhpArrayItem $dst (Get-PhpKeyValue $k) (& $mergeRec $arrNew $v) $false
                                } else {
                                    $arrNew = New-PhpArray
                                    Set-PhpArrayItem $arrNew $null (Copy-PhpValue $existing) $true
                                    Set-PhpArrayItem $arrNew $null (Copy-PhpValue $v) $true
                                    Set-PhpArrayItem $dst (Get-PhpKeyValue $k) $arrNew $false
                                }
                            } else {
                                Set-PhpArrayItem $dst (Get-PhpKeyValue $k) (Copy-PhpValue $v) $false
                            }
                        }
                        return $dst
                    }
                    $out = New-PhpArray
                    for ($ai = 0; $ai -lt $callArgs.Count; $ai++) {
                        $arr = Assert-PhpBuiltinArrayArg $callArgs[$ai] 'array_merge_recursive' ($ai + 1) 'arrays'
                        $out = & $mergeRec $out $arr
                    }
                    return $out
                }
                'array_slice' {
                    if ($callArgs.Count -lt 2 -or $callArgs.Count -gt 4) {
                        Assert-PhpStringBuiltinArity 'array_slice' $callArgs 2 4
                    }
                    if (-not (Is-PhpArray $callArgs[0])) {
                        Throw-PhpError 'TypeError' ('array_slice(): Argument #1 ($array) must be of type array, ' + (Get-PhpBuiltinTypeName $callArgs[0]) + ' given')
                    }
                    $arr = $callArgs[0]
                    $count = $arr.Items.Count
                    $start = [int](ConvertTo-PhpBuiltinInteger $callArgs[1] 'array_slice' 2 'offset')
                    if ($start -lt 0) { $start = [Math]::Max(0, $count + $start) }
                    if ($start -gt $count) { $start = $count }
                    $end = $count
                    if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) {
                        $len = [int](ConvertTo-PhpBuiltinInteger $callArgs[2] 'array_slice' 3 'length' $true)
                        if ($len -ge 0) { $end = [Math]::Min($end, $start + $len) }
                        else { $end = [Math]::Max($start, $count + $len) }
                    }
                    $preserve = $false
                    if ($callArgs.Count -eq 4) { $preserve = Is-Truthy $callArgs[3] }
                    $out = New-PhpArray
                    $keys = @($arr.Items.Keys)
                    for ($i=$start; $i -lt $end; $i++) {
                        $k = $keys[$i]
                        $v = $arr.Items[$k]
                        if ($k.IsInteger -and -not $preserve) {
                            Set-PhpArrayItem $out $null $v $true
                        } else {
                            Set-PhpArrayItem $out (Get-PhpKeyValue $k) $v $false
                        }
                    }
                    return $out
                }
                'array_keys' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 3) {
                        Assert-PhpStringBuiltinArity 'array_keys' $callArgs 1 3
                    }
                    if (-not (Is-PhpArray $callArgs[0])) {
                        Throw-PhpError 'TypeError' ('array_keys(): Argument #1 ($array) must be of type array, ' + (Get-PhpBuiltinTypeName $callArgs[0]) + ' given')
                    }
                    $output = New-PhpArray
                    if ($callArgs.Count -ge 2) {
                        $filterVal = $callArgs[1]; if (Is-PhpRefCell $filterVal) { $filterVal = $filterVal.Value }
                        $strictFilter = ($callArgs.Count -ge 3 -and (Is-Truthy $callArgs[2]))
                        foreach ($key in $callArgs[0].Items.Keys) {
                            $candVal = $callArgs[0].Items[$key]; if (Is-PhpRefCell $candVal) { $candVal = $candVal.Value }
                            $matched = if ($strictFilter) { Is-StrictEqual $candVal $filterVal } else { (Compare-Values $candVal $filterVal) -eq 0 }
                            if ($matched) { Set-PhpArrayItem $output $null (Get-PhpKeyValue $key) $true }
                        }
                    } else {
                        foreach ($key in $callArgs[0].Items.Keys) {
                            Set-PhpArrayItem $output $null (Get-PhpKeyValue $key) $true
                        }
                    }
                    return $output
                }
                'array_values' {
                    Assert-PhpStringBuiltinArity 'array_values' $callArgs 1 1
                    $srcArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_values' 1 'array'
                    $output = New-PhpArray
                    $refCtx = if (-not [bool]$srcArr.ReferenceCellsKnownAbsent) { New-PhpReferenceContext @() } else { $null }
                    foreach ($key in $srcArr.Items.Keys) {
                        $v = $srcArr.Items[$key]
                        if (Is-PhpRefCell $v) {
                            if ((Get-PhpRefCellCount $refCtx $v) -le 1) { $v = Copy-PhpValue $v.Value }
                        }
                        Set-PhpArrayItem $output $null $v $true
                    }
                    return $output
                }
                'array_key_first' {
                    Assert-PhpStringBuiltinArity 'array_key_first' $callArgs 1 1
                    $akfArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_key_first' 1 'array'
                    foreach ($key in $akfArr.Items.Keys) {
                        return (Get-PhpKeyValue $key)
                    }
                    return $null
                }
                'array_key_last' {
                    Assert-PhpStringBuiltinArity 'array_key_last' $callArgs 1 1
                    $aklArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_key_last' 1 'array'
                    $last = $null
                    foreach ($key in $aklArr.Items.Keys) { $last = $key }
                    if ($null -ne $last) { return (Get-PhpKeyValue $last) }
                    return $null
                }
                'array_first' {
                    # PHP 8.5: returns the first value, or null for an empty array.
                    Assert-PhpStringBuiltinArity 'array_first' $callArgs 1 1
                    $afArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_first' 1 'array'
                    foreach ($key in $afArr.Items.Keys) {
                        $value=$afArr.Items[$key]
                        if (Is-PhpRefCell $value) { return $value.Value }
                        return $value
                    }
                    return $null
                }
                'array_last' {
                    # PHP 8.5: returns the last value, or null for an empty array.
                    Assert-PhpStringBuiltinArity 'array_last' $callArgs 1 1
                    $alArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_last' 1 'array'
                    $last = $null
                    foreach ($key in $alArr.Items.Keys) { $last = $alArr.Items[$key] }
                    if (Is-PhpRefCell $last) { return $last.Value }
                    return $last
                }
                'in_array' {
                    Assert-PhpStringBuiltinArity 'in_array' $callArgs 2 3
                    $haystackArr = Assert-PhpBuiltinArrayArg $callArgs[1] 'in_array' 2 'haystack'
                    $strict = $false
                    if ($callArgs.Count -eq 3) { $strict = Is-Truthy $callArgs[2] }
                    foreach ($key in $haystackArr.Items.Keys) {
                        $entry = $haystackArr.Items[$key]
                        if ($strict) {
                            if (Is-StrictEqual $callArgs[0] $entry) { return $true }
                        } else {
                            if ((Compare-Values $callArgs[0] $entry) -eq 0) { return $true }
                        }
                    }
                    return $false
                }
                'str_contains' {
                    Assert-PhpStringBuiltinArity 'str_contains' $callArgs 2 2
                    $haystack=ConvertTo-PhpBuiltinBytes $callArgs[0] 'str_contains' 1 'haystack'
                    $needle=ConvertTo-PhpBuiltinBytes $callArgs[1] 'str_contains' 2 'needle'
                    return ((Find-PhpBytes $haystack $needle 0)-ge0)
                }
                'str_starts_with' {
                    Assert-PhpStringBuiltinArity 'str_starts_with' $callArgs 2 2
                    $haystack=ConvertTo-PhpBuiltinBytes $callArgs[0] 'str_starts_with' 1 'haystack'
                    $needle=ConvertTo-PhpBuiltinBytes $callArgs[1] 'str_starts_with' 2 'needle'
                    return (Test-PhpBytesAt $haystack $needle 0)
                }
                'str_ends_with' {
                    Assert-PhpStringBuiltinArity 'str_ends_with' $callArgs 2 2
                    $haystack=ConvertTo-PhpBuiltinBytes $callArgs[0] 'str_ends_with' 1 'haystack'
                    $needle=ConvertTo-PhpBuiltinBytes $callArgs[1] 'str_ends_with' 2 'needle'
                    return (Test-PhpBytesAt $haystack $needle ($haystack.Length-$needle.Length))
                }
                'strpos' {
                    Assert-PhpStringBuiltinArity 'strpos' $callArgs 2 3
                    $haystack=ConvertTo-PhpBuiltinBytes $callArgs[0] 'strpos' 1 'haystack'
                    $needle=ConvertTo-PhpBuiltinBytes $callArgs[1] 'strpos' 2 'needle'
                    $offset=[long]0
                    if($callArgs.Count-eq3){$offset=ConvertTo-PhpBuiltinInteger $callArgs[2] 'strpos' 3 'offset'}
                    if($offset-lt0){$offset=$haystack.Length+$offset}
                    if($offset-lt0 -or $offset-gt$haystack.Length) {
                        Throw-PhpError 'ValueError' 'strpos(): Argument #3 ($offset) must be contained in argument #1 ($haystack)'
                    }
                    $position=Find-PhpBytes $haystack $needle $offset
                    if($position-lt0){return $false};return [long]$position
                }
                'substr' {
                    Assert-PhpStringBuiltinArity 'substr' $callArgs 2 3
                    $bytes=ConvertTo-PhpBuiltinBytes $callArgs[0] 'substr' 1 'string'
                    $offset=ConvertTo-PhpBuiltinInteger $callArgs[1] 'substr' 2 'offset'
                    $length=$null
                    if($callArgs.Count-eq3 -and $null-ne$callArgs[2]){$length=ConvertTo-PhpBuiltinInteger $callArgs[2] 'substr' 3 'length'}
                    return $bytes.Slice($offset,$length)
                }
                { $_ -in @('strstr','strchr','stristr') } {
                    $fnLow = ConvertTo-PhpAsciiLower $_
                    Assert-PhpStringBuiltinArity $fnLow $callArgs 2 3
                    $haystack = ConvertTo-PhpBuiltinBytes $callArgs[0] $fnLow 1 'haystack'
                    $needle = ConvertTo-PhpBuiltinBytes $callArgs[1] $fnLow 2 'needle'
                    $before = if ($callArgs.Count -eq 3) { Is-Truthy $callArgs[2] } else { $false }
                    if ($needle.Length -eq 0) {
                        if ($before) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                        return $haystack
                    }
                    $pos = if ($fnLow -ceq 'stristr') {
                        Find-PhpBytes ($haystack.LowerAscii()) ($needle.LowerAscii()) 0
                    } else {
                        Find-PhpBytes $haystack $needle 0
                    }
                    if ($pos -lt 0) { return $false }
                    if ($before) { return $haystack.Slice([long]0, [long]$pos) }
                    return $haystack.Slice([long]$pos, $null)
                }
                'str_replace' {
                    if ($callArgs.Count -lt 3 -or $callArgs.Count -gt 4) {
                        Throw-PhpError 'ArgumentCountError' ('str_replace() expects between 3 and 4 arguments, ' + $callArgs.Count + ' given') 'ALL PHP: str_replace() expects between 3 and 4 arguments'
                    }
                    [long]$repTotal = 0
                    $repRes = Invoke-PhpByteReplace $callArgs[0] $callArgs[1] $callArgs[2] ([ref]$repTotal)
                    if ($callArgs.Count -eq 4) {
                        if (Is-PhpRefCell $callArgs[3]) {
                            Set-PhpRefCellValue $callArgs[3] $repTotal $false
                        } elseif ($isCli -or $PhpDiagnostics) {
                            Write-PhpDiagnostic 2 'str_replace(): Argument #4 ($count) must be passed by reference, value given'
                        }
                    }
                    return $repRes
                }
                'explode' {
                    Assert-PhpStringBuiltinArity 'explode' $callArgs 2 3
                    $separator=ConvertTo-PhpBuiltinBytes $callArgs[0] 'explode' 1 'separator'
                    $subject=ConvertTo-PhpBuiltinBytes $callArgs[1] 'explode' 2 'string'
                    $limit=[long]::MaxValue
                    if($callArgs.Count-eq3){$limit=ConvertTo-PhpBuiltinInteger $callArgs[2] 'explode' 3 'limit'}
                    if($separator.Length-eq0){Throw-PhpError 'ValueError' 'explode(): Argument #1 ($separator) must not be empty'}
                    if($limit-eq0){$limit=[long]1}
                    $parts=[Collections.Generic.List[object]]::new();$start=[long]0
                    while($start-le$subject.Length) {
                        if($limit-gt0 -and [long]$parts.Count-ge$limit-1){[void]$parts.Add($subject.Slice($start,$null));break}
                        $found=Find-PhpBytes $subject $separator $start
                        if($found-lt0){[void]$parts.Add($subject.Slice($start,$null));break}
                        [void]$parts.Add($subject.Slice($start,$found-$start));$start=$found+$separator.Length
                    }
                    $take=[long]$parts.Count
                    if($limit-lt0){$take=[Math]::Max([long]0,$take+$limit)}
                    $out=New-PhpArray
                    for($i=0;$i-lt$take;$i++){Set-PhpArrayItem $out $null $parts[$i] $true}
                    return $out
                }
                { $_ -in @('implode','join') } {
                    $joinFn = ConvertTo-PhpAsciiLower $_
                    Assert-PhpStringBuiltinArity $joinFn $callArgs 1 2
                    $separator=[AllPhp.ByteValues.PhpBytes]::Empty;$items=$null
                    if($callArgs.Count-eq1) {
                        $items=$callArgs[0]
                        if(-not(Is-PhpArray $items)){Throw-PhpError 'TypeError' ($joinFn+'(): Argument #1 ($array) must be of type array, '+(Get-PhpBuiltinTypeName $items)+' given')}
                    } else {
                        $separator=ConvertTo-PhpBuiltinBytes $callArgs[0] $joinFn 1 'separator' 'array|string'
                        $items=$callArgs[1]
                        if(-not(Is-PhpArray $items)){Throw-PhpError 'TypeError' ($joinFn+'(): Argument #2 ($array) must be of type ?array, '+(Get-PhpBuiltinTypeName $items)+' given')}
                    }
                    $builder=[AllPhp.ByteValues.PhpByteBuilder]::new();$first=$true
                    foreach($key in $items.Items.Keys) {
                        if(-not$first){$builder.Append($separator)};$first=$false
                        $builder.Append((To-PhpBytes $items.Items[$key]))
                    }
                    return $builder.ToPhpBytes()
                }
                'print_r' {
                    Assert-PhpStringBuiltinArity 'print_r' $callArgs 1 2
                    $printed = Format-PhpBytesPrintR $callArgs[0] 0
                    if ($callArgs.Count -eq 2 -and (Is-Truthy $callArgs[1])) { return $printed }
                    Write-PhpBytes $printed
                    return $true
                }
                'define' {
                    if ($callArgs.Count -ne 2) {
                        Throw-PhpError 'ArgumentCountError' ('define() expects exactly 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $constName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'define' 1 'constant_name')
                    if ($constName.Length -gt 1 -and $constName.StartsWith('\')) { $constName = $constName.Substring(1) }
                    if ($constName.Contains('::')) {
                        Throw-PhpError 'ValueError' 'define(): Argument #1 ($constant_name) cannot be a class constant'
                    }
                    if ($constName -ieq 'true' -or $constName -ieq 'false' -or $constName -ieq 'null' -or
                        $constName -ceq '__COMPILER_HALT_OFFSET__' -or
                        $state.Constants.ContainsKey($constName) -or $phpConstants.ContainsKey($constName)) {
                        Write-PhpDiagnostic 2 ('Constant ' + $constName + ' already defined, this will be an error in PHP 9')
                        return $false
                    }
                    $sanitizeConstAncestors = [System.Collections.Generic.List[object]]::new()
                    $sanitizeConstValue = $null
                    $sanitizeConstValue = {
                        param($v)
                        while (Is-PhpRefCell $v) { $v = $v.Value }
                        if (Is-PhpArray $v) {
                            foreach ($anc in $sanitizeConstAncestors) {
                                if ([object]::ReferenceEquals($anc, $v)) {
                                    Throw-PhpError 'ValueError' 'define(): Argument #2 ($value) cannot be a recursive array'
                                }
                            }
                            [void]$sanitizeConstAncestors.Add($v)
                            try {
                                $arrOut = New-PhpArray
                                foreach ($ck in @($v.Items.Keys)) {
                                    $elemVal = & $sanitizeConstValue ($v.Items[$ck])
                                    Set-PhpArrayItem $arrOut $ck $elemVal $false
                                }
                                return $arrOut
                            } finally {
                                $sanitizeConstAncestors.RemoveAt($sanitizeConstAncestors.Count - 1)
                            }
                        }
                        return (Copy-PhpValue $v)
                    }
                    $state.Constants[$constName] = & $sanitizeConstValue $callArgs[1]
                    return $true
                }
                'defined' {
                    if ($callArgs.Count -ne 1) { Assert-PhpStringBuiltinArity 'defined' $callArgs 1 1 }
                    $constName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'defined' 1 'constant_name')
                    if ($constName.Length -gt 1 -and $constName.StartsWith('\')) { $constName = $constName.Substring(1) }
                    if ($constName.Contains('::')) { return (Resolve-PhpClassConstantBySpec $constName $true) }
                    if ($constName -ceq '__COMPILER_HALT_OFFSET__') {
                        return ($null -ne $state.ActiveSourceUnit -and
                            $state.SourceUnitArtifacts.ContainsKey($state.ActiveSourceUnit) -and
                            $null -ne $state.SourceUnitArtifacts[$state.ActiveSourceUnit].CompilerHaltOffset)
                    }
                    return ($state.Constants.ContainsKey($constName) -or $phpConstants.ContainsKey($constName))
                }
                'constant' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('constant() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $savedConstBuiltin = $state.ActiveBuiltinFrame
                    $constStackIdx = $state.CallStack.Count
                    if ($null -ne $savedConstBuiltin) { [void]$state.CallStack.Add($savedConstBuiltin); $state.ActiveBuiltinFrame = $null }
                    try {
                        $constName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'constant' 1 'name')
                        if ($constName.Length -gt 1 -and $constName.StartsWith('\')) { $constName = $constName.Substring(1) }
                        if ($constName.Contains('::')) { return (Resolve-PhpClassConstantBySpec $constName $false) }
                        if ($constName -ceq '__COMPILER_HALT_OFFSET__' -and
                            $null -ne $state.ActiveSourceUnit -and
                            $state.SourceUnitArtifacts.ContainsKey($state.ActiveSourceUnit) -and
                            $null -ne $state.SourceUnitArtifacts[$state.ActiveSourceUnit].CompilerHaltOffset) {
                            return [long]$state.SourceUnitArtifacts[$state.ActiveSourceUnit].CompilerHaltOffset
                        }
                        if ($state.Constants.ContainsKey($constName)) {
                            if ($state.ConstantAttributes.ContainsKey($constName)) {
                                Invoke-PhpDeprecatedAttributeEmit $state.ConstantAttributes[$constName] $null ('Constant ' + $constName) '' ('const:' + $constName)
                            }
                            return (ConvertTo-PhpOwnedValue $state.Constants[$constName])
                        }
                        if ($phpConstants.ContainsKey($constName)) {
                            if ($constName -ceq 'E_STRICT' -and ($isCli -or $PhpDiagnostics)) {
                                Write-PhpDiagnostic 8192 'Constant E_STRICT is deprecated since 8.4, the error level was removed'
                            }
                            if ($constName -ceq 'MT_RAND_PHP' -and ($isCli -or $PhpDiagnostics)) {
                                Write-PhpDiagnostic 8192 'Constant MT_RAND_PHP is deprecated since 8.3, as it uses a biased non-standard variant of Mt19937'
                            }
                            if (($constName -ceq 'FILTER_SANITIZE_STRING' -or $constName -ceq 'FILTER_SANITIZE_STRIPPED') -and ($isCli -or $PhpDiagnostics)) {
                                Write-PhpDiagnostic 8192 ('Constant ' + $constName + ' is deprecated since 8.1, use htmlspecialchars() instead')
                            }
                            return (ConvertTo-PhpOwnedValue $phpConstants[$constName])
                        }
                        Throw-PhpError 'Error' ('Undefined constant "' + $constName + '"')
                    } finally {
                        if ($null -ne $savedConstBuiltin) {
                            if ($state.CallStack.Count -gt $constStackIdx) { $state.CallStack.RemoveAt($constStackIdx) }
                            $state.ActiveBuiltinFrame = $savedConstBuiltin
                        }
                    }
                }
                'error_reporting' {
                    $previous = $state.ErrorReporting
                    if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) {
                        $erPolicy = Get-PhpBuiltinCallPolicy
                        $erCtx = [pscustomobject]@{ Display='error_reporting'; Role='argument'; Number=1; Parameter='error_level'; Policy=$null; Definition=$null }
                        $state.ErrorReporting = Convert-PhpTypedValue $callArgs[0] '?int' 'argument #1 ($error_level)' ([bool]$erPolicy.ArgumentStrict) $erCtx
                    }
                    return [long]$previous
                }
                { $_ -in @('ini_set','ini_alter') } {
                    Assert-PhpStringBuiltinArity ($name.ToLowerInvariant()) $callArgs 2 2
                    $iniName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] ($name.ToLowerInvariant()) 1 'option')
                    $newVal = if ($null -eq $callArgs[1]) { '' } else { To-PhpText $callArgs[1] }
                    $previous = $false
                    if ($state.Ini.ContainsKey($iniName)) { $previous = $state.Ini[$iniName] }
                    elseif ($iniName -ceq 'pcre.backtrack_limit') { $previous = '1000000' }
                    elseif ($iniName -ceq 'pcre.recursion_limit') { $previous = '100000' }
                    elseif ($iniName -ceq 'pcre.jit') { $previous = '1' }
                    elseif ($iniName -in @('iconv.input_encoding','iconv.output_encoding','iconv.internal_encoding','input_encoding','output_encoding','internal_encoding')) { $previous = '' }
                    elseif ($iniName -ceq 'default_charset') { $previous = 'UTF-8' }
                    if ($iniName -ceq 'zend.assertions') {
                        $initAssert = if ($state.PSObject.Properties['InitialZendAssertions']) { [string]$state.InitialZendAssertions } else { '1' }
                        if ($newVal -cnotin @('-1','0','1')) {
                            $newNum = To-PhpInt (To-Number $callArgs[1])
                            $newVal = $newNum.ToString([Globalization.CultureInfo]::InvariantCulture)
                        }
                        if ($initAssert -ceq '-1' -or $newVal -ceq '-1') {
                            Write-PhpDiagnostic 2 'zend.assertions may be completely enabled or disabled only in php.ini'
                            return $false
                        }
                    }
                    if ($iniName -ceq 'fiber.stack_size') {
                        $stackLim = Parse-PhpQuantity $newVal
                        if ($stackLim -lt 0) {
                            Write-PhpDiagnostic 2 'fiber.stack_size must be a positive number'
                            return $false
                        }
                    }
                    if ($iniName -ceq 'zend.exception_string_param_max_len') {
                        $exStrMax = [long]0
                        if (-not [long]::TryParse($newVal.Trim(), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$exStrMax) -or $exStrMax -lt 0 -or $exStrMax -gt 1000000) {
                            return $false
                        }
                        $newVal = [string]$exStrMax
                    }
                    if ($iniName -ceq 'open_basedir') {
                        if (-not (Initialize-PhpOpenBasedir $newVal $false)) { return $false }
                        $state.Ini['open_basedir'] = $newVal
                        return $previous
                    }
                    if ($iniName -ceq 'error_log') {
                        if ($newVal.Length -gt 0 -and $newVal -cne 'syslog') {
                            if (-not (Test-PhpOpenBasedir $newVal 'ini_set' $true)) { return $false }
                        }
                        $state.Ini['error_log'] = $newVal
                        return $previous
                    }
                    if ($iniName -ceq 'max_memory_limit') {
                        return $false
                    }
                    if ($iniName -ceq 'memory_limit') {
                        $parsedLim = Parse-PhpQuantity $newVal
                        if ($state.ContainsKey('MaxMemoryLimitBytes') -and [long]$state['MaxMemoryLimitBytes'] -ge 0) {
                            $maxCap = [long]$state['MaxMemoryLimitBytes']
                            if ($parsedLim -lt 0 -or $parsedLim -gt $maxCap) {
                                if ($parsedLim -gt $maxCap) {
                                    Write-PhpDiagnostic 2 ('Failed to set memory_limit to ' + $parsedLim + ' bytes. Setting to max_memory_limit instead (currently: ' + $maxCap + ' bytes)')
                                }
                                $state.MemoryLimitBytes = $maxCap
                                $state.Ini['memory_limit'] = [string]$state['MaxMemoryLimitRaw']
                                return $previous
                            }
                        }
                        if ($parsedLim -ge 0 -and $state.MemoryBytes -gt $parsedLim) {
                            Write-PhpDiagnostic 2 ("Failed to set memory limit to " + $parsedLim + " bytes (Current memory usage is " + $state.MemoryBytes + " bytes)")
                            return $false
                        }
                        $state.MemoryLimitBytes = $parsedLim
                        $state.Ini['memory_limit'] = $newVal
                        return $previous
                    }
                    if ($iniName -ceq 'arg_separator.output' -and $newVal.Length -eq 0) {
                        return $false
                    }
                    if ($iniName -ceq 'bcmath.scale') {
                        [long]$bcSc = 0
                        if (-not [long]::TryParse($newVal.Trim(), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$bcSc) -or $bcSc -lt 0 -or $bcSc -gt 2147483647) {
                            return $false
                        }
                        $state.Ini['bcmath.scale'] = [string]$bcSc
                        return $previous
                    }
                    $state.Ini[$iniName] = $newVal
                    if ($iniName -ceq 'error_reporting') { $state.ErrorReporting = To-PhpInt (To-Number $callArgs[1]) }
                    elseif ($iniName -ceq 'max_execution_time') {
                        $sec = To-PhpInt (To-Number $callArgs[1])
                        $state.MaxExecSeconds = $sec
                        if ($null -ne $state.ExecStopwatch) { $state.ExecStopwatch.Restart() }
                    }
                    elseif ($iniName -ceq 'zend.enable_gc') {
                        $gcRaw = $newVal.Trim().ToLowerInvariant()
                        $gcOn = ($gcRaw -notin @('0','false','off','no',''))
                        $state.GcEnabled = $gcOn
                        $state.Ini['zend.enable_gc'] = if ($gcOn) { '1' } else { '0' }
                    }
                    return $previous
                }
                'ini_get' {
                    Assert-PhpStringBuiltinArity 'ini_get' $callArgs 1 1
                    $iniName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'ini_get' 1 'option')
                    if ($state.Ini.ContainsKey($iniName)) { return $state.Ini[$iniName] }
                    if ($iniName -ceq 'filter.default') { return (To-PhpBytes 'unsafe_raw') }
                    if ($iniName -ceq 'filter.default_flags') { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    if ($iniName -ceq 'pcre.backtrack_limit') { return (To-PhpBytes '1000000') }
                    if ($iniName -ceq 'pcre.recursion_limit') { return (To-PhpBytes '100000') }
                    if ($iniName -ceq 'pcre.jit') { return (To-PhpBytes '1') }
                    if ($iniName -ceq 'default_charset') { return (To-PhpBytes 'UTF-8') }
                    if ($iniName -in @('iconv.input_encoding','iconv.internal_encoding','iconv.output_encoding','input_encoding','internal_encoding','output_encoding')) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    return $false
                }
                'ini_restore' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('ini_restore() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $iniName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'ini_restore' 1 'option')
                    $snap = if ($state.ContainsKey('InitialIniSnapshot')) { $state['InitialIniSnapshot'] } else { $null }
                    if ($null -ne $snap -and $snap.ContainsKey($iniName)) {
                        $restVal = [string]$snap[$iniName]
                        $state.Ini[$iniName] = $restVal
                    } else {
                        [void]$state.Ini.Remove($iniName)
                        $restVal = ''
                    }
                    if ($iniName -ceq 'error_reporting') {
                        $erRest = [long]30719
                        [void][long]::TryParse($restVal, [ref]$erRest)
                        $state.ErrorReporting = $erRest
                    } elseif ($iniName -ceq 'memory_limit') {
                        $state.MemoryLimitBytes = if ($restVal.Length -gt 0) { Parse-PhpQuantity $restVal } else { [long]134217728 }
                    } elseif ($iniName -ceq 'max_execution_time') {
                        $secRest = [long]0
                        [void][long]::TryParse($restVal, [ref]$secRest)
                        $state.MaxExecSeconds = $secRest
                    } elseif ($iniName -ceq 'zend.enable_gc') {
                        $gcRawR = $restVal.Trim().ToLowerInvariant()
                        $state.GcEnabled = ($gcRawR -notin @('0','false','off','no',''))
                    }
                    return $null
                }
                'ini_parse_quantity' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('ini_parse_quantity() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $rawQty = To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'ini_parse_quantity' 1 'shorthand')
                    $s = $rawQty.Trim()
                    if ($s.Length -eq 0) {
                        Write-PhpDiagnostic 2 ('Invalid quantity "' + $rawQty + '": no valid leading digits, interpreting as "0" for backwards compatibility')
                        return [long]0
                    }
                    $neg = $false
                    $pos = 0
                    if ($s[0] -ceq '-') { $neg = $true; $pos = 1 }
                    elseif ($s[0] -ceq '+') { $pos = 1 }
                    if ($pos -ge $s.Length) {
                        Write-PhpDiagnostic 2 ('Invalid quantity "' + $rawQty + '": no valid leading digits, interpreting as "0" for backwards compatibility')
                        return [long]0
                    }
                    $base = 10
                    $digitRx = '[0-9]'
                    $usedBasePrefix = $false
                    if (($pos + 1) -lt $s.Length -and $s[$pos] -ceq '0') {
                        $pfx = [char]::ToLowerInvariant($s[$pos + 1])
                        if ($pfx -ceq 'x') { $base = 16; $digitRx = '[0-9a-fA-F]'; $pos += 2; $usedBasePrefix = $true }
                        elseif ($pfx -ceq 'b') { $base = 2; $digitRx = '[01]'; $pos += 2; $usedBasePrefix = $true }
                        elseif ($pfx -ceq 'o') { $base = 8; $digitRx = '[0-7]'; $pos += 2; $usedBasePrefix = $true }
                        elseif ($s[$pos + 1] -cmatch '[0-7]') { $base = 8; $digitRx = '[0-7]' }
                    }
                    if ($usedBasePrefix) {
                        if ($pos -ge $s.Length -or ([string]$s[$pos]) -cnotmatch $digitRx) {
                            Write-PhpDiagnostic 2 ('Invalid quantity "' + $rawQty + '": no digits after base prefix, interpreting as "0" for backwards compatibility')
                            return [long]0
                        }
                    } elseif (([string]$s[$pos]) -cnotmatch '[0-9]') {
                        Write-PhpDiagnostic 2 ('Invalid quantity "' + $rawQty + '": no valid leading digits, interpreting as "0" for backwards compatibility')
                        return [long]0
                    }
                    $digitsSb = [System.Text.StringBuilder]::new()
                    while ($pos -lt $s.Length) {
                        $cStr = [string]$s[$pos]
                        if ($cStr -cmatch $digitRx) { [void]$digitsSb.Append($s[$pos]); $pos++; continue }
                        break
                    }
                    $valBig = [System.Numerics.BigInteger]::Zero
                    $baseBig = [System.Numerics.BigInteger]::new($base)
                    foreach ($ch in $digitsSb.ToString().ToCharArray()) {
                        $dv = if ($ch -ge '0' -and $ch -le '9') { [int]$ch - [int][char]'0' }
                              elseif ($ch -ge 'a' -and $ch -le 'f') { 10 + [int]$ch - [int][char]'a' }
                              else { 10 + [int]$ch - [int][char]'A' }
                        $valBig = ($valBig * $baseBig) + [System.Numerics.BigInteger]::new($dv)
                    }
                    $tail = if ($pos -lt $s.Length) { $s.Substring($pos).Trim() } else { '' }
                    if ($tail.Length -gt 0) {
                        $lastChRaw = $tail[$tail.Length - 1]
                        $lastCh = [char]::ToLowerInvariant($lastChRaw)
                        $leadPart = $s.Substring(0, $pos)
                        if ($lastCh -in @([char]'k',[char]'m',[char]'g')) {
                            if ($tail.Length -gt 1) {
                                Write-PhpDiagnostic 2 ('Invalid quantity "' + $rawQty + '", interpreting as "' + $leadPart + ' ' + $lastChRaw + '" for backwards compatibility')
                            }
                            $mult = switch ($lastCh) { 'k' { 1024 } 'm' { 1048576 } 'g' { 1073741824 } }
                            $valBig = $valBig * [System.Numerics.BigInteger]::new($mult)
                        } else {
                            Write-PhpDiagnostic 2 ('Invalid quantity "' + $rawQty + '": unknown multiplier "' + $lastChRaw + '", interpreting as "' + $leadPart + '" for backwards compatibility')
                        }
                    }
                    if ($neg) { $valBig = [System.Numerics.BigInteger]::Negate($valBig) }
                    $mask64 = ([System.Numerics.BigInteger]::One -shl 64) - [System.Numerics.BigInteger]::One
                    $u64 = [uint64]([System.Numerics.BigInteger]::op_BitwiseAnd($valBig, $mask64))
                    return [long]([System.BitConverter]::ToInt64([System.BitConverter]::GetBytes($u64), 0))
                }
                'parse_ini_file' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 3) {
                        $modeMsg = if ($callArgs.Count -lt 1) { 'at least 1 argument' } else { 'at most 3 arguments' }
                        Throw-PhpError 'ArgumentCountError' ('parse_ini_file() expects ' + $modeMsg + ', ' + $callArgs.Count + ' given')
                    }
                    $iniFileRaw = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'parse_ini_file' 1 'filename')
                    $procSec = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinBoolean $callArgs[1] 'parse_ini_file' 2 'process_sections' } else { $false }
                    $scanMode = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'parse_ini_file' 3 'scanner_mode' } else { [long]0 }
                    if ($scanMode -notin @([long]0, [long]1, [long]2)) {
                        Write-PhpDiagnostic 2 'Invalid scanner mode'
                        return $false
                    }
                    $canonIni = Get-PhpCanonicalPath $iniFileRaw
                    if (-not (Test-PhpOpenBasedir $iniFileRaw 'parse_ini_file' $true $canonIni)) {
                        Write-PhpDiagnostic 2 ('parse_ini_file(' + $canonIni + '): Failed to open stream: Operation not permitted')
                        return $false
                    }
                    if (-not [IO.File]::Exists($canonIni)) {
                        Write-PhpDiagnostic 2 ('parse_ini_file(' + $iniFileRaw + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    $iniSrc = [IO.File]::ReadAllText($canonIni)
                    return (Invoke-PhpParseIniContent $iniSrc $procSec $scanMode $canonIni)
                }
                'parse_ini_string' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 3) {
                        $modeMsg = if ($callArgs.Count -lt 1) { 'at least 1 argument' } else { 'at most 3 arguments' }
                        Throw-PhpError 'ArgumentCountError' ('parse_ini_string() expects ' + $modeMsg + ', ' + $callArgs.Count + ' given')
                    }
                    $iniSrc = To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'parse_ini_string' 1 'ini_string')
                    $procSec = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinBoolean $callArgs[1] 'parse_ini_string' 2 'process_sections' } else { $false }
                    $scanMode = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'parse_ini_string' 3 'scanner_mode' } else { [long]0 }
                    if ($scanMode -notin @([long]0, [long]1, [long]2)) {
                        Throw-PhpError 'ValueError' 'parse_ini_string(): Argument #3 ($scanner_mode) must be one of INI_SCANNER_NORMAL, INI_SCANNER_RAW, or INI_SCANNER_TYPED'
                    }
                    return (Invoke-PhpParseIniContent $iniSrc $procSec $scanMode)
                }
                'set_error_handler' {
                    Assert-PhpStringBuiltinArity 'set_error_handler' $callArgs 1 2
                    $ehCb = $callArgs[0]; if (Is-PhpRefCell $ehCb) { $ehCb = $ehCb.Value }
                    if ($null -ne $ehCb) { [void](Assert-PhpValueCallable $ehCb 'set_error_handler') }
                    $ehMask = if ($callArgs.Count -eq 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'set_error_handler' 2 'error_levels' } else { [long]-1 }
                    $previous = $state.ErrorHandler
                    [void]$state.ErrorHandlerStack.Add(@($state.ErrorHandler, $state.ErrorHandlerMask))
                    $state.ErrorHandler = $callArgs[0]
                    $state.ErrorHandlerMask = $ehMask
                    return $previous
                }
                'restore_error_handler' {
                    if ($state.ErrorHandlerStack.Count -gt 0) {
                        $entry = $state.ErrorHandlerStack[$state.ErrorHandlerStack.Count - 1]
                        $state.ErrorHandlerStack.RemoveAt($state.ErrorHandlerStack.Count - 1)
                        $state.ErrorHandler = $entry[0]
                        $state.ErrorHandlerMask = $entry[1]
                    }
                    return $true
                }
                'get_error_handler' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('get_error_handler() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return $state.ErrorHandler
                }
                'set_exception_handler' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('set_exception_handler() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $cbArg = $callArgs[0]
                    if ($null -ne $cbArg) {
                        $cbArg = Assert-PhpValueCallable $cbArg 'set_exception_handler'
                    }
                    $previous = $state.ExceptionHandler
                    [void]$state.ExceptionHandlerStack.Add($state.ExceptionHandler)
                    $state.ExceptionHandler = $cbArg
                    $state.ExceptionHandlerModSeq++
                    return $previous
                }
                'restore_exception_handler' {
                    if ($callArgs.Count -ne 0) {
                        Throw-PhpError 'ArgumentCountError' ('restore_exception_handler() expects exactly 0 arguments, ' + $callArgs.Count + ' given')
                    }
                    if ($state.ExceptionHandlerStack.Count -gt 0) {
                        $state.ExceptionHandler = $state.ExceptionHandlerStack[$state.ExceptionHandlerStack.Count - 1]
                        $state.ExceptionHandlerStack.RemoveAt($state.ExceptionHandlerStack.Count - 1)
                    }
                    $state.ExceptionHandlerModSeq++
                    return $true
                }
                'get_exception_handler' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('get_exception_handler() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return $state.ExceptionHandler
                }
                'error_get_last' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('error_get_last() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    $le = $state['LastError']
                    if ($null -eq $le) { return $null }
                    $arr = New-PhpArray
                    Set-PhpArrayItem $arr 'type' ([long]$le.type) $false
                    Set-PhpArrayItem $arr 'message' (Copy-PhpValue $le.message) $false
                    Set-PhpArrayItem $arr 'file' (Copy-PhpValue $le.file) $false
                    Set-PhpArrayItem $arr 'line' ([long]$le.line) $false
                    return $arr
                }
                'error_clear_last' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('error_clear_last() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    $state['LastError'] = $null
                    return $null
                }
                'php_ini_loaded_file' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('php_ini_loaded_file() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return $false
                }
                'php_ini_scanned_files' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('php_ini_scanned_files() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return $false
                }
                'extension_loaded' {
                    if ($callArgs.Count -ne 1) { Throw-PhpError 'ArgumentCountError' ('extension_loaded() expects exactly 1 argument, ' + $callArgs.Count + ' given') }
                    $extName = (Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'extension_loaded' 1 'extension')).ToLowerInvariant()
                    return ($extName -in @('bcmath','calendar','core','ctype','date','filter','hash','iconv','json','libxml','pcre','random','reflection','spl','standard','tokenizer','uri','xml','xmlreader','xmlwriter'))
                }
                'get_loaded_extensions' {
                    if ($callArgs.Count -gt 1) { Throw-PhpError 'ArgumentCountError' ('get_loaded_extensions() expects at most 1 argument, ' + $callArgs.Count + ' given') }
                    $zendExt = if ($callArgs.Count -eq 1) { ConvertTo-PhpBuiltinBoolean $callArgs[0] 'get_loaded_extensions' 1 'zend_extensions' } else { $false }
                    $arr = New-PhpArray
                    if (-not $zendExt) {
                        foreach ($en in @('Core','bcmath','calendar','ctype','date','filter','hash','iconv','json','libxml','pcre','random','Reflection','SPL','standard','tokenizer','uri','xml','xmlreader','xmlwriter')) {
                            Set-PhpArrayItem $arr $null (To-PhpBytes $en) $true
                        }
                    }
                    return $arr
                }
                'stream_wrapper_register' {
                    if ($callArgs.Count -lt 2 -or $callArgs.Count -gt 3) {
                        Throw-PhpError 'ArgumentCountError' ('stream_wrapper_register() expects between 2 and 3 arguments, ' + $callArgs.Count + ' given')
                    }
                    $proto = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'stream_wrapper_register' 1 'protocol')
                    $wCls = (Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'stream_wrapper_register' 2 'class')).TrimStart('\')
                    if ($state['StreamWrappers'].ContainsKey($proto)) {
                        Write-PhpDiagnostic 2 ('stream_wrapper_register(): Protocol ' + $proto + ':// is already defined.')
                        return $false
                    }
                    $state['StreamWrappers'][$proto] = $wCls
                    return $true
                }
                'stream_filter_register' {
                    if ($callArgs.Count -ne 2) {
                        Throw-PhpError 'ArgumentCountError' ('stream_filter_register() expects exactly 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $fltName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'stream_filter_register' 1 'filter_name')
                    $fltCls = (Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'stream_filter_register' 2 'class')).TrimStart('\')
                    if ([string]::IsNullOrEmpty($fltName)) {
                        Throw-PhpError 'ValueError' 'stream_filter_register(): Argument #1 ($filter_name) cannot be empty'
                    }
                    if ([string]::IsNullOrEmpty($fltCls)) {
                        Throw-PhpError 'ValueError' 'stream_filter_register(): Argument #2 ($class) cannot be empty'
                    }
                    if (-not $state.ContainsKey('StreamFilters') -or $null -eq $state['StreamFilters']) {
                        $state['StreamFilters'] = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::Ordinal)
                    }
                    if ($state['StreamFilters'].ContainsKey($fltName)) {
                        Write-PhpDiagnostic 2 ('stream_filter_register(): Filter ' + $fltName + ' is already registered')
                        return $false
                    }
                    $state['StreamFilters'][$fltName] = $fltCls
                    return $true
                }
                'stream_bucket_make_writeable' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('stream_bucket_make_writeable() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $brig = $callArgs[0]; if (Is-PhpRefCell $brig) { $brig = $brig.Value }
                    if ($null -eq $brig -or -not ($brig -is [pscustomobject] -and $brig.PSObject.Properties['Buckets'] -and $null -ne $brig.Buckets)) {
                        Throw-PhpError 'TypeError' ('stream_bucket_make_writeable(): Argument #1 ($brigade) must be of type resource, ' + (Get-PhpBuiltinTypeName $brig) + ' given')
                    }
                    if ($brig.Buckets.Count -gt 0) { return ($brig.Buckets.Dequeue()) }
                    return $null
                }
                'stream_bucket_append' {
                    if ($callArgs.Count -ne 2) {
                        Throw-PhpError 'ArgumentCountError' ('stream_bucket_append() expects exactly 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $brig = $callArgs[0]; if (Is-PhpRefCell $brig) { $brig = $brig.Value }
                    $bkt = $callArgs[1]; if (Is-PhpRefCell $bkt) { $bkt = $bkt.Value }
                    if ($null -eq $brig -or -not ($brig -is [pscustomobject] -and $brig.PSObject.Properties['Buckets'] -and $null -ne $brig.Buckets)) {
                        Throw-PhpError 'TypeError' ('stream_bucket_append(): Argument #1 ($brigade) must be of type resource, ' + (Get-PhpBuiltinTypeName $brig) + ' given')
                    }
                    if ($null -eq $bkt -or -not (Is-PhpObject $bkt)) {
                        Throw-PhpError 'TypeError' ('stream_bucket_append(): Argument #2 ($bucket) must be of type object, ' + (Get-PhpBuiltinTypeName $bkt) + ' given')
                    }
                    $brig.Buckets.Enqueue($bkt)
                    return $null
                }
                'stream_bucket_new' {
                    if ($callArgs.Count -ne 2) {
                        Throw-PhpError 'ArgumentCountError' ('stream_bucket_new() expects exactly 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $stream = $callArgs[0]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                    if ($null -eq $stream -or -not ($stream -is [pscustomobject] -and (($stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource) -or ($stream.PSObject.Properties['PhpType'] -and $stream.PhpType -ceq 'resource')))) {
                        Throw-PhpError 'TypeError' ('stream_bucket_new(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $stream) + ' given')
                    }
                    $bufBytes = ConvertTo-PhpBuiltinBytes $callArgs[1] 'stream_bucket_new' 2 'buffer'
                    $bProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    $bProps['bucket'] = $null
                    $bProps['data'] = $bufBytes
                    $bProps['datalen'] = [long]$bufBytes.Length
                    return [pscustomobject]@{ PhpType='object'; Id=(New-PhpObjectId); Class='stdClass'; Props=$bProps }
                }
                'stream_wrapper_unregister' {
                    Assert-PhpStringBuiltinArity 'stream_wrapper_unregister' $callArgs 1 1
                    $proto = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'stream_wrapper_unregister' 1 'protocol')
                    if (-not $state['StreamWrappers'].ContainsKey($proto)) {
                        Write-PhpDiagnostic 2 ('stream_wrapper_unregister(): Unable to unregister protocol ' + $proto + '://')
                        return $false
                    }
                    [void]$state['StreamWrappers'].Remove($proto)
                    return $true
                }
                'clone' {
                    $objArg = $null; $hasObj = $false; $withArg = $null; $hasWith = $false
                    $cPos = 0; $cNamed = $false
                    foreach ($ca in $callArgs) {
                        if ($null -ne $ca -and $ca.PSObject.Properties['PhpType'] -and $ca.PhpType -ceq 'named_argument') {
                            $cNamed = $true
                            if ($ca.Name -ceq 'object') {
                                if ($hasObj) { Throw-PhpError 'Error' 'Named parameter $object overwrites previous argument' }
                                $objArg = $ca.Value; $hasObj = $true
                            } elseif ($ca.Name -ceq 'withProperties') {
                                if ($hasWith) { Throw-PhpError 'Error' 'Named parameter $withProperties overwrites previous argument' }
                                $withArg = $ca.Value; $hasWith = $true
                            } else {
                                Throw-PhpError 'Error' ('Unknown named parameter $' + $ca.Name)
                            }
                        } else {
                            if ($cNamed) { Throw-PhpError 'Error' 'Cannot use positional argument after named argument' }
                            if ($cPos -eq 0) { $objArg = $ca; $hasObj = $true }
                            elseif ($cPos -eq 1) { $withArg = $ca; $hasWith = $true }
                            else { Throw-PhpError 'ArgumentCountError' ('clone() expects at most 2 arguments, ' + $callArgs.Count + ' given') }
                            $cPos++
                        }
                    }
                    if (-not $hasObj) { Throw-PhpError 'ArgumentCountError' 'clone() expects at least 1 argument, 0 given' }
                    return (Invoke-PhpCloneOperation $objArg $hasWith $withArg $true)
                }
                { $_ -in @('trigger_error', 'user_error') } {
                    $errorFunction=ConvertTo-PhpAsciiLower $name
                    Assert-PhpStringBuiltinArity $errorFunction $callArgs 1 2
                    $message=ConvertTo-PhpBuiltinBytes $callArgs[0] $errorFunction 1 'message'
                    $level = [long]1024
                    if ($callArgs.Count -eq 2) { $level = ConvertTo-PhpBuiltinInteger $callArgs[1] $errorFunction 2 'error_level' }
                    if ($level -notin @(256, 512, 1024, 16384)) {
                        Throw-PhpError 'ValueError' ($errorFunction+'(): Argument #2 ($error_level) must be one of E_USER_ERROR, E_USER_WARNING, E_USER_NOTICE, or E_USER_DEPRECATED')
                    }
                    if ($level -eq 256) {
                        Write-PhpDiagnostic 8192 'Passing E_USER_ERROR to trigger_error() is deprecated since 8.4, throw an exception or call exit with a string message instead'
                    }
                    Write-PhpDiagnostic $level $message
                    return $true
                }
                'str_repeat' {
                    Assert-PhpStringBuiltinArity 'str_repeat' $callArgs 2 2
                    $bytes=ConvertTo-PhpBuiltinBytes $callArgs[0] 'str_repeat' 1 'string'
                    $times=ConvertTo-PhpBuiltinInteger $callArgs[1] 'str_repeat' 2 'times'
                    if($times-lt0){Throw-PhpError 'ValueError' 'str_repeat(): Argument #2 ($times) must be greater than or equal to 0'}
                    if ($bytes.Length -gt 0 -and $times -gt 0) {
                        $repLen = [long]$bytes.Length * [long]$times
                        if ($state.MemoryLimitBytes -ge 0) {
                            Add-PhpMemoryAllocation $repLen
                        }
                    }
                    return $bytes.Repeat($times)
                }
                'function_exists' {
                    Assert-PhpStringBuiltinArity 'function_exists' $callArgs 1 1
                    $functionName = (To-PhpText $callArgs[0]).TrimStart('\')
                    if ($state.ContainsKey('DisabledFunctions') -and $null -ne $state['DisabledFunctions'] -and $state['DisabledFunctions'].Contains($functionName)) { return $false }
                    return ($state.Functions.ContainsKey($functionName) -or ($isCli -and $functionName -ine '__all_throwable_string' -and $phpBuiltinNames.Contains($functionName)) -or (Test-PhpNativeFunction $functionName))
                }
                { $_ -in @('call_user_func','forward_static_call') } {
                    $cufSkipAssert = [bool]$state['PreValidatedCallableCall']
                    $state['PreValidatedCallableCall'] = $false
                    $cufName = ConvertTo-PhpAsciiLower $name
                    if ($callArgs.Count -lt 1) {
                        Throw-PhpError 'ArgumentCountError' ($cufName + '() expects at least 1 argument, 0 given')
                    }
                    $cufTarget = $callArgs[0]
                    if ($null -ne $cufTarget -and $cufTarget.PSObject.Properties['PhpType'] -and $cufTarget.PhpType -ceq 'named_argument') {
                        if ($cufTarget.Name -cne 'callback') { Throw-PhpError 'Error' ('Unknown named parameter $' + $cufTarget.Name) }
                        $cufTarget = $cufTarget.Value
                    }
                    $rest = @()
                    if ($callArgs.Count -gt 1) { $rest = @($callArgs[1..($callArgs.Count - 1)]) }
                    $state['DiscardPendingCall'] = $discardForFunc
                    return (Invoke-PhpValueCallable $cufTarget $rest $cufName (New-PhpCallPolicy $false 'Direct' $false) $cufSkipAssert)
                }
                { $_ -in @('call_user_func_array','forward_static_call_array') } {
                    $cufaSkipAssert = [bool]$state['PreValidatedCallableCall']
                    $state['PreValidatedCallableCall'] = $false
                    $cufaName = ConvertTo-PhpAsciiLower $name
                    if ($callArgs.Count -ne 2) {
                        Assert-PhpStringBuiltinArity $cufaName $callArgs 2 2
                    }
                    $cufaCb = if ($cufaSkipAssert) { $callArgs[0] } else { Assert-PhpValueCallable $callArgs[0] $cufaName }
                    if (-not (Is-PhpArray $callArgs[1])) {
                        Throw-PhpError 'TypeError' ($cufaName + '(): Argument #2 ($args) must be of type array, ' + (Get-PhpBuiltinTypeName $callArgs[1]) + ' given')
                    }
                    if ($cufaSkipAssert -and $cufaName -ceq 'call_user_func_array') {
                        $state.ActiveBuiltinFrame = $null
                    }
                    $state['DiscardPendingCall'] = $discardForFunc
                    return (Invoke-PhpValueCallable $cufaCb (Get-PhpCallbackArrayArguments $callArgs[1]) $cufaName (New-PhpCallPolicy $false 'Direct' $false) $true)
                }
                'get_class' {
                    if ($callArgs.Count -eq 0) {
                        if (-not ($isCli -or $PhpDiagnostics)) { throw 'ALL PHP: get_class() requires one object argument' }
                        if ([string]::IsNullOrEmpty([string]$state.ClassContext)) {
                            Throw-PhpError 'Error' 'get_class() without arguments must be called from within a class'
                        }
                        Write-PhpDiagnostic 8192 'Calling get_class() without arguments is deprecated'
                        return (To-PhpBytes ([string]$state.ClassContext))
                    }
                    if ($callArgs.Count -gt 1) {
                        Throw-PhpError 'ArgumentCountError' ('get_class() expects at most 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $gcObj = $callArgs[0]; if (Is-PhpRefCell $gcObj) { $gcObj = $gcObj.Value }
                    if ($null -ne $gcObj -and $gcObj.PSObject.Properties['PhpType'] -and $gcObj.PhpType -in @('closure','first_class_callable')) {
                        return (To-PhpBytes 'Closure')
                    }
                    if (-not (Is-PhpObject $gcObj)) {
                        Throw-PhpError 'TypeError' ('get_class(): Argument #1 ($object) must be of type object, ' + (Get-PhpStrictUnionActualType $gcObj) + ' given') 'ALL PHP: get_class() requires one object argument'
                    }
                    return (To-PhpBytes ([string]$gcObj.Class))
                }
                'get_called_class' {
                    if ($callArgs.Count -ne 0) {
                        Throw-PhpError 'ArgumentCountError' ('get_called_class() expects exactly 0 arguments, ' + $callArgs.Count + ' given')
                    }
                    $cc = if ($state.ContainsKey('CalledClass') -and -not [string]::IsNullOrEmpty([string]$state['CalledClass'])) { [string]$state['CalledClass'] } elseif (-not [string]::IsNullOrEmpty([string]$state.ClassContext)) { [string]$state.ClassContext } else { '' }
                    if ($cc.Length -eq 0) {
                        Throw-PhpError 'Error' 'get_called_class() must be called from within a class'
                    }
                    return (To-PhpBytes $cc)
                }
                'var_dump' {
                    if ($callArgs.Count -lt 1) {
                        Throw-PhpError 'ArgumentCountError' 'var_dump() expects at least 1 argument, 0 given' 'ALL PHP: var_dump() requires at least one argument'
                    }
                    $referenceDumpContext = if (-not (Test-PhpValuesContainRefCell $callArgs)) { New-PhpEmptyReferenceContext } else { New-PhpReferenceContext $callArgs }
                    foreach ($item in $callArgs) {
                        $state['PendingXmlReaderVarDumpError'] = $false
                        Write-PhpBytes (Format-PhpBytesDump $item '' $referenceDumpContext $false)
                        if ([bool]$state['PendingXmlReaderVarDumpError']) {
                            $state['PendingXmlReaderVarDumpError'] = $false
                            Throw-PhpError 'Error' 'Failed to read property because no XML data has been read yet'
                        }
                    }
                    return $null
                }
                'debug_zval_dump' {
                    if ($callArgs.Count -lt 1) {
                        Throw-PhpError 'ArgumentCountError' 'debug_zval_dump() expects at least 1 argument, 0 given'
                    }
                    $referenceDumpContext=New-PhpReferenceContext $callArgs
                    foreach ($item in $callArgs) { Write-PhpBytes (Format-PhpBytesDump $item '' $referenceDumpContext $true) }
                    return $null
                }
                'gettype' {
                    Assert-PhpStringBuiltinArity 'gettype' $callArgs 1 1
                    $item=$callArgs[0]
                    if(Is-PhpRefCell $item){$item=$item.Value}
                    $type=if($null-eq$item){'NULL'}elseif($item-is[bool]){'boolean'}elseif($item-is[long]){'integer'}elseif($item-is[double]){'double'}elseif(Is-PhpStringValue $item){'string'}elseif(Is-PhpArray $item){'array'}elseif($item -is [pscustomobject] -and $item.PSObject.Properties['IsPhpResource'] -and [bool]$item.IsPhpResource){'resource'}else{'object'}
                    return [AllPhp.ByteValues.PhpBytes]::FromUtf8($type)
                }
                { $_ -in @('is_int', 'is_integer', 'is_long') } {
                    Assert-PhpStringBuiltinArity (ConvertTo-PhpAsciiLower $name) $callArgs 1 1
                    return ($callArgs[0] -is [long])
                }
                { $_ -in @('is_float', 'is_double') } {
                    Assert-PhpStringBuiltinArity (ConvertTo-PhpAsciiLower $name) $callArgs 1 1
                    return ($callArgs[0] -is [double])
                }
                'is_null' {
                    Assert-PhpStringBuiltinArity 'is_null' $callArgs 1 1
                    return ($null -eq $callArgs[0])
                }
                'is_numeric' {
                    Assert-PhpStringBuiltinArity 'is_numeric' $callArgs 1 1
                    if (Is-PhpNum $callArgs[0]) { return $true }
                    if (Is-PhpStringValue $callArgs[0]) {
                        return ($null -ne (ConvertFrom-PhpNumericString $callArgs[0] $false))
                    }
                    return $false
                }
                'intval' {
                    Assert-PhpStringBuiltinArity 'intval' $callArgs 1 2
                    $ivBase = if ($callArgs.Count -ge 2) { [int](ConvertTo-PhpBuiltinInteger $callArgs[1] 'intval' 2 'base') } else { 10 }
                    if (Is-PhpStringValue $callArgs[0]) {
                        $ivStr = (To-PhpText $callArgs[0]).Trim()
                        if ($ivBase -eq 0) {
                            if ($ivStr -cmatch '^([+-]?)(0[xX]([0-9a-fA-F]+)|0[bB]([01]+)|0([0-7]+)|([0-9]+))') {
                                $ivSgn = if ($Matches[1] -ceq '-') { -1 } else { 1 }
                                if ($Matches[3]) { try { return [long]($ivSgn * [Convert]::ToInt64($Matches[3], 16)) } catch { return [long]::MaxValue } }
                                if ($Matches[4]) { try { return [long]($ivSgn * [Convert]::ToInt64($Matches[4], 2)) } catch { return [long]::MaxValue } }
                                if ($Matches[5]) { try { return [long]($ivSgn * [Convert]::ToInt64($Matches[5], 8)) } catch { return [long]::MaxValue } }
                                if ($Matches[6]) { $o6 = [long]0; if ([long]::TryParse($Matches[6], [ref]$o6)) { return [long]($ivSgn * $o6) } }
                            }
                            return [long]0
                        }
                        if ($ivBase -ne 10 -and $ivBase -ge 2 -and $ivBase -le 36) {
                            $ivSgn2 = [long]1
                            if ($ivStr.StartsWith('-')) { $ivSgn2 = -1; $ivStr = $ivStr.Substring(1) }
                            elseif ($ivStr.StartsWith('+')) { $ivStr = $ivStr.Substring(1) }
                            $ivAcc = [long]0
                            foreach ($ch in $ivStr.ToCharArray()) {
                                $d = if ($ch -ge '0' -and $ch -le '9') { [int]$ch - 48 } elseif ($ch -ge 'a' -and $ch -le 'z') { [int]$ch - 87 } elseif ($ch -ge 'A' -and $ch -le 'Z') { [int]$ch - 55 } else { 99 }
                                if ($d -ge $ivBase) { break }
                                $ivAcc = $ivAcc * $ivBase + $d
                            }
                            return [long]($ivSgn2 * $ivAcc)
                        }
                    }
                    return (Convert-PhpCast $callArgs[0] 'int')
                }
                { $_ -in @('floatval', 'doubleval') } {
                    Assert-PhpStringBuiltinArity (ConvertTo-PhpAsciiLower $name) $callArgs 1 1
                    return (Convert-PhpCast $callArgs[0] 'float')
                }
                'boolval' {
                    Assert-PhpStringBuiltinArity 'boolval' $callArgs 1 1
                    return [bool](Is-Truthy $callArgs[0])
                }
                'intdiv' {
                    Assert-PhpStringBuiltinArity 'intdiv' $callArgs 2 2
                    $dividend = ConvertTo-PhpBuiltinInteger $callArgs[0] 'intdiv' 1 'num1'
                    $divisor = ConvertTo-PhpBuiltinInteger $callArgs[1] 'intdiv' 2 'num2'
                    if ($divisor -eq 0) {
                        Throw-PhpError 'DivisionByZeroError' 'Division by zero' 'ALL PHP: Division by zero'
                    }
                    if ($dividend -eq [long]::MinValue -and $divisor -eq -1) {
                        Throw-PhpError 'ArithmeticError' 'Division of PHP_INT_MIN by -1 is not an integer' 'ALL PHP: ArithmeticError: Division of PHP_INT_MIN by -1 is not an integer'
                    }
                    $rem = [long]0
                    return [long][Math]::DivRem([long]$dividend, [long]$divisor, [ref]$rem)
                }
                'fdiv' {
                    Assert-PhpStringBuiltinArity 'fdiv' $callArgs 2 2
                    return ((ConvertTo-PhpBuiltinFloat $callArgs[0] 'fdiv' 1 'num1') / (ConvertTo-PhpBuiltinFloat $callArgs[1] 'fdiv' 2 'num2'))
                }
                'pow' {
                    Assert-PhpStringBuiltinArity 'pow' $callArgs 2 2
                    if ((Test-PhpBcMathNumber $callArgs[0]) -or (Test-PhpBcMathNumber $callArgs[1])) {
                        return (Invoke-PhpBcMathBinaryOp $callArgs[0] $callArgs[1] '**')
                    }
                    return (Php-Pow (To-Number $callArgs[0]) (To-Number $callArgs[1]))
                }
                'sqrt' {
                    Assert-PhpStringBuiltinArity 'sqrt' $callArgs 1 1
                    return [Math]::Sqrt((ConvertTo-PhpBuiltinFloat $callArgs[0] 'sqrt' 1 'num'))
                }
                'floor' {
                    Assert-PhpStringBuiltinArity 'floor' $callArgs 1 1
                    return [Math]::Floor([double](ConvertTo-PhpBuiltinNumber $callArgs[0] 'floor' 1 'num'))
                }
                'ceil' {
                    Assert-PhpStringBuiltinArity 'ceil' $callArgs 1 1
                    return [Math]::Ceiling([double](ConvertTo-PhpBuiltinNumber $callArgs[0] 'ceil' 1 'num'))
                }
                'is_nan' {
                    Assert-PhpStringBuiltinArity 'is_nan' $callArgs 1 1
                    return [double]::IsNaN((ConvertTo-PhpBuiltinFloat $callArgs[0] 'is_nan' 1 'num'))
                }
                'is_infinite' {
                    Assert-PhpStringBuiltinArity 'is_infinite' $callArgs 1 1
                    return [double]::IsInfinity((ConvertTo-PhpBuiltinFloat $callArgs[0] 'is_infinite' 1 'num'))
                }
                'is_finite' {
                    Assert-PhpStringBuiltinArity 'is_finite' $callArgs 1 1
                    $number = ConvertTo-PhpBuiltinFloat $callArgs[0] 'is_finite' 1 'num'
                    return (-not [double]::IsNaN($number) -and -not [double]::IsInfinity($number))
                }
                'strval' {
                    Assert-PhpStringBuiltinArity 'strval' $callArgs 1 1
                    return (To-PhpBytes $callArgs[0])
                }
                '__all_inline_exec' {
                    $b64 = Get-PhpHostText $callArgs[0]
                    $allCode = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64))
                    return (Invoke-PhpPolyglotAllCode $allCode $state.ScriptName)
                }
                'all_eval' {
                    Assert-PhpStringBuiltinArity 'all_eval' $callArgs 1 1
                    $allCode = To-PhpText $callArgs[0]
                    return (Invoke-PhpPolyglotAllCode $allCode $state.ScriptName)
                }
                'all_call' {
                    Assert-PhpStringBuiltinArity 'all_call' $callArgs 1 ([int]::MaxValue)
                    $fnName = To-PhpText $callArgs[0]
                    $restArgs = if ($callArgs.Count -gt 1) { @($callArgs[1..($callArgs.Count - 1)]) } else { @() }
                    return (Invoke-PhpPolyglotAllFunction $fnName $restArgs)
                }
                'is_scalar' {
                    Assert-PhpStringBuiltinArity 'is_scalar' $callArgs 1 1
                    $v = $callArgs[0]; if (Is-PhpRefCell $v) { $v = $v.Value }
                    return ($v -is [bool] -or $v -is [long] -or $v -is [double] -or (Is-PhpStringValue $v))
                }
                'is_object' {
                    Assert-PhpStringBuiltinArity 'is_object' $callArgs 1 1
                    $v = $callArgs[0]; if (Is-PhpRefCell $v) { $v = $v.Value }
                    if ($null -ne $v -and $v.PSObject.Properties['PhpType'] -and $v.PhpType -in @('closure','first_class_callable')) { return $true }
                    if ($null -ne $v -and $v -is [pscustomobject] -and (($v.PSObject.Properties['PhpType'] -and $v.PhpType -ceq 'resource') -or ($v.PSObject.Properties['IsPhpResource'] -and [bool]$v.IsPhpResource))) { return $false }
                    return (Is-PhpObject $v)
                }
                'is_resource' {
                    if ($callArgs.Count -ne 1) { Assert-PhpStringBuiltinArity 'is_resource' $callArgs 1 1 }
                    $v = $callArgs[0]; if (Is-PhpRefCell $v) { $v = $v.Value }
                    return ($null -ne $v -and $v -is [pscustomobject] -and -not ($v.PSObject.Properties['IsClosed'] -and [bool]$v.IsClosed) -and (($v.PSObject.Properties['PhpType'] -and $v.PhpType -ceq 'resource') -or ($v.PSObject.Properties['IsPhpResource'] -and [bool]$v.IsPhpResource)))
                }
                'get_resource_type' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('get_resource_type() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $v = $callArgs[0]; if (Is-PhpRefCell $v) { $v = $v.Value }
                    if ($null -eq $v -or -not ($v -is [pscustomobject] -and (($v.PSObject.Properties['PhpType'] -and $v.PhpType -ceq 'resource') -or ($v.PSObject.Properties['IsPhpResource'] -and [bool]$v.IsPhpResource)))) {
                        Throw-PhpError 'TypeError' ('get_resource_type(): Argument #1 ($resource) must be of type resource, ' + (Get-PhpBuiltinTypeName $v) + ' given')
                    }
                    if ($v.PSObject.Properties['IsClosed'] -and [bool]$v.IsClosed) { return (To-PhpBytes 'Unknown') }
                    $rCls = if ($v.PSObject.Properties['Class'] -and -not [string]::IsNullOrEmpty([string]$v.Class)) { [string]$v.Class } else { 'stream' }
                    return (To-PhpBytes $rCls)
                }
                'get_resource_id' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('get_resource_id() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $v = $callArgs[0]; if (Is-PhpRefCell $v) { $v = $v.Value }
                    if ($null -eq $v -or -not ($v -is [pscustomobject] -and (($v.PSObject.Properties['PhpType'] -and $v.PhpType -ceq 'resource') -or ($v.PSObject.Properties['IsPhpResource'] -and [bool]$v.IsPhpResource)))) {
                        Throw-PhpError 'TypeError' ('get_resource_id(): Argument #1 ($resource) must be of type resource, ' + (Get-PhpBuiltinTypeName $v) + ' given')
                    }
                    if ($v.PSObject.Properties['ResourceId'] -and $null -ne $v.ResourceId) { return [long]$v.ResourceId }
                    if ($v.PSObject.Properties['Id'] -and $null -ne $v.Id) { return [long]$v.Id }
                    return [long]0
                }
                'stream_get_meta_data' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('stream_get_meta_data() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $v = $callArgs[0]; if (Is-PhpRefCell $v) { $v = $v.Value }
                    if ($null -eq $v -or -not ($v -is [pscustomobject] -and (($v.PSObject.Properties['PhpType'] -and $v.PhpType -ceq 'resource') -or ($v.PSObject.Properties['IsPhpResource'] -and [bool]$v.IsPhpResource)))) {
                        Throw-PhpError 'TypeError' ('stream_get_meta_data(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $v) + ' given')
                    }
                    if ($v.PSObject.Properties['IsClosed'] -and [bool]$v.IsClosed) {
                        Throw-PhpError 'TypeError' 'stream_get_meta_data(): Argument #1 ($stream) must be an open stream resource'
                    }
                    $sKind = if ($v.PSObject.Properties['StreamKind']) { [string]$v.StreamKind } else { 'file' }
                    $wType = if ($sKind -eq 'user') { 'user-space' } elseif ($sKind -eq 'memory') { 'PHP' } else { 'plainfile' }
                    $sType = if ($sKind -eq 'user') { 'user-space' } elseif ($sKind -eq 'memory') { 'MEMORY' } else { 'STDIO' }
                    $sMode = if ($v.PSObject.Properties['StreamMode'] -and -not [string]::IsNullOrEmpty([string]$v.StreamMode)) { [string]$v.StreamMode } else { 'r' }
                    $sUri = if ($v.PSObject.Properties['StreamPath'] -and -not [string]::IsNullOrEmpty([string]$v.StreamPath)) { [string]$v.StreamPath } else { '' }
                    $isEof = ($v.PSObject.Properties['StreamPos'] -and $v.PSObject.Properties['StreamDataBytes'] -and $null -ne $v.StreamDataBytes -and ([long]$v.StreamPos -ge $v.StreamDataBytes.Length))
                    $meta = New-PhpArray
                    Set-PhpArrayItem $meta 'timed_out' $false $false
                    Set-PhpArrayItem $meta 'blocked' $true $false
                    Set-PhpArrayItem $meta 'eof' ([bool]$isEof) $false
                    if ($v.PSObject.Properties['WrapperObject'] -and $null -ne $v.WrapperObject) {
                        Set-PhpArrayItem $meta 'wrapper_data' $v.WrapperObject $false
                    }
                    Set-PhpArrayItem $meta 'wrapper_type' (To-PhpBytes $wType) $false
                    Set-PhpArrayItem $meta 'stream_type' (To-PhpBytes $sType) $false
                    Set-PhpArrayItem $meta 'mode' (To-PhpBytes $sMode) $false
                    Set-PhpArrayItem $meta 'unread_bytes' ([long]0) $false
                    Set-PhpArrayItem $meta 'seekable' $true $false
                    Set-PhpArrayItem $meta 'uri' (To-PhpBytes $sUri) $false
                    return $meta
                }
                'get_extension_funcs' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('get_extension_funcs() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $extMod = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'get_extension_funcs' 1 'extension')
                    $extLow = $extMod.ToLowerInvariant()
                    $modList = switch ($extLow) {
                        'standard' { @('fopen','fclose','fread','fwrite','fgets','feof','file_get_contents','file_put_contents','strlen','strpos','substr','str_replace','sprintf','sscanf','gettype','var_dump','print_r','count','is_array','array_merge','constant','define','defined','extension_loaded','get_extension_funcs','get_loaded_extensions','get_resource_type','get_resources','stream_filter_register','stream_filter_append') }
                        'zend' { @('zend_version','func_num_args','func_get_arg','func_get_args','get_defined_functions','get_defined_constants','get_defined_vars','get_declared_classes','get_declared_interfaces','get_declared_traits','get_class','get_called_class','debug_backtrace','debug_print_backtrace','error_reporting') }
                        'core' { @('zend_version','strlen','strcmp','strcasecmp','func_num_args','func_get_arg','func_get_args','get_defined_functions','get_defined_constants','get_defined_vars','get_declared_classes','get_declared_interfaces','get_declared_traits','get_class','get_called_class','error_reporting','define','defined','extension_loaded','get_extension_funcs','get_loaded_extensions','get_resource_type','get_resources') }
                        'bcmath' { @('bcadd','bcsub','bcmul','bcdiv','bcmod','bcdivmod','bcpowmod','bcpow','bcsqrt','bccomp','bcscale','bcfloor','bcceil','bcround') }
                        'ctype' { @('ctype_alnum','ctype_alpha','ctype_cntrl','ctype_digit','ctype_graph','ctype_lower','ctype_print','ctype_punct','ctype_space','ctype_upper','ctype_xdigit') }
                        'calendar' { @('cal_days_in_month','cal_from_jd','cal_info','cal_to_jd','easter_date','easter_days','frenchtojd','gregoriantojd','jddayofweek','jdmonthname','jdtofrench','jdtogregorian','jdtojewish','jdtojulian','jdtounix','jewishtojd','juliantojd','unixtojd') }
                        'date' { @('date','time','mktime','strtotime','gmdate') }
                        'filter' { @('filter_has_var','filter_input','filter_var','filter_input_array','filter_var_array','filter_list','filter_id') }
                        'hash' { @('hash','hash_file','hash_hmac','hash_hmac_file','hash_init','hash_update','hash_update_stream','hash_update_file','hash_final','hash_copy','hash_algos','hash_hmac_algos','hash_pbkdf2','hash_equals','hash_hkdf') }
                        'iconv' { @('iconv_strlen','iconv_substr','iconv_strpos','iconv_strrpos','iconv_mime_encode','iconv_mime_decode','iconv_mime_decode_headers','iconv','iconv_set_encoding','iconv_get_encoding') }
                        'json' { @('json_encode','json_decode','json_validate','json_last_error','json_last_error_msg') }
                        'libxml' { @('libxml_set_streams_context','libxml_use_internal_errors','libxml_get_last_error','libxml_get_errors','libxml_clear_errors','libxml_disable_entity_loader','libxml_set_external_entity_loader','libxml_get_external_entity_loader') }
                        'pcre' { @('preg_match','preg_match_all','preg_replace','preg_filter','preg_replace_callback','preg_replace_callback_array','preg_split','preg_quote','preg_grep','preg_last_error','preg_last_error_msg') }
                        'random' { @('lcg_value','mt_srand','srand','rand','mt_rand','mt_getrandmax','getrandmax','random_bytes','random_int') }
                        'reflection' { @() }
                        'spl' { @('spl_autoload_register','spl_autoload_unregister','spl_object_id','spl_object_hash') }
                        'tokenizer' { @('token_get_all','token_name') }
                        'uri' { @() }
                        'standard' { @('fopen','fclose','fread','fwrite','fgets','ftell','fseek','rewind','feof','file_get_contents','file_put_contents','is_resource','get_resource_type','get_resource_id','get_resources','stream_get_meta_data','stream_context_create','stream_filter_register','stream_filter_append','stream_wrapper_register','stream_bucket_make_writeable','stream_bucket_append','stream_bucket_new','phpinfo','var_dump','var_export','print_r','serialize','unserialize','get_extension_funcs','get_loaded_extensions','extension_loaded') }
                        'xml' { @('xml_parser_create','xml_parser_create_ns','xml_set_object','xml_set_element_handler','xml_set_character_data_handler','xml_set_processing_instruction_handler','xml_set_default_handler','xml_set_unparsed_entity_decl_handler','xml_set_notation_decl_handler','xml_set_external_entity_ref_handler','xml_set_start_namespace_decl_handler','xml_set_end_namespace_decl_handler','xml_parse','xml_parse_into_struct','xml_get_error_code','xml_error_string','xml_get_current_line_number','xml_get_current_column_number','xml_get_current_byte_index','xml_parser_free','xml_parser_set_option','xml_parser_get_option') }
                        'xmlreader' { @() }
                        'xmlwriter' { @('xmlwriter_open_uri','xmlwriter_open_memory','xmlwriter_set_indent','xmlwriter_set_indent_string','xmlwriter_start_comment','xmlwriter_end_comment','xmlwriter_start_attribute','xmlwriter_end_attribute','xmlwriter_write_attribute','xmlwriter_start_attribute_ns','xmlwriter_write_attribute_ns','xmlwriter_start_element','xmlwriter_end_element','xmlwriter_full_end_element','xmlwriter_start_element_ns','xmlwriter_write_element','xmlwriter_write_element_ns','xmlwriter_start_pi','xmlwriter_end_pi','xmlwriter_write_pi','xmlwriter_start_cdata','xmlwriter_end_cdata','xmlwriter_write_cdata','xmlwriter_text','xmlwriter_write_raw','xmlwriter_start_document','xmlwriter_end_document','xmlwriter_write_comment','xmlwriter_start_dtd','xmlwriter_end_dtd','xmlwriter_write_dtd','xmlwriter_start_dtd_element','xmlwriter_end_dtd_element','xmlwriter_write_dtd_element','xmlwriter_start_dtd_attlist','xmlwriter_end_dtd_attlist','xmlwriter_write_dtd_attlist','xmlwriter_start_dtd_entity','xmlwriter_end_dtd_entity','xmlwriter_write_dtd_entity','xmlwriter_output_memory','xmlwriter_flush') }
                        default { $null }
                    }
                    if ($null -eq $modList) { return $false }
                    $arrExt = New-PhpArray
                    foreach ($efn in $modList) { Set-PhpArrayItem $arrExt $null (To-PhpBytes $efn) $true }
                    return $arrExt
                }
                'sscanf' {
                    if ($callArgs.Count -lt 2) {
                        Throw-PhpError 'ArgumentCountError' ('sscanf() expects at least 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $srcText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'sscanf' 1 'string')
                    $fmtText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'sscanf' 2 'format')
                    $parsedVals = [System.Collections.Generic.List[object]]::new()
                    $si = 0; $fi = 0
                    $srcLen = $srcText.Length; $fmtLen = $fmtText.Length
                    $scanAborted = $false
                    while ($fi -lt $fmtLen -and -not $scanAborted) {
                        $fc = $fmtText[$fi]
                        if ([char]::IsWhiteSpace($fc)) {
                            while ($fi -lt $fmtLen -and [char]::IsWhiteSpace($fmtText[$fi])) { $fi++ }
                            while ($si -lt $srcLen -and [char]::IsWhiteSpace($srcText[$si])) { $si++ }
                            continue
                        }
                        if ($fc -cne '%') {
                            if ($si -ge $srcLen -or $srcText[$si] -cne $fc) { $scanAborted = $true; break }
                            $fi++; $si++; continue
                        }
                        $fi++
                        if ($fi -ge $fmtLen) { break }
                        if ($fmtText[$fi] -ceq '%') {
                            if ($si -ge $srcLen -or $srcText[$si] -cne '%') { $scanAborted = $true; break }
                            $fi++; $si++; continue
                        }
                        $suppress = $false
                        if ($fmtText[$fi] -ceq '*') { $suppress = $true; $fi++ }
                        $wStart = $fi
                        while ($fi -lt $fmtLen -and $fmtText[$fi] -ge '0' -and $fmtText[$fi] -le '9') { $fi++ }
                        $maxW = if ($fi -gt $wStart) { [int]$fmtText.Substring($wStart, $fi - $wStart) } else { -1 }
                        if ($fi -ge $fmtLen) { break }
                        $spec = $fmtText[$fi]; $fi++
                        $charSetSpec = ''
                        if ($spec -ceq '[') {
                            $csBuf = [System.Text.StringBuilder]::new()
                            if ($fi -lt $fmtLen -and $fmtText[$fi] -ceq '^') { [void]$csBuf.Append('^'); $fi++ }
                            if ($fi -lt $fmtLen -and $fmtText[$fi] -ceq ']') { [void]$csBuf.Append('\]'); $fi++ }
                            while ($fi -lt $fmtLen -and $fmtText[$fi] -cne ']') {
                                $cc = $fmtText[$fi]
                                if ($cc -in @('\','[',']')) { [void]$csBuf.Append('\') }
                                [void]$csBuf.Append($cc); $fi++
                            }
                            if ($fi -lt $fmtLen -and $fmtText[$fi] -ceq ']') { $fi++ }
                            $charSetSpec = $csBuf.ToString()
                        }
                        $mVal = $null; $didMatch = $false
                        if ($spec -cin @('d','i','u','o','x','X','f','e','E','g','G','s')) {
                            while ($si -lt $srcLen -and [char]::IsWhiteSpace($srcText[$si])) { $si++ }
                        }
                        $avail = if ($maxW -gt 0) { [Math]::Min($maxW, $srcLen - $si) } else { $srcLen - $si }
                        $sub = if ($avail -gt 0) { $srcText.Substring($si, $avail) } else { '' }
                        switch ($spec) {
                            { $_ -cin @('d','u') } {
                                if ($sub -cmatch '^[+-]?[0-9]+') {
                                    $tok = $Matches[0]; $si += $tok.Length; $didMatch = $true
                                    $outL = [long]0
                                    if ([long]::TryParse($tok, [ref]$outL)) { $mVal = $outL } else { $mVal = [long]0 }
                                }
                            }
                            { $_ -ceq 'x' -or $_ -ceq 'X' } {
                                if ($sub -cmatch '^([+-]?)(?:0[xX])?([0-9A-Fa-f]+)') {
                                    $tok = $Matches[0]; $sgn = $Matches[1]; $hx = $Matches[2]
                                    $si += $tok.Length; $didMatch = $true
                                    try {
                                        $uVal = [Convert]::ToInt64($hx, 16)
                                        $mVal = if ($sgn -ceq '-') { [long](-$uVal) } else { [long]$uVal }
                                    } catch { $mVal = [long]0 }
                                }
                            }
                            'o' {
                                if ($sub -cmatch '^([+-]?)([0-7]+)') {
                                    $tok = $Matches[0]; $sgn = $Matches[1]; $oc = $Matches[2]
                                    $si += $tok.Length; $didMatch = $true
                                    try {
                                        $uVal = [Convert]::ToInt64($oc, 8)
                                        $mVal = if ($sgn -ceq '-') { [long](-$uVal) } else { [long]$uVal }
                                    } catch { $mVal = [long]0 }
                                }
                            }
                            'i' {
                                if ($sub -cmatch '^([+-]?)(?:0[xX]([0-9A-Fa-f]+)|0([0-7]*)|([1-9][0-9]*))') {
                                    $tok = $Matches[0]; $sgn = $Matches[1]
                                    $si += $tok.Length; $didMatch = $true
                                    try {
                                        if (-not [string]::IsNullOrEmpty($Matches[2])) { $uVal = [Convert]::ToInt64($Matches[2], 16) }
                                        elseif ($Matches[3] -is [string] -and $Matches[3].Length -gt 0) { $uVal = [Convert]::ToInt64($Matches[3], 8) }
                                        elseif ($tok -cmatch '^[+-]?0$') { $uVal = [long]0 }
                                        else { $uVal = [long]$Matches[4] }
                                        $mVal = if ($sgn -ceq '-') { [long](-$uVal) } else { [long]$uVal }
                                    } catch { $mVal = [long]0 }
                                }
                            }
                            { $_ -cin @('f','e','E','g','G') } {
                                if ($sub -cmatch '^[+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?') {
                                    $tok = $Matches[0]; $si += $tok.Length; $didMatch = $true
                                    $dVal = [double]0.0
                                    [void][double]::TryParse($tok, [Globalization.NumberStyles]::Float, [Globalization.CultureInfo]::InvariantCulture, [ref]$dVal)
                                    $mVal = $dVal
                                }
                            }
                            's' {
                                if ($sub -cmatch '^\S+') {
                                    $tok = $Matches[0]; $si += $tok.Length; $didMatch = $true
                                    $mVal = To-PhpBytes $tok
                                }
                            }
                            'c' {
                                $takeC = if ($maxW -gt 0) { $maxW } else { 1 }
                                if ($si + $takeC -le $srcLen) {
                                    $mVal = To-PhpBytes ($srcText.Substring($si, $takeC))
                                    $si += $takeC; $didMatch = $true
                                }
                            }
                            '[' {
                                if ($charSetSpec.Length -gt 0 -and $sub -cmatch ('^[' + $charSetSpec + ']+')) {
                                    $tok = $Matches[0]; $si += $tok.Length; $didMatch = $true
                                    $mVal = To-PhpBytes $tok
                                }
                            }
                            'n' {
                                $mVal = [long]$si; $didMatch = $true
                            }
                        }
                        if (-not $didMatch) { $scanAborted = $true; break }
                        if (-not $suppress) { [void]$parsedVals.Add($mVal) }
                    }
                    if ($callArgs.Count -ge 3) {
                        $assigned = [long]0
                        for ($vi = 0; $vi -lt ($callArgs.Count - 2) -and $vi -lt $parsedVals.Count; $vi++) {
                            $tgtArg = $callArgs[$vi + 2]
                            if ($null -ne $tgtArg -and $tgtArg.PSObject.Properties['PhpType'] -and $tgtArg.PhpType -ceq 'refargument') {
                                $tgtArg.Cell.Value = $parsedVals[$vi]
                            } elseif (Is-PhpRefCell $tgtArg) {
                                $tgtArg.Value = $parsedVals[$vi]
                            }
                            $assigned++
                        }
                        if ($srcLen -eq 0 -and $parsedVals.Count -eq 0) { return [long]-1 }
                        return $assigned
                    }
                    $retScan = New-PhpArray
                    foreach ($pv in $parsedVals) { Set-PhpArrayItem $retScan $null $pv $true }
                    return $retScan
                }
                'get_resources' {
                    if ($callArgs.Count -gt 1) {
                        Throw-PhpError 'ArgumentCountError' ('get_resources() expects at most 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $filterType = $null
                    if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) {
                        $filterType = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'get_resources' 1 'type')
                    }
                    $resArr = New-PhpArray
                    if ($state.ContainsKey('OpenResources') -and $null -ne $state['OpenResources']) {
                        foreach ($ro in $state['OpenResources']) {
                            if ($null -eq $ro) { continue }
                            if ($ro.PSObject.Properties['IsClosed'] -and [bool]$ro.IsClosed) { continue }
                            $roType = if ($ro.PSObject.Properties['Class'] -and -not [string]::IsNullOrEmpty([string]$ro.Class)) { [string]$ro.Class } else { 'stream' }
                            if ($null -ne $filterType -and $roType -cne $filterType) { continue }
                            $rId = if ($ro.PSObject.Properties['ResourceId']) { [long]$ro.ResourceId } else { [long]0 }
                            if ($rId -gt 0) { Set-PhpArrayItem $resArr $rId $ro $false }
                        }
                    }
                    return $resArr
                }
                'is_callable' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 3) { Assert-PhpStringBuiltinArity 'is_callable' $callArgs 1 3 }
                    $icTarget = $null; $icHasTarget = $false
                    $icSyntaxOnly = $false; $icHasSyntax = $false
                    $icNameCell = $null; $icPos = 0
                    foreach ($ca in $callArgs) {
                        if ($null -ne $ca -and $ca.PSObject.Properties['PhpType'] -and $ca.PhpType -ceq 'named_argument') {
                            switch ($ca.Name) {
                                'value' { $icTarget = $ca.Value; $icHasTarget = $true }
                                'syntax_only' { $icSyntaxOnly = Is-Truthy $ca.Value; $icHasSyntax = $true }
                                'callable_name' { $icNameCell = $ca.Value }
                                default { Throw-PhpError 'Error' ('Unknown named parameter $' + $ca.Name) }
                            }
                        } else {
                            if ($icPos -eq 0) { $icTarget = $ca; $icHasTarget = $true }
                            elseif ($icPos -eq 1) { $icSyntaxOnly = Is-Truthy $ca; $icHasSyntax = $true }
                            elseif ($icPos -eq 2) { $icNameCell = $ca }
                            $icPos++
                        }
                    }
                    if (-not $icHasTarget) { Throw-PhpError 'ArgumentCountError' 'is_callable() expects at least 1 argument, 0 given' }
                    $icValid = $false
                    $icResolvedName = ''
                    if ($icSyntaxOnly) {
                        if (Is-PhpStringValue $icTarget) { $icValid = $true; $icResolvedName = Get-PhpHostText $icTarget }
                        elseif ($null -ne $icTarget -and $icTarget.PSObject.Properties['PhpType'] -and $icTarget.PhpType -ceq 'closure') {
                            $icValid = $true
                            $icResolvedName = Get-PhpClosureDisplayName $icTarget $icTarget.Definition
                        } elseif ($null -ne $icTarget -and $icTarget.PSObject.Properties['PhpType'] -and $icTarget.PhpType -ceq 'first_class_callable') {
                            $icValid = $true
                            if ($icTarget.Mode -ceq 'function') { $icResolvedName = [string]$icTarget.Name }
                            elseif ($icTarget.Mode -ceq 'method') { $icResolvedName = (Format-PhpClassDisplayName ([string]$icTarget.BoundThis.Class)) + '::' + [string]$icTarget.Name }
                            elseif ($icTarget.Mode -ceq 'static') { $icResolvedName = (Format-PhpClassDisplayName ([string]$icTarget.Class)) + '::' + [string]$icTarget.Name }
                        } elseif (Is-PhpArray $icTarget -and $icTarget.Items.Count -eq 2) {
                            $sp0 = Get-PhpArrayItem $icTarget ([long]0); $sp1 = Get-PhpArrayItem $icTarget ([long]1)
                            if (Is-PhpStringValue $sp1) {
                                $sCls = if ($null -ne $sp0 -and $sp0 -is [pscustomobject] -and $sp0.PSObject.Properties['PhpType'] -and $sp0.PhpType -in @('closure','first_class_callable')) { 'Closure' } elseif (Is-PhpObject $sp0) { Format-PhpClassDisplayName ([string]$sp0.Class) } elseif (Is-PhpStringValue $sp0) { Format-PhpClassDisplayName ((Get-PhpHostText $sp0).TrimStart('\')) } else { $null }
                                if ($null -ne $sCls) {
                                    $icValid = $true
                                    $icResolvedName = $sCls + '::' + (Get-PhpHostText $sp1)
                                }
                            }
                        } elseif (Is-PhpObject $icTarget) {
                            $icValid = ($null -ne (Find-OptionalPhpMethod $icTarget.Class '__invoke'))
                            if ($icValid) { $icResolvedName = (Format-PhpClassDisplayName ([string]$icTarget.Class)) + '::__invoke' }
                        }
                    } else {
                        if (Is-PhpStringValue $icTarget) {
                            $icFnChk = (Get-PhpHostText $icTarget).TrimStart('\')
                            if ($icFnChk.IndexOf('::') -lt 0 -and $state.ContainsKey('DisabledFunctions') -and $null -ne $state['DisabledFunctions'] -and $state['DisabledFunctions'].Contains($icFnChk)) {
                                return $false
                            }
                        }
                        $prevInIsCallable = ($state.ContainsKey('InIsCallableCheck') -and [bool]$state['InIsCallableCheck'])
                        $state['InIsCallableCheck'] = $true
                        try {
                            $checkedCb = Assert-PhpValueCallable $icTarget
                            $icValid = $true
                            if ($null -ne $checkedCb -and $checkedCb.PSObject.Properties['PhpType'] -and $checkedCb.PhpType -ceq 'first_class_callable') {
                                if ($checkedCb.Mode -ceq 'function') { $icResolvedName = [string]$checkedCb.Name }
                                elseif ($checkedCb.Mode -ceq 'method') { $icResolvedName = (Format-PhpClassDisplayName ([string]$checkedCb.BoundThis.Class)) + '::' + [string]$checkedCb.Name }
                                elseif ($checkedCb.Mode -ceq 'static') { $icResolvedName = (Format-PhpClassDisplayName ([string]$checkedCb.Class)) + '::' + [string]$checkedCb.Name }
                            } elseif ($null -ne $checkedCb -and $checkedCb.PSObject.Properties['PhpType'] -and $checkedCb.PhpType -ceq 'closure') {
                                if (Is-PhpArray $icTarget) {
                                    $icResolvedName = 'Closure::__invoke'
                                } else {
                                    $icResolvedName = Get-PhpClosureDisplayName $checkedCb $checkedCb.Definition
                                }
                            } elseif ($null -ne $checkedCb -and $checkedCb.PSObject.Properties['PhpType'] -and $checkedCb.PhpType -ceq 'forwarded_callable') {
                                $icResolvedName = [string]$checkedCb.Callable
                            } elseif ($checkedCb -is [string]) {
                                $icResolvedName = [string]$checkedCb
                            } elseif (Is-PhpObject $checkedCb) {
                                $icResolvedName = (Format-PhpClassDisplayName ([string]$checkedCb.Class)) + '::__invoke'
                            } elseif (Is-PhpArray $checkedCb) {
                                $p0 = Get-PhpArrayItem $checkedCb ([long]0); $p1 = Get-PhpArrayItem $checkedCb ([long]1)
                                $cStr = if ($null -ne $p0 -and $p0 -is [pscustomobject] -and $p0.PSObject.Properties['PhpType'] -and $p0.PhpType -in @('closure','first_class_callable')) { 'Closure' } elseif (Is-PhpObject $p0) { Format-PhpClassDisplayName ([string]$p0.Class) } else { Format-PhpClassDisplayName (Get-PhpHostText $p0) }
                                $icResolvedName = $cStr + '::' + (Get-PhpHostText $p1)
                            }
                        } catch {
                            $icValid = $false
                        } finally {
                            $state['InIsCallableCheck'] = $prevInIsCallable
                        }
                    }
                    if ($icValid -and (Is-PhpRefCell $icNameCell)) {
                        Set-PhpRefCellValue $icNameCell (To-PhpBytes $icResolvedName)
                    }
                    return $icValid
                }
                'is_iterable' {
                    Assert-PhpStringBuiltinArity 'is_iterable' $callArgs 1 1
                    return (Test-PhpTypeAtom $callArgs[0] 'iterable')
                }
                'is_countable' {
                    Assert-PhpStringBuiltinArity 'is_countable' $callArgs 1 1
                    $v = $callArgs[0]; if (Is-PhpRefCell $v) { $v = $v.Value }
                    if (Is-PhpArray $v) { return $true }
                    if (Is-PhpObject $v) { Ensure-PhpPrelude; return (Test-PhpInstanceOf $v.Class 'Countable') }
                    return $false
                }
                'get_debug_type' {
                    Assert-PhpStringBuiltinArity 'get_debug_type' $callArgs 1 1
                    $v = $callArgs[0]; if (Is-PhpRefCell $v) { $v = $v.Value }
                    if ($null -eq $v) { return (To-PhpBytes 'null') }
                    if ($v -is [bool]) { return (To-PhpBytes 'bool') }
                    if ($v -is [long]) { return (To-PhpBytes 'int') }
                    if ($v -is [double]) { return (To-PhpBytes 'float') }
                    if (Is-PhpStringValue $v) { return (To-PhpBytes 'string') }
                    if (Is-PhpArray $v) { return (To-PhpBytes 'array') }
                    if ($v.PSObject.Properties['PhpType'] -and $v.PhpType -in @('closure','first_class_callable')) { return (To-PhpBytes 'Closure') }
                    if (Is-PhpObject $v) { return (To-PhpBytes ([string]$v.Class)) }
                    return (To-PhpBytes 'unknown')
                }
                'min' {
                    Assert-PhpStringBuiltinArity 'min' $callArgs 1 ([int]::MaxValue)
                    $items = if ($callArgs.Count -eq 1 -and (Is-PhpArray $callArgs[0])) { @($callArgs[0].Items.Values) } else { @($callArgs) }
                    if ($items.Count -eq 0) { Throw-PhpError 'ValueError' 'min(): Argument #1 ($value) must contain at least one element' }
                    $best = $items[0]; if (Is-PhpRefCell $best) { $best = $best.Value }
                    for ($i = 1; $i -lt $items.Count; $i++) {
                        $cur = $items[$i]; if (Is-PhpRefCell $cur) { $cur = $cur.Value }
                        if ((Compare-Values $cur $best) -lt 0) { $best = $cur }
                    }
                    return $best
                }
                'max' {
                    Assert-PhpStringBuiltinArity 'max' $callArgs 1 ([int]::MaxValue)
                    $items = if ($callArgs.Count -eq 1 -and (Is-PhpArray $callArgs[0])) { @($callArgs[0].Items.Values) } else { @($callArgs) }
                    if ($items.Count -eq 0) { Throw-PhpError 'ValueError' 'max(): Argument #1 ($value) must contain at least one element' }
                    $best = $items[0]; if (Is-PhpRefCell $best) { $best = $best.Value }
                    for ($i = 1; $i -lt $items.Count; $i++) {
                        $cur = $items[$i]; if (Is-PhpRefCell $cur) { $cur = $cur.Value }
                        if ((Compare-Values $cur $best) -gt 0) { $best = $cur }
                    }
                    return $best
                }
                'round' {
                    Assert-PhpStringBuiltinArity 'round' $callArgs 1 3
                    $num = [double](ConvertTo-PhpBuiltinNumber $callArgs[0] 'round' 1 'num')
                    $prec = if ($callArgs.Count -ge 2) { [int](ConvertTo-PhpBuiltinInteger $callArgs[1] 'round' 2 'precision') } else { 0 }
                    if ([double]::IsNaN($num) -or [double]::IsInfinity($num)) { return $num }
                    if ($prec -ge 0 -and $prec -le 15) {
                        return [double][Math]::Round($num, $prec, [MidpointRounding]::AwayFromZero)
                    }
                    $factor = [Math]::Pow(10.0, $prec)
                    return [double]([Math]::Round($num * $factor, 0, [MidpointRounding]::AwayFromZero) / $factor)
                }
                'exp' { return [double][Math]::Exp((ConvertTo-PhpBuiltinFloat $callArgs[0] 'exp' 1 'num')) }
                'log' {
                    $n = ConvertTo-PhpBuiltinFloat $callArgs[0] 'log' 1 'num'
                    if ($callArgs.Count -ge 2) {
                        $b = ConvertTo-PhpBuiltinFloat $callArgs[1] 'log' 2 'base'
                        return [double][Math]::Log($n, $b)
                    }
                    return [double][Math]::Log($n)
                }
                'log10' { return [double][Math]::Log10((ConvertTo-PhpBuiltinFloat $callArgs[0] 'log10' 1 'num')) }
                'sin' { return [double][Math]::Sin((ConvertTo-PhpBuiltinFloat $callArgs[0] 'sin' 1 'num')) }
                'cos' { return [double][Math]::Cos((ConvertTo-PhpBuiltinFloat $callArgs[0] 'cos' 1 'num')) }
                'tan' { return [double][Math]::Tan((ConvertTo-PhpBuiltinFloat $callArgs[0] 'tan' 1 'num')) }
                'pi' { return [double][Math]::PI }
                'deg2rad' { return [double]((ConvertTo-PhpBuiltinFloat $callArgs[0] 'deg2rad' 1 'num') * [Math]::PI / 180.0) }
                'rad2deg' { return [double]((ConvertTo-PhpBuiltinFloat $callArgs[0] 'rad2deg' 1 'num') * 180.0 / [Math]::PI) }
                'hypot' {
                    $x = ConvertTo-PhpBuiltinFloat $callArgs[0] 'hypot' 1 'x'
                    $y = ConvertTo-PhpBuiltinFloat $callArgs[1] 'hypot' 2 'y'
                    return [double][Math]::Sqrt($x * $x + $y * $y)
                }
                { $_ -in @('srand','mt_srand') } {
                    $fnLow = ConvertTo-PhpAsciiLower $_
                    Assert-PhpStringBuiltinArity $fnLow $callArgs 0 2
                    $mode = 0
                    if ($callArgs.Count -ge 2) {
                        $mLong = ConvertTo-PhpBuiltinInteger $callArgs[1] $fnLow 2 'mode'
                        if ($mLong -eq 1) {
                            $mode = 1
                            if ($isCli -or $PhpDiagnostics) {
                                Write-PhpDiagnostic 8192 'The MT_RAND_PHP variant of Mt19937 is deprecated'
                            }
                        }
                    }
                    $mt = Get-PhpGlobalMt19937
                    if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) {
                        [long]$sLong = ConvertTo-PhpBuiltinInteger $callArgs[0] $fnLow 1 'seed' $true
                        [uint32]$uSeed = ($sLong -band 0xffffffffL)
                        $mt.Seed($uSeed, $mode)
                    } else {
                        [uint32]$uSeed = [AllPhp.RandomRuntime.ByteHelpers]::GenerateCryptoSeed32()
                        $mt.Seed($uSeed, $mode)
                    }
                    return $null
                }
                { $_ -in @('rand','mt_rand') } {
                    $fnLow = ConvertTo-PhpAsciiLower $_
                    $mt = Get-PhpGlobalMt19937
                    if ($callArgs.Count -eq 0) {
                        return [long]($mt.NextU32() -shr 1)
                    }
                    if ($callArgs.Count -ne 2) {
                        Throw-PhpError 'ArgumentCountError' ($fnLow + '() expects either 0 or 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $min = ConvertTo-PhpBuiltinInteger $callArgs[0] $fnLow 1 'min'
                    $max = ConvertTo-PhpBuiltinInteger $callArgs[1] $fnLow 2 'max'
                    if ($max -lt $min) {
                        if ($fnLow -ceq 'mt_rand') {
                            Throw-PhpError 'ValueError' 'mt_rand(): Argument #2 ($max) must be greater than or equal to argument #1 ($min)'
                        }
                        $tmp = $min; $min = $max; $max = $tmp
                    }
                    return [long]([AllPhp.RandomRuntime.PhpRandomOps]::RangeInt($mt, $min, $max, $true))
                }
                { $_ -in @('mt_getrandmax','getrandmax') } {
                    Assert-PhpStringBuiltinArity (ConvertTo-PhpAsciiLower $_) $callArgs 0 0
                    return [long]2147483647
                }
                'lcg_value' {
                    Assert-PhpStringBuiltinArity 'lcg_value' $callArgs 0 0
                    if ($isCli -or $PhpDiagnostics) {
                        Write-PhpDiagnostic 8192 'Function lcg_value() is deprecated since 8.4, use \Random\Randomizer::getFloat() instead'
                    }
                    $lcg = Get-PhpGlobalLcg
                    return [double]$lcg.Next()
                }
                'array_rand' {
                    Assert-PhpStringBuiltinArity 'array_rand' $callArgs 1 2
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_rand' 1 'array'
                    $num = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'array_rand' 2 'num' } else { [long]1 }
                    $cnt = $arr.Items.Count
                    if ($cnt -eq 0) {
                        Throw-PhpError 'ValueError' 'array_rand(): Argument #1 ($array) must not be empty'
                    }
                    if ($num -lt 1 -or $num -gt $cnt) {
                        Throw-PhpError 'ValueError' 'array_rand(): Argument #2 ($num) must be between 1 and the number of elements in argument #1 ($array)'
                    }
                    $mt = Get-PhpGlobalMt19937
                    $pickedIdxs = [AllPhp.RandomRuntime.PhpRandomOps]::PickArrayIndices($mt, $cnt, [int]$num)
                    $keysList = [object[]]::new($cnt)
                    $ki = 0
                    foreach ($ak in $arr.Items.Keys) { $keysList[$ki++] = $ak }
                    if ($num -eq 1) {
                        $kObj = $keysList[$pickedIdxs[0]]
                        if ($kObj.IsInteger) { return [long]$kObj.IntegerValue }
                        return $kObj.BytesValue
                    }
                    $outArr = New-PhpArray
                    foreach ($pi in $pickedIdxs) {
                        $kObj = $keysList[$pi]
                        $kv = if ($kObj.IsInteger) { [long]$kObj.IntegerValue } else { $kObj.BytesValue }
                        Set-PhpArrayItem $outArr $null $kv $true
                    }
                    return $outArr
                }
                'pack' {
                    if ($callArgs.Count -lt 1) {
                        Throw-PhpError 'ArgumentCountError' ('pack() expects at least 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $fmtStr = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'pack' 1 'format')
                    $restCnt = $callArgs.Count - 1
                    $restArr = [object[]]::new($restCnt)
                    for ($ri = 0; $ri -lt $restCnt; $ri++) {
                        $rv = $callArgs[$ri + 1]
                        if (Is-PhpRefCell $rv) { $rv = $rv.Value }
                        $restArr[$ri] = $rv
                    }
                    $toLongDel = [Func[object, long]]{ param($x) [long](To-PhpInt $x) }
                    $toDblDel = [Func[object, double]]{ param($x) [double](To-PhpDouble $x) }
                    $toBytDel = [Func[object, byte[]]]{ param($x) (To-PhpBytes $x).ToArray() }
                    try {
                        $packed = [AllPhp.RandomRuntime.PhpRandomOps]::PackBoxed($fmtStr, $restArr, $toLongDel, $toDblDel, $toBytDel)
                        return [AllPhp.ByteValues.PhpBytes]::FromBytes($packed)
                    } catch {
                        $curEx = $_.Exception
                        while ($null -ne $curEx) {
                            if ($curEx -is [AllPhp.RandomRuntime.PhpRandomValueException]) {
                                Throw-PhpError 'ValueError' $curEx.Message
                            }
                            $curEx = $curEx.InnerException
                        }
                        throw
                    }
                }
                'random_int' {
                    if ($callArgs.Count -ne 2) {
                        Throw-PhpError 'ArgumentCountError' ('random_int() expects exactly 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $min = ConvertTo-PhpBuiltinInteger $callArgs[0] 'random_int' 1 'min'
                    $max = ConvertTo-PhpBuiltinInteger $callArgs[1] 'random_int' 2 'max'
                    if ($max -lt $min) {
                        Throw-PhpError 'ValueError' 'random_int(): Argument #1 ($min) must be less than or equal to argument #2 ($max)'
                    }
                    if ($min -eq $max) { return $min }
                    $uRange = [uint64]([decimal]$max - [decimal]$min)
                    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
                    try {
                        $buf = New-Object byte[] 8
                        if ($uRange -eq [uint64]::MaxValue) {
                            $rng.GetBytes($buf)
                            return [BitConverter]::ToInt64($buf, 0)
                        }
                        $uSpan = $uRange + [uint64]1
                        $limit = [uint64]::MaxValue - (([uint64]::MaxValue % $uSpan) + [uint64]1) % $uSpan
                        do {
                            $rng.GetBytes($buf)
                            $rawU64 = [BitConverter]::ToUInt64($buf, 0)
                        } while ($rawU64 -gt $limit)
                        $off = $rawU64 % $uSpan
                        return [long]([decimal]$min + [decimal]$off)
                    } finally {
                        $rng.Dispose()
                    }
                }
                'random_bytes' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('random_bytes() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $rbLen = ConvertTo-PhpBuiltinInteger $callArgs[0] 'random_bytes' 1 'length'
                    if ($rbLen -lt 1) {
                        Throw-PhpError 'ValueError' 'random_bytes(): Argument #1 ($length) must be greater than 0'
                    }
                    $rbBuf = [byte[]]::new([int]$rbLen)
                    $rbRng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
                    try {
                        $rbRng.GetBytes($rbBuf)
                    } finally {
                        $rbRng.Dispose()
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($rbBuf)
                }
                { $_ -in @('ctype_alnum','ctype_alpha','ctype_cntrl','ctype_digit','ctype_graph','ctype_lower','ctype_print','ctype_punct','ctype_space','ctype_upper','ctype_xdigit') } {
                    $cFn = ConvertTo-PhpAsciiLower $name
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ($cFn + '() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $cVal = $callArgs[0]
                    if (Is-PhpRefCell $cVal) { $cVal = $cVal.Value }
                    [byte[]]$cBytes = $null
                    if (Is-PhpStringValue $cVal) {
                        $cBytes = (To-PhpBytes $cVal).ToArray()
                        if ($cBytes.Length -eq 0) { return $false }
                    } elseif ($cVal -is [long]) {
                        Write-PhpDiagnostic 8192 ($cFn + '(): Argument of type int will be interpreted as string in the future')
                        if ($cVal -ge -128 -and $cVal -le 255) {
                            [byte]$singleByte = if ($cVal -lt 0) { [byte]($cVal + 256) } else { [byte]$cVal }
                            $cBytes = [byte[]]@($singleByte)
                        } else {
                            $cBytes = [System.Text.Encoding]::ASCII.GetBytes($cVal.ToString([Globalization.CultureInfo]::InvariantCulture))
                        }
                    } else {
                        $cTypeName = Get-PhpBuiltinTypeName $cVal
                        Write-PhpDiagnostic 8192 ($cFn + '(): Argument of type ' + $cTypeName + ' will be interpreted as string in the future')
                        return $false
                    }
                    $curLoc = if ($state.ContainsKey('Locale') -and -not [string]::IsNullOrEmpty([string]$state.Locale)) { [string]$state.Locale } else { 'C' }
                    $isLatin1Loc = ($curLoc -notmatch '^(C|POSIX)(\.|$)' -and $curLoc -notmatch '(?i)utf-?8$')
                    for ($ci = 0; $ci -lt $cBytes.Length; $ci++) {
                        [int]$b = $cBytes[$ci]
                        $ok = switch ($cFn) {
                            'ctype_lower' { ($b -ge 0x61 -and $b -le 0x7A) -or ($isLatin1Loc -and (($b -ge 0xDF -and $b -le 0xF6) -or ($b -ge 0xF8 -and $b -le 0xFF))) }
                            'ctype_upper' { ($b -ge 0x41 -and $b -le 0x5A) -or ($isLatin1Loc -and (($b -ge 0xC0 -and $b -le 0xD6) -or ($b -ge 0xD8 -and $b -le 0xDE))) }
                            'ctype_alpha' { ($b -ge 0x41 -and $b -le 0x5A) -or ($b -ge 0x61 -and $b -le 0x7A) -or ($isLatin1Loc -and (($b -ge 0xC0 -and $b -le 0xD6) -or ($b -ge 0xD8 -and $b -le 0xF6) -or ($b -ge 0xF8 -and $b -le 0xFF))) }
                            'ctype_digit' { ($b -ge 0x30 -and $b -le 0x39) }
                            'ctype_alnum' { ($b -ge 0x30 -and $b -le 0x39) -or ($b -ge 0x41 -and $b -le 0x5A) -or ($b -ge 0x61 -and $b -le 0x7A) -or ($isLatin1Loc -and (($b -ge 0xC0 -and $b -le 0xD6) -or ($b -ge 0xD8 -and $b -le 0xF6) -or ($b -ge 0xF8 -and $b -le 0xFF))) }
                            'ctype_cntrl' { ($b -le 0x1F) -or ($b -eq 0x7F) -or ($isLatin1Loc -and ($b -ge 0x80 -and $b -le 0x9F)) }
                            'ctype_punct' { ($b -ge 0x21 -and $b -le 0x2F) -or ($b -ge 0x3A -and $b -le 0x40) -or ($b -ge 0x5B -and $b -le 0x60) -or ($b -ge 0x7B -and $b -le 0x7E) -or ($isLatin1Loc -and (($b -ge 0xA1 -and $b -le 0xBF) -or ($b -eq 0xD7) -or ($b -eq 0xF7))) }
                            'ctype_graph' { ($b -ge 0x21 -and $b -le 0x7E) -or ($isLatin1Loc -and ($b -ge 0xA1 -and $b -le 0xFF)) }
                            'ctype_print' { ($b -ge 0x20 -and $b -le 0x7E) -or ($isLatin1Loc -and ($b -ge 0xA0 -and $b -le 0xFF)) }
                            'ctype_space' { ($b -ge 0x09 -and $b -le 0x0D) -or ($b -eq 0x20) }
                            'ctype_xdigit' { ($b -ge 0x30 -and $b -le 0x39) -or ($b -ge 0x41 -and $b -le 0x46) -or ($b -ge 0x61 -and $b -le 0x66) }
                        }
                        if (-not $ok) { return $false }
                    }
                    return $true
                }
                'filter_list' {
                    Assert-PhpStringBuiltinArity 'filter_list' $callArgs 0 0
                    $flArr = New-PhpArray
                    foreach ($fnm in $script:ALLPhpFilterOrderedNames) {
                        Set-PhpArrayItem $flArr $null (To-PhpBytes $fnm) $true
                    }
                    return $flArr
                }
                'filter_id' {
                    Assert-PhpStringBuiltinArity 'filter_id' $callArgs 1 1
                    $fnm = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'filter_id' 1 'name')
                    if ($script:ALLPhpFilterIdByName.ContainsKey($fnm)) {
                        return [long]$script:ALLPhpFilterIdByName[$fnm]
                    }
                    return $false
                }
                'filter_has_var' {
                    Assert-PhpStringBuiltinArity 'filter_has_var' $callArgs 2 2
                    $inType = ConvertTo-PhpBuiltinInteger $callArgs[0] 'filter_has_var' 1 'input_type'
                    $vName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'filter_has_var' 2 'var_name')
                    $srcArr = Get-PhpRawInputSourceArray $inType 'filter_has_var'
                    if ($null -eq $srcArr -or -not (Is-PhpArray $srcArr)) { return $false }
                    $pk = To-PhpKey (To-PhpBytes $vName)
                    return $srcArr.Items.Contains($pk)
                }
                'filter_input' {
                    Assert-PhpStringBuiltinArity 'filter_input' $callArgs 2 4
                    $inType = ConvertTo-PhpBuiltinInteger $callArgs[0] 'filter_input' 1 'type'
                    $vName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'filter_input' 2 'var_name')
                    $srcArr = Get-PhpRawInputSourceArray $inType 'filter_input'
                    $fid = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'filter_input' 3 'filter' } else { [long]516 }
                    $opt = if ($callArgs.Count -ge 4) { $callArgs[3] } else { [long]0 }
                    $pk = To-PhpKey (To-PhpBytes $vName)
                    $exists = ($null -ne $srcArr -and (Is-PhpArray $srcArr) -and $srcArr.Items.Contains($pk))
                    $rawVal = if ($exists) { $srcArr.Items[$pk] } else { $null }
                    return (Invoke-PhpFilterVarCore $rawVal $fid $opt 'filter_input' 4 $true $exists $vName)
                }
                'filter_var' {
                    Assert-PhpStringBuiltinArity 'filter_var' $callArgs 1 3
                    $val = $callArgs[0]
                    $fid = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'filter_var' 2 'filter' } else { [long]516 }
                    $opt = if ($callArgs.Count -ge 3) { $callArgs[2] } else { [long]0 }
                    return (Invoke-PhpFilterVarCore $val $fid $opt 'filter_var' 3 $false $true '')
                }
                'filter_input_array' {
                    Assert-PhpStringBuiltinArity 'filter_input_array' $callArgs 1 3
                    $inType = ConvertTo-PhpBuiltinInteger $callArgs[0] 'filter_input_array' 1 'type'
                    $srcArr = Get-PhpRawInputSourceArray $inType 'filter_input_array'
                    $opt = if ($callArgs.Count -ge 2) { $callArgs[1] } else { [long]516 }
                    $addEmpty = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinBoolean $callArgs[2] 'filter_input_array' 3 'add_empty' } else { $true }
                    return (Invoke-PhpFilterArrayCore $srcArr $opt $addEmpty 'filter_input_array' $true)
                }
                'filter_var_array' {
                    Assert-PhpStringBuiltinArity 'filter_var_array' $callArgs 1 3
                    $srcArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'filter_var_array' 1 'array'
                    $opt = if ($callArgs.Count -ge 2) { $callArgs[1] } else { [long]516 }
                    $addEmpty = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinBoolean $callArgs[2] 'filter_var_array' 3 'add_empty' } else { $true }
                    return (Invoke-PhpFilterArrayCore $srcArr $opt $addEmpty 'filter_var_array' $false)
                }
                'token_name' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('token_name() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $tokId = ConvertTo-PhpBuiltinInteger $callArgs[0] 'token_name' 1 'id'
                    $tokName = if ($tokId -ge [int]::MinValue -and $tokId -le [int]::MaxValue) {
                        [AllPhp.TokenizerRuntime.PhpTokenizer]::TokenName([int]$tokId)
                    } else {
                        'UNKNOWN'
                    }
                    return (To-PhpBytes $tokName)
                }
                { $_ -in @('token_get_all','__all_php_tokenize') } {
                    $tFn = ConvertTo-PhpAsciiLower $name
                    $includePos = ($tFn -ceq '__all_php_tokenize')
                    $publicFn = if ($includePos) { 'PhpToken::tokenize' } else { 'token_get_all' }
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ($publicFn + '() expects between 1 and 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $codeBytesObj = ConvertTo-PhpBuiltinBytes $callArgs[0] $publicFn 1 'code'
                    $tokFlags = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] $publicFn 2 'flags' } else { [long]0 }
                    $shortOpenTag = ($state.Ini.ContainsKey('short_open_tag') -and (([string]$state.Ini['short_open_tag']).Trim().ToLowerInvariant() -in @('1','on','true','yes')))
                    $tokenParse = (($tokFlags -band 1) -ne 0)
                    $rawCodeBytes = $codeBytesObj.ToArray()
                    $tokRes = [AllPhp.TokenizerRuntime.PhpTokenizer]::Tokenize($rawCodeBytes, $shortOpenTag, $tokenParse)
                    Add-PhpMemoryAllocation ([long](1024 + $rawCodeBytes.Length * 8 + $tokRes.Tokens.Count * 128))
                    if ($tokenParse) {
                        if ($tokRes.Warnings.Count -gt 0) {
                            $savedTokSn = $state.ScriptName
                            $savedTokLn = $state.Line
                            $savedTokBuiltinF = $state.ActiveBuiltinFrame
                            $hadForceInternal = $state.ContainsKey('ForceInternalErrFrame')
                            $savedForceInternal = if ($hadForceInternal) { $state['ForceInternalErrFrame'] } else { $null }
                            try {
                                $state.ScriptName = ''
                                if ($includePos) {
                                    $state.ActiveBuiltinFrame = $null
                                    $state['ForceInternalErrFrame'] = $true
                                }
                                foreach ($tw in $tokRes.Warnings) {
                                    $state.Line = [long]$tw.ErrorLine
                                    Write-PhpDiagnostic 8192 $tw.ErrorMessage
                                }
                            } finally {
                                if ($hadForceInternal) { $state['ForceInternalErrFrame'] = $savedForceInternal } else { $state.Remove('ForceInternalErrFrame') }
                                $state.ActiveBuiltinFrame = $savedTokBuiltinF
                                $state.ScriptName = $savedTokSn
                                $state.Line = $savedTokLn
                            }
                        }
                        if (-not [string]::IsNullOrEmpty($tokRes.ParseErrorMessage)) {
                            $savedErrSn = $state.ScriptName
                            $savedErrLn = $state.Line
                            try {
                                $state.ScriptName = ''
                                $state.Line = [long]$tokRes.ParseErrorLine
                                Ensure-PhpPrelude
                                $peObj = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='ParseError'; Args=@([pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes $tokRes.ParseErrorMessage) }) })
                                $peObj.Props['file'] = [AllPhp.ByteValues.PhpBytes]::Empty
                                $peObj.Props['line'] = [long]$tokRes.ParseErrorLine
                                Throw-PhpObject $peObj
                            } finally {
                                $state.ScriptName = $savedErrSn
                                $state.Line = $savedErrLn
                            }
                        }
                        $lenientUtf8 = [System.Text.UTF8Encoding]::new($false, $false)
                        $codeTextForParse = $lenientUtf8.GetString($rawCodeBytes)
                        $comp = Compile-PhpNestedSourceUnit $codeTextForParse 'token_get_all' $false
                        if (-not $comp.Succeeded) {
                            if ($null -ne $comp.CompileError -and $comp.CompileError.Type -ceq 'CompileError') {
                                $ceLn = if ($comp.CompileError.PSObject.Properties['Line']) { [long]$comp.CompileError.Line } else { [long]1 }
                                Ensure-PhpPrelude
                                $peObj2 = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='ParseError'; Args=@([pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes ([string]$comp.CompileError.Message)) }) })
                                $peObj2.Props['file'] = [AllPhp.ByteValues.PhpBytes]::Empty
                                $peObj2.Props['line'] = $ceLn
                                Throw-PhpObject $peObj2
                            }
                            Raise-PhpLoadedCompileFailure $comp
                        }
                    }
                    $outArr = New-PhpArray
                    $tokCount = $tokRes.Tokens.Count
                    $k0 = [AllPhp.ByteValues.PhpKey]::FromInteger([long]0)
                    $k1 = [AllPhp.ByteValues.PhpKey]::FromInteger([long]1)
                    $k2 = [AllPhp.ByteValues.PhpKey]::FromInteger([long]2)
                    $k3 = [AllPhp.ByteValues.PhpKey]::FromInteger([long]3)
                    for ($ti = 0; $ti -lt $tokCount; $ti++) {
                        $te = $tokRes.Tokens[$ti]
                        $tBytes = [AllPhp.ByteValues.PhpBytes]::FromBytes($te.Text)
                        $okKey = [AllPhp.ByteValues.PhpKey]::FromInteger([long]$ti)
                        if (-not $includePos -and $te.Id -lt 256) {
                            $outArr.Items[$okKey] = $tBytes
                        } else {
                            $entryArr = New-PhpArray
                            $entryArr.Items[$k0] = [long]$te.Id
                            $entryArr.Items[$k1] = $tBytes
                            $entryArr.Items[$k2] = [long]$te.Line
                            if ($includePos) {
                                $entryArr.Items[$k3] = [long]$te.Pos
                                $entryArr.NextIndex = [long]4
                            } else {
                                $entryArr.NextIndex = [long]3
                            }
                            $outArr.Items[$okKey] = $entryArr
                        }
                    }
                    $outArr.NextIndex = if ($tokCount -gt 0) { [long]$tokCount } else { [long]::MinValue }
                    return $outArr
                }
                'md5' {
                    Assert-PhpStringBuiltinArity 'md5' $callArgs 1 2
                    $bytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'md5' 1 'string').ToArray()
                    $raw = if ($callArgs.Count -eq 2) { Is-Truthy $callArgs[1] } else { $false }
                    $out = [AllPhp.NativeEngine.RustBridge]::Md5($bytes, $raw, $phpAdapterDir)
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($out)
                }
                'md5_file' {
                    Assert-PhpStringBuiltinArity 'md5_file' $callArgs 1 2
                    $fPath = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'md5_file' 1 'filename')
                    if ([string]::IsNullOrEmpty($fPath) -or $fPath.IndexOf([char]0) -ge 0) {
                        Write-PhpDiagnostic 2 ('md5_file(' + $fPath + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    $resolved = Resolve-PhpFilesystemPath $fPath $false
                    if (-not [IO.File]::Exists($resolved)) {
                        Write-PhpDiagnostic 2 ('md5_file(' + $fPath + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    $bytes = [IO.File]::ReadAllBytes($resolved)
                    $raw = if ($callArgs.Count -eq 2) { Is-Truthy $callArgs[1] } else { $false }
                    $out = [AllPhp.NativeEngine.RustBridge]::Md5($bytes, $raw, $phpAdapterDir)
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($out)
                }
                'sha1' {
                    Assert-PhpStringBuiltinArity 'sha1' $callArgs 1 2
                    $bytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'sha1' 1 'string').ToArray()
                    $raw = if ($callArgs.Count -eq 2) { Is-Truthy $callArgs[1] } else { $false }
                    $out = [AllPhp.NativeEngine.RustBridge]::Sha1($bytes, $raw, $phpAdapterDir)
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($out)
                }
                'crc32' {
                    Assert-PhpStringBuiltinArity 'crc32' $callArgs 1 1
                    $bytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'crc32' 1 'string').ToArray()
                    return [long][AllPhp.NativeEngine.RustBridge]::Crc32($bytes, $phpAdapterDir)
                }
                {$_ -cin @('hash','hash_file','hash_hmac','hash_hmac_file','hash_init','hash_update','hash_update_stream','hash_update_file','hash_final','hash_copy','hash_algos','hash_hmac_algos','hash_pbkdf2','hash_equals','hash_hkdf')} {
                    $fnLow = ConvertTo-PhpAsciiLower $name
                    $hashSig = Get-PhpBuiltinSignatureDef $fnLow
                    $savedHashFrame = $state.ActiveBuiltinFrame
                    $hashStackIdx = $state.CallStack.Count
                    if ($null -ne $savedHashFrame) {
                        if ($null -ne $hashSig) {
                            $savedHashFrame | Add-Member -NotePropertyName ParamDefs -NotePropertyValue @($hashSig.Params) -Force
                        }
                        $savedHashFrame.Args = @($callArgs)
                        [void]$state.CallStack.Add($savedHashFrame)
                        $state.ActiveBuiltinFrame = $null
                    }
                    try {
                        $resolveHashOpts = {
                            param([string]$hFn, [string]$hAlgoNorm, $optsRaw, [int]$argNum)
                            $optsArr = Assert-PhpBuiltinArrayArg $optsRaw $hFn $argNum 'options'
                            $hasSeed = $false; $seedU64 = [uint64]0; $secBytes = $null
                            if ($hAlgoNorm -cnotin @('murmur3a','murmur3c','murmur3f','xxh32','xxh64','xxh3','xxh128')) {
                                return [pscustomobject]@{ HasSeed=$false; Seed=[uint64]0; Secret=$null }
                            }
                            $seedKey = To-PhpKey (To-PhpBytes 'seed') $false 'seed'
                            if ($optsArr.Items.Contains($seedKey)) {
                                $sv = $optsArr.Items[$seedKey]; if (Is-PhpRefCell $sv) { $sv = $sv.Value }
                                if ($sv -is [long]) {
                                    $hasSeed = $true
                                    $seedU64 = [System.BitConverter]::ToUInt64([System.BitConverter]::GetBytes([long]$sv), 0)
                                } elseif ($hAlgoNorm -cin @('xxh3','xxh128')) {
                                    Write-PhpDiagnostic 8192 ($hFn + '(): Passing a seed of a type other than int is deprecated because it is ignored')
                                } else {
                                    Write-PhpDiagnostic 8192 ($hFn + '(): Passing a seed of a type other than int is deprecated because it is the same as setting the seed to 0')
                                }
                            }
                            if ($hAlgoNorm -cin @('xxh3','xxh128')) {
                                $secKey = To-PhpKey (To-PhpBytes 'secret') $false 'secret'
                                if ($optsArr.Items.Contains($secKey)) {
                                    if ($hasSeed) {
                                        Throw-PhpError 'ValueError' ($hAlgoNorm + ': Only one of seed or secret is to be passed for initialization')
                                    }
                                    $secVal = $optsArr.Items[$secKey]; if (Is-PhpRefCell $secVal) { $secVal = $secVal.Value }
                                    if (-not (Is-PhpStringValue $secVal)) {
                                        Write-PhpDiagnostic 8192 ($hFn + '(): Passing a secret of a type other than string is deprecated because it implicitly converts to a string, potentially hiding bugs')
                                    }
                                    $secBytes = (To-PhpBytes $secVal).ToArray()
                                    if ($secBytes.Length -lt 136) {
                                        Throw-PhpError 'ValueError' ($hAlgoNorm + ': Secret length must be >= 136 bytes, ' + $secBytes.Length + ' bytes passed')
                                    }
                                }
                            }
                            return [pscustomobject]@{ HasSeed=$hasSeed; Seed=$seedU64; Secret=$secBytes }
                        }
                        $readHashFile = {
                            param([string]$hFn, [string]$fileText)
                            if ($fileText.IndexOf([char]0) -ge 0) {
                                Throw-PhpError 'ValueError' ($hFn + '(): Argument #2 ($filename) must not contain any null bytes')
                            }
                            if ([string]::IsNullOrEmpty($fileText)) {
                                Write-PhpDiagnostic 2 ($hFn + '(): Path must not be empty')
                                return $null
                            }
                            if ($fileText -cmatch '^data:([^,]*),(.*)$') {
                                $dMeta = $Matches[1]; $dBody = $Matches[2]
                                try {
                                    if ($dMeta -match ';base64') { return [Convert]::FromBase64String($dBody) }
                                    return [Text.Encoding]::UTF8.GetBytes([Uri]::UnescapeDataString($dBody))
                                } catch {
                                    Write-PhpDiagnostic 2 ($hFn + '(' + $fileText + '): Failed to open stream: invalid data URI')
                                    return $null
                                }
                            }
                            if (-not (Test-PhpOpenBasedir $fileText $hFn $true)) {
                                Write-PhpDiagnostic 2 ($hFn + '(' + $fileText + '): Failed to open stream: Operation not permitted')
                                return $null
                            }
                            $resolved = Resolve-PhpFilesystemPath $fileText $false
                            if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) {
                                Write-PhpDiagnostic 2 ($hFn + '(' + $fileText + '): Failed to open stream: No such file or directory')
                                return $null
                            }
                            return [IO.File]::ReadAllBytes($resolved)
                        }
                        $getHashCtxState = {
                            param([string]$hFn, $ctxArg)
                            $cv = if (Is-PhpRefCell $ctxArg) { $ctxArg.Value } else { $ctxArg }
                            if (-not (Is-PhpObject $cv) -or -not (Test-PhpNameEqual $cv.Class 'HashContext')) {
                                Throw-PhpError 'TypeError' ($hFn + '(): Argument #1 ($context) must be of type HashContext, ' + (Get-PhpBuiltinTypeName $cv) + ' given')
                            }
                            if (-not $cv.PSObject.Properties['HashContextState'] -or $null -eq $cv.HashContextState -or $cv.HashContextState.IsFinalized) {
                                Throw-PhpError 'ValueError' ($hFn + '(): Argument #1 ($context) must be a valid, non-finalized HashContext')
                            }
                            return $cv.HashContextState
                        }
                        $newHashCtxObj = {
                            param([AllPhp.HashRuntime.PhpHashContextState]$hcState)
                            Ensure-PhpPrelude
                            $ctxObj = [pscustomobject]@{
                                PhpType='object'; Id=(New-PhpObjectId); Class='HashContext'
                                Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                PrivateProps=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                UnsetProps=[System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                            }
                            $ctxObj.PSObject.Properties.Add([System.Management.Automation.PSNoteProperty]::new('HashContextState', $hcState))
                            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($ctxObj) }
                            return $ctxObj
                        }

                        switch ($fnLow) {
                            'hash_algos' {
                                Assert-PhpStringBuiltinArity 'hash_algos' $callArgs 0 0
                                $out = New-PhpArray
                                foreach ($aName in [AllPhp.HashRuntime.HashEngine]::AllAlgos) {
                                    Set-PhpArrayItem $out $null (To-PhpBytes $aName) $true
                                }
                                return $out
                            }
                            'hash_hmac_algos' {
                                Assert-PhpStringBuiltinArity 'hash_hmac_algos' $callArgs 0 0
                                $out = New-PhpArray
                                foreach ($aName in [AllPhp.HashRuntime.HashEngine]::HmacAlgos) {
                                    Set-PhpArrayItem $out $null (To-PhpBytes $aName) $true
                                }
                                return $out
                            }
                            'hash_equals' {
                                Assert-PhpStringBuiltinArity 'hash_equals' $callArgs 2 2
                                $kRaw = $callArgs[0]; if (Is-PhpRefCell $kRaw) { $kRaw = $kRaw.Value }
                                if (-not (Is-PhpStringValue $kRaw)) {
                                    Throw-PhpError 'TypeError' ('hash_equals(): Argument #1 ($known_string) must be of type string, ' + (Get-PhpBuiltinTypeName $kRaw) + ' given')
                                }
                                $uRaw = $callArgs[1]; if (Is-PhpRefCell $uRaw) { $uRaw = $uRaw.Value }
                                if (-not (Is-PhpStringValue $uRaw)) {
                                    Throw-PhpError 'TypeError' ('hash_equals(): Argument #2 ($user_string) must be of type string, ' + (Get-PhpBuiltinTypeName $uRaw) + ' given')
                                }
                                $known = (To-PhpBytes $kRaw).ToArray()
                                $user = (To-PhpBytes $uRaw).ToArray()
                                return [AllPhp.HashRuntime.HashEngine]::ConstantTimeEquals($known, $user)
                            }
                            'hash' {
                                Assert-PhpStringBuiltinArity 'hash' $callArgs 2 4
                                $algoNorm = [AllPhp.HashRuntime.HashEngine]::NormalizeAlgo((Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'hash' 1 'algo')))
                                if (-not [AllPhp.HashRuntime.HashEngine]::IsValidAlgo($algoNorm)) {
                                    Throw-PhpError 'ValueError' 'hash(): Argument #1 ($algo) must be a valid hashing algorithm'
                                }
                                $dataBytes = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'hash' 2 'data').ToArray()
                                $binary = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinBoolean $callArgs[2] 'hash' 3 'binary' } else { $false }
                                $opts = if ($callArgs.Count -ge 4) { & $resolveHashOpts 'hash' $algoNorm $callArgs[3] 4 } else { [pscustomobject]@{ HasSeed=$false; Seed=[uint64]0; Secret=$null } }
                                $resBytes = [AllPhp.HashRuntime.HashEngine]::ComputeOnce($algoNorm, $dataBytes, $binary, [bool]$opts.HasSeed, [uint64]$opts.Seed, $opts.Secret)
                                return [AllPhp.ByteValues.PhpBytes]::FromBytes($resBytes)
                            }
                            'hash_file' {
                                Assert-PhpStringBuiltinArity 'hash_file' $callArgs 2 4
                                $algoNorm = [AllPhp.HashRuntime.HashEngine]::NormalizeAlgo((Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'hash_file' 1 'algo')))
                                if (-not [AllPhp.HashRuntime.HashEngine]::IsValidAlgo($algoNorm)) {
                                    Throw-PhpError 'ValueError' 'hash_file(): Argument #1 ($algo) must be a valid hashing algorithm'
                                }
                                $fileText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'hash_file' 2 'filename')
                                $binary = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinBoolean $callArgs[2] 'hash_file' 3 'binary' } else { $false }
                                $opts = if ($callArgs.Count -ge 4) { & $resolveHashOpts 'hash_file' $algoNorm $callArgs[3] 4 } else { [pscustomobject]@{ HasSeed=$false; Seed=[uint64]0; Secret=$null } }
                                $fileBytes = & $readHashFile 'hash_file' $fileText
                                if ($null -eq $fileBytes) { return $false }
                                $resBytes = [AllPhp.HashRuntime.HashEngine]::ComputeOnce($algoNorm, $fileBytes, $binary, [bool]$opts.HasSeed, [uint64]$opts.Seed, $opts.Secret)
                                return [AllPhp.ByteValues.PhpBytes]::FromBytes($resBytes)
                            }
                            'hash_hmac' {
                                Assert-PhpStringBuiltinArity 'hash_hmac' $callArgs 3 4
                                $algoNorm = [AllPhp.HashRuntime.HashEngine]::NormalizeAlgo((Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'hash_hmac' 1 'algo')))
                                if (-not [AllPhp.HashRuntime.HashEngine]::IsCryptoAlgo($algoNorm)) {
                                    Throw-PhpError 'ValueError' 'hash_hmac(): Argument #1 ($algo) must be a valid cryptographic hashing algorithm'
                                }
                                $dataBytes = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'hash_hmac' 2 'data').ToArray()
                                $keyBytes = (ConvertTo-PhpBuiltinBytes $callArgs[2] 'hash_hmac' 3 'key').ToArray()
                                $binary = if ($callArgs.Count -ge 4) { ConvertTo-PhpBuiltinBoolean $callArgs[3] 'hash_hmac' 4 'binary' } else { $false }
                                $resBytes = [AllPhp.HashRuntime.HashEngine]::ComputeHmac($algoNorm, $dataBytes, $keyBytes, $binary)
                                return [AllPhp.ByteValues.PhpBytes]::FromBytes($resBytes)
                            }
                            'hash_hmac_file' {
                                Assert-PhpStringBuiltinArity 'hash_hmac_file' $callArgs 3 4
                                $algoNorm = [AllPhp.HashRuntime.HashEngine]::NormalizeAlgo((Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'hash_hmac_file' 1 'algo')))
                                if (-not [AllPhp.HashRuntime.HashEngine]::IsCryptoAlgo($algoNorm)) {
                                    Throw-PhpError 'ValueError' 'hash_hmac_file(): Argument #1 ($algo) must be a valid cryptographic hashing algorithm'
                                }
                                $fileText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'hash_hmac_file' 2 'filename')
                                $keyBytes = (ConvertTo-PhpBuiltinBytes $callArgs[2] 'hash_hmac_file' 3 'key').ToArray()
                                $binary = if ($callArgs.Count -ge 4) { ConvertTo-PhpBuiltinBoolean $callArgs[3] 'hash_hmac_file' 4 'binary' } else { $false }
                                $fileBytes = & $readHashFile 'hash_hmac_file' $fileText
                                if ($null -eq $fileBytes) { return $false }
                                $resBytes = [AllPhp.HashRuntime.HashEngine]::ComputeHmac($algoNorm, $fileBytes, $keyBytes, $binary)
                                return [AllPhp.ByteValues.PhpBytes]::FromBytes($resBytes)
                            }
                            'hash_init' {
                                Assert-PhpStringBuiltinArity 'hash_init' $callArgs 1 4
                                $algoNorm = [AllPhp.HashRuntime.HashEngine]::NormalizeAlgo((Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'hash_init' 1 'algo')))
                                if (-not [AllPhp.HashRuntime.HashEngine]::IsValidAlgo($algoNorm)) {
                                    Throw-PhpError 'ValueError' 'hash_init(): Argument #1 ($algo) must be a valid hashing algorithm'
                                }
                                $flags = if ($callArgs.Count -ge 2) { [int](ConvertTo-PhpBuiltinInteger $callArgs[1] 'hash_init' 2 'flags') } else { 0 }
                                if (($flags -band 1) -ne 0 -and -not [AllPhp.HashRuntime.HashEngine]::IsCryptoAlgo($algoNorm)) {
                                    Throw-PhpError 'ValueError' 'hash_init(): Argument #1 ($algo) must be a cryptographic hashing algorithm if HMAC is requested'
                                }
                                $keyBytes = if ($callArgs.Count -ge 3) { (ConvertTo-PhpBuiltinBytes $callArgs[2] 'hash_init' 3 'key').ToArray() } else { [byte[]]@() }
                                if (($flags -band 1) -ne 0 -and $keyBytes.Length -eq 0) {
                                    Throw-PhpError 'ValueError' 'hash_init(): Argument #3 ($key) must not be empty when HMAC is requested'
                                }
                                $opts = if ($callArgs.Count -ge 4) { & $resolveHashOpts 'hash_init' $algoNorm $callArgs[3] 4 } else { [pscustomobject]@{ HasSeed=$false; Seed=[uint64]0; Secret=$null } }
                                $hcState = [AllPhp.HashRuntime.HashEngine]::CreateContext($algoNorm, $flags, $keyBytes, [bool]$opts.HasSeed, [uint64]$opts.Seed, $opts.Secret)
                                return (& $newHashCtxObj $hcState)
                            }
                            'hash_update' {
                                Assert-PhpStringBuiltinArity 'hash_update' $callArgs 2 2
                                $hc = & $getHashCtxState 'hash_update' $callArgs[0]
                                $dataBytes = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'hash_update' 2 'data').ToArray()
                                if ($dataBytes.Length -gt 0) { $hc.Update($dataBytes, 0, $dataBytes.Length) }
                                return $true
                            }
                            'hash_update_stream' {
                                Assert-PhpStringBuiltinArity 'hash_update_stream' $callArgs 2 3
                                $hc = & $getHashCtxState 'hash_update_stream' $callArgs[0]
                                $stream = $callArgs[1]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                                if ($null -eq $stream -or -not ($stream -is [pscustomobject] -and (($stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource) -or ($stream.PSObject.Properties['PhpType'] -and $stream.PhpType -ceq 'resource')))) {
                                    Throw-PhpError 'TypeError' ('hash_update_stream(): Argument #2 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $stream) + ' given')
                                }
                                if ($stream.PSObject.Properties['StreamClosed'] -and [bool]$stream.StreamClosed) {
                                    Throw-PhpError 'TypeError' 'hash_update_stream(): supplied resource is not a valid stream resource'
                                }
                                $reqLen = if ($callArgs.Count -ge 3) { [long](ConvertTo-PhpBuiltinInteger $callArgs[2] 'hash_update_stream' 3 'length') } else { [long]-1 }
                                if ($reqLen -eq 0) { return [long]0 }
                                $readMax = if ($reqLen -lt 0) { [long]::MaxValue } else { $reqLen }
                                $sPath = if ($stream.PSObject.Properties['StreamPath']) { [string]$stream.StreamPath } else { '' }
                                $curPos = if ($stream.PSObject.Properties['StreamPos']) { [long]$stream.StreamPos } else { [long]0 }
                                $slice = [byte[]]@()
                                if ($stream.PSObject.Properties['StreamDataBytes'] -and $null -ne $stream.StreamDataBytes) {
                                    $rawSB = [byte[]]$stream.StreamDataBytes
                                    $avail = [Math]::Max([long]0, [long]$rawSB.Length - $curPos)
                                    $take = [int][Math]::Min($readMax, $avail)
                                    if ($take -gt 0) {
                                        $slice = [byte[]]::new($take)
                                        [Array]::Copy($rawSB, [int]$curPos, $slice, 0, $take)
                                    }
                                } elseif ($sPath -cmatch '^data:([^,]*),(.*)$') {
                                    $dMeta = $Matches[1]; $dBody = $Matches[2]
                                    $rawSB = if ($dMeta -match ';base64') { [Convert]::FromBase64String($dBody) } else { [Text.Encoding]::UTF8.GetBytes([Uri]::UnescapeDataString($dBody)) }
                                    $avail = [Math]::Max([long]0, [long]$rawSB.Length - $curPos)
                                    $take = [int][Math]::Min($readMax, $avail)
                                    if ($take -gt 0) {
                                        $slice = [byte[]]::new($take)
                                        [Array]::Copy($rawSB, [int]$curPos, $slice, 0, $take)
                                    }
                                } elseif (-not [string]::IsNullOrEmpty($sPath) -and [IO.File]::Exists($sPath)) {
                                    $fsR = [IO.File]::Open($sPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
                                    try {
                                        $avail = [Math]::Max([long]0, $fsR.Length - $curPos)
                                        $take = [int][Math]::Min($readMax, $avail)
                                        if ($take -gt 0) {
                                            [void]$fsR.Seek($curPos, [IO.SeekOrigin]::Begin)
                                            $slice = [byte[]]::new($take)
                                            $gotTotal = 0
                                            while ($gotTotal -lt $take) {
                                                $got = $fsR.Read($slice, $gotTotal, $take - $gotTotal)
                                                if ($got -le 0) { break }
                                                $gotTotal += $got
                                            }
                                            if ($gotTotal -lt $take) { [Array]::Resize([ref]$slice, $gotTotal) }
                                        }
                                    } finally {
                                        $fsR.Dispose()
                                    }
                                }
                                if ($slice.Length -eq 0) { return [long]0 }
                                if ($stream.PSObject.Properties['StreamPos']) { $stream.StreamPos = $curPos + $slice.Length }
                                else { $stream | Add-Member -NotePropertyName StreamPos -NotePropertyValue ($curPos + $slice.Length) -Force }
                                if ($stream.PSObject.Properties['Filters'] -and $null -ne $stream.Filters -and $stream.Filters.Count -gt 0) {
                                    foreach ($fltName in $stream.Filters) {
                                        if ($fltName -ieq 'string.rot13') {
                                            for ($fi = 0; $fi -lt $slice.Length; $fi++) {
                                                $fb = $slice[$fi]
                                                if ($fb -ge 65 -and $fb -le 90) { $slice[$fi] = [byte]((($fb - 65 + 13) % 26) + 65) }
                                                elseif ($fb -ge 97 -and $fb -le 122) { $slice[$fi] = [byte]((($fb - 97 + 13) % 26) + 97) }
                                            }
                                        }
                                    }
                                }
                                $hc.Update($slice, 0, $slice.Length)
                                return [long]$slice.Length
                            }
                            'hash_update_file' {
                                Assert-PhpStringBuiltinArity 'hash_update_file' $callArgs 2 3
                                $hc = & $getHashCtxState 'hash_update_file' $callArgs[0]
                                $fileText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'hash_update_file' 2 'filename')
                                if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) {
                                    $sc = $callArgs[2]; if (Is-PhpRefCell $sc) { $sc = $sc.Value }
                                    if ($null -ne $sc -and -not ($sc -is [pscustomobject] -and $sc.PSObject.Properties['IsPhpResource'] -and [bool]$sc.IsPhpResource)) {
                                        Throw-PhpError 'TypeError' ('hash_update_file(): Argument #3 ($stream_context) must be of type ?resource, ' + (Get-PhpBuiltinTypeName $sc) + ' given')
                                    }
                                }
                                $fileBytes = & $readHashFile 'hash_update_file' $fileText
                                if ($null -eq $fileBytes) { return $false }
                                if ($fileBytes.Length -gt 0) { $hc.Update($fileBytes, 0, $fileBytes.Length) }
                                return $true
                            }
                            'hash_final' {
                                Assert-PhpStringBuiltinArity 'hash_final' $callArgs 1 2
                                $hc = & $getHashCtxState 'hash_final' $callArgs[0]
                                $binary = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinBoolean $callArgs[1] 'hash_final' 2 'binary' } else { $false }
                                $resBytes = $hc.Final($binary)
                                return [AllPhp.ByteValues.PhpBytes]::FromBytes($resBytes)
                            }
                            'hash_copy' {
                                Assert-PhpStringBuiltinArity 'hash_copy' $callArgs 1 1
                                $hc = & $getHashCtxState 'hash_copy' $callArgs[0]
                                return (& $newHashCtxObj ($hc.Clone()))
                            }
                            'hash_pbkdf2' {
                                Assert-PhpStringBuiltinArity 'hash_pbkdf2' $callArgs 4 7
                                $algoNorm = [AllPhp.HashRuntime.HashEngine]::NormalizeAlgo((Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'hash_pbkdf2' 1 'algo')))
                                if (-not [AllPhp.HashRuntime.HashEngine]::IsCryptoAlgo($algoNorm)) {
                                    Throw-PhpError 'ValueError' 'hash_pbkdf2(): Argument #1 ($algo) must be a valid cryptographic hashing algorithm'
                                }
                                $pwBytes = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'hash_pbkdf2' 2 'password').ToArray()
                                $saltBytes = (ConvertTo-PhpBuiltinBytes $callArgs[2] 'hash_pbkdf2' 3 'salt').ToArray()
                                $iters = ConvertTo-PhpBuiltinInteger $callArgs[3] 'hash_pbkdf2' 4 'iterations'
                                if ($iters -le 0) {
                                    Throw-PhpError 'ValueError' 'hash_pbkdf2(): Argument #4 ($iterations) must be greater than 0'
                                }
                                $reqLen = if ($callArgs.Count -ge 5) { ConvertTo-PhpBuiltinInteger $callArgs[4] 'hash_pbkdf2' 5 'length' } else { [long]0 }
                                if ($reqLen -lt 0) {
                                    Throw-PhpError 'ValueError' 'hash_pbkdf2(): Argument #5 ($length) must be greater than or equal to 0'
                                }
                                $binary = if ($callArgs.Count -ge 6) { ConvertTo-PhpBuiltinBoolean $callArgs[5] 'hash_pbkdf2' 6 'binary' } else { $false }
                                if ($callArgs.Count -ge 7) {
                                    [void](Assert-PhpBuiltinArrayArg $callArgs[6] 'hash_pbkdf2' 7 'options')
                                }
                                $digestLen = [AllPhp.HashRuntime.HashEngine]::GetDigestSize($algoNorm)
                                $effLen = if ($reqLen -eq 0) { if ($binary) { [long]$digestLen } else { [long]($digestLen * 2) } } else { $reqLen }
                                if ($effLen -gt [long][int]::MaxValue) {
                                    Throw-PhpError 'ValueError' 'hash_pbkdf2(): Argument #5 ($length) is too large'
                                }
                                Add-PhpMemoryAllocation $effLen
                                $resBytes = [AllPhp.HashRuntime.HashEngine]::ComputePbkdf2($algoNorm, $pwBytes, $saltBytes, [int]$iters, [int]$reqLen, $binary)
                                return [AllPhp.ByteValues.PhpBytes]::FromBytes($resBytes)
                            }
                            'hash_hkdf' {
                                Assert-PhpStringBuiltinArity 'hash_hkdf' $callArgs 2 5
                                $algoNorm = [AllPhp.HashRuntime.HashEngine]::NormalizeAlgo((Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'hash_hkdf' 1 'algo')))
                                if (-not [AllPhp.HashRuntime.HashEngine]::IsCryptoAlgo($algoNorm)) {
                                    Throw-PhpError 'ValueError' 'hash_hkdf(): Argument #1 ($algo) must be a valid cryptographic hashing algorithm'
                                }
                                $ikmBytes = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'hash_hkdf' 2 'key').ToArray()
                                if ($ikmBytes.Length -eq 0) {
                                    Throw-PhpError 'ValueError' 'hash_hkdf(): Argument #2 ($key) must not be empty'
                                }
                                $reqLen = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'hash_hkdf' 3 'length' } else { [long]0 }
                                if ($reqLen -lt 0) {
                                    Throw-PhpError 'ValueError' 'hash_hkdf(): Argument #3 ($length) must be greater than or equal to 0'
                                }
                                $maxHkdf = [long]([AllPhp.HashRuntime.HashEngine]::GetDigestSize($algoNorm) * 255)
                                if ($reqLen -gt $maxHkdf) {
                                    Throw-PhpError 'ValueError' ('hash_hkdf(): Argument #3 ($length) must be less than or equal to ' + $maxHkdf)
                                }
                                $infoBytes = if ($callArgs.Count -ge 4) { (ConvertTo-PhpBuiltinBytes $callArgs[3] 'hash_hkdf' 4 'info').ToArray() } else { [byte[]]@() }
                                $saltBytes = if ($callArgs.Count -ge 5) { (ConvertTo-PhpBuiltinBytes $callArgs[4] 'hash_hkdf' 5 'salt').ToArray() } else { [byte[]]@() }
                                $resBytes = [AllPhp.HashRuntime.HashEngine]::ComputeHkdf($algoNorm, $ikmBytes, [int]$reqLen, $infoBytes, $saltBytes)
                                return [AllPhp.ByteValues.PhpBytes]::FromBytes($resBytes)
                            }
                        }
                    } finally {
                        if ($null -ne $savedHashFrame) {
                            if ($state.CallStack.Count -gt $hashStackIdx) { $state.CallStack.RemoveAt($hashStackIdx) }
                            $state.ActiveBuiltinFrame = $savedHashFrame
                        }
                    }
                }
                'levenshtein' {
                    Assert-PhpStringBuiltinArity 'levenshtein' $callArgs 2 2
                    $b1 = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'levenshtein' 1 'string1').ToArray()
                    $b2 = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'levenshtein' 2 'string2').ToArray()
                    return [long][AllPhp.NativeEngine.RustBridge]::Levenshtein($b1, $b2, $phpAdapterDir)
                }
                'str_rot13' {
                    Assert-PhpStringBuiltinArity 'str_rot13' $callArgs 1 1
                    $arr = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'str_rot13' 1 'string').ToArray()
                    for ($i = 0; $i -lt $arr.Length; $i++) {
                        $b = $arr[$i]
                        if ($b -ge 65 -and $b -le 90) { $arr[$i] = [byte]((($b - 65 + 13) % 26) + 65) }
                        elseif ($b -ge 97 -and $b -le 122) { $arr[$i] = [byte]((($b - 97 + 13) % 26) + 97) }
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($arr)
                }
                'str_shuffle' {
                    Assert-PhpStringBuiltinArity 'str_shuffle' $callArgs 1 1
                    $arr = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'str_shuffle' 1 'string').ToArray()
                    if ($arr.Length -gt 1) {
                        if ($null -eq $state.Prng) { $state.Prng = [System.Random]::new() }
                        for ($i = $arr.Length - 1; $i -gt 0; $i--) {
                            $j = $state.Prng.Next($i + 1)
                            $tmp = $arr[$i]; $arr[$i] = $arr[$j]; $arr[$j] = $tmp
                        }
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($arr)
                }
                'ord' {
                    Assert-PhpStringBuiltinArity 'ord' $callArgs 1 1
                    $b = ConvertTo-PhpBuiltinBytes $callArgs[0] 'ord' 1 'character'
                    if ($b.Length -eq 0) {
                        Write-PhpDiagnostic 8192 'ord(): Providing an empty string is deprecated'
                        return [long]0
                    }
                    return [long]$b.GetByte(0)
                }
                'chr' {
                    Assert-PhpStringBuiltinArity 'chr' $callArgs 1 1
                    $code = ConvertTo-PhpBuiltinInteger $callArgs[0] 'chr' 1 'codepoint'
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes([byte[]]@([byte]($code -band 0xFF)))
                }
                'hex2bin' {
                    Assert-PhpStringBuiltinArity 'hex2bin' $callArgs 1 1
                    $hex = To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'hex2bin' 1 'string')
                    if (($hex.Length % 2) -ne 0 -or $hex -notmatch '^[0-9a-fA-F]*$') {
                        Write-PhpDiagnostic 2 'hex2bin(): Hexadecimal input string must have an even length'
                        return $false
                    }
                    $out = [byte[]]::new($hex.Length / 2)
                    for ($i = 0; $i -lt $out.Length; $i++) {
                        $out[$i] = [Convert]::ToByte($hex.Substring($i * 2, 2), 16)
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($out)
                }
                'ucfirst' {
                    Assert-PhpStringBuiltinArity 'ucfirst' $callArgs 1 1
                    $b = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'ucfirst' 1 'string').ToArray()
                    if ($b.Length -gt 0 -and $b[0] -ge 97 -and $b[0] -le 122) { $b[0] = [byte]($b[0] - 32) }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($b)
                }
                'lcfirst' {
                    Assert-PhpStringBuiltinArity 'lcfirst' $callArgs 1 1
                    $b = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'lcfirst' 1 'string').ToArray()
                    if ($b.Length -gt 0 -and $b[0] -ge 65 -and $b[0] -le 90) { $b[0] = [byte]($b[0] + 32) }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($b)
                }
                'ucwords' {
                    Assert-PhpStringBuiltinArity 'ucwords' $callArgs 1 2
                    $b = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'ucwords' 1 'string').ToArray()
                    $delims = if ($callArgs.Count -eq 2) { (ConvertTo-PhpBuiltinBytes $callArgs[1] 'ucwords' 2 'separators').ToArray() } else { [byte[]]@(32, 9, 10, 13, 11, 12) }
                    $atStart = $true
                    for ($i = 0; $i -lt $b.Length; $i++) {
                        if ($delims -contains $b[$i]) { $atStart = $true }
                        elseif ($atStart) {
                            if ($b[$i] -ge 97 -and $b[$i] -le 122) { $b[$i] = [byte]($b[$i] - 32) }
                            $atStart = $false
                        }
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($b)
                }
                'strrev' {
                    Assert-PhpStringBuiltinArity 'strrev' $callArgs 1 1
                    $b = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strrev' 1 'string').ToArray()
                    [Array]::Reverse($b)
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($b)
                }
                'nl2br' {
                    Assert-PhpStringBuiltinArity 'nl2br' $callArgs 1 2
                    $s = To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'nl2br' 1 'string')
                    $xhtml = if ($callArgs.Count -eq 2) { Is-Truthy $callArgs[1] } else { $true }
                    $tag = if ($xhtml) { '<br />' } else { '<br>' }
                    $res = [regex]::Replace($s, "(

|

|
|
)", ($tag + '$1'))
                    return (To-PhpBytes $res)
                }
                'ltrim' {
                    Assert-PhpStringBuiltinArity 'ltrim' $callArgs 1 2
                    $b = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'ltrim' 1 'string').ToArray()
                    $chars = if ($callArgs.Count -eq 2) { (ConvertTo-PhpBuiltinBytes $callArgs[1] 'ltrim' 2 'characters') } else { $null }
                    $mask = New-PhpTrimMask $chars ($callArgs.Count -eq 2)
                    $start = 0
                    while ($start -lt $b.Length -and $mask[$b[$start]]) { $start++ }
                    if ($start -ge $b.Length) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($b[$start..($b.Length - 1)])
                }
                { $_ -in @('rtrim','chop') } {
                    Assert-PhpStringBuiltinArity $_ $callArgs 1 2
                    $b = (ConvertTo-PhpBuiltinBytes $callArgs[0] $_ 1 'string').ToArray()
                    $chars = if ($callArgs.Count -eq 2) { (ConvertTo-PhpBuiltinBytes $callArgs[1] $_ 2 'characters') } else { $null }
                    $mask = New-PhpTrimMask $chars ($callArgs.Count -eq 2)
                    $end = $b.Length - 1
                    while ($end -ge 0 -and $mask[$b[$end]]) { $end-- }
                    if ($end -lt 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($b[0..$end])
                }
                'str_pad' {
                    Assert-PhpStringBuiltinArity 'str_pad' $callArgs 2 4
                    $inputBytes = ConvertTo-PhpBuiltinBytes $callArgs[0] 'str_pad' 1 'string'
                    $padLen = ConvertTo-PhpBuiltinInteger $callArgs[1] 'str_pad' 2 'length'
                    $padStr = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinBytes $callArgs[2] 'str_pad' 3 'pad_string' } else { To-PhpBytes ' ' }
                    if ($padStr.Length -eq 0) { Throw-PhpError 'ValueError' 'str_pad(): Argument #3 ($pad_string) must not be empty' }
                    $padType = if ($callArgs.Count -ge 4) { ConvertTo-PhpBuiltinInteger $callArgs[3] 'str_pad' 4 'pad_type' } else { [long]1 }
                    if ($padLen -le $inputBytes.Length) { return $inputBytes }
                    $needed = $padLen - $inputBytes.Length
                    $makePad = {
                        param([long]$len)
                        if ($len -le 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                        $reps = [long][Math]::Ceiling([double]$len / [double]$padStr.Length)
                        return $padStr.Repeat($reps).Slice(0, $len)
                    }
                    if ($padType -eq 0) {
                        return (& $makePad $needed).Concat($inputBytes)
                    } elseif ($padType -eq 2) {
                        $left = [long][Math]::Floor($needed / 2.0)
                        $right = $needed - $left
                        return (& $makePad $left).Concat($inputBytes).Concat((& $makePad $right))
                    } else {
                        return $inputBytes.Concat((& $makePad $needed))
                    }
                }
                'str_split' {
                    Assert-PhpStringBuiltinArity 'str_split' $callArgs 1 2
                    $bytes = ConvertTo-PhpBuiltinBytes $callArgs[0] 'str_split' 1 'string'
                    $len = if ($callArgs.Count -eq 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'str_split' 2 'length' } else { [long]1 }
                    if ($len -le 0) { Throw-PhpError 'ValueError' 'str_split(): Argument #2 ($length) must be greater than 0' }
                    $out = New-PhpArray
                    if ($bytes.Length -eq 0) {
                        Set-PhpArrayItem $out $null ([AllPhp.ByteValues.PhpBytes]::Empty) $true
                        return $out
                    }
                    for ($offset = [long]0; $offset -lt $bytes.Length; $offset += $len) {
                        $take = [Math]::Min($len, $bytes.Length - $offset)
                        Set-PhpArrayItem $out $null ($bytes.Slice($offset, $take)) $true
                    }
                    return $out
                }
                'stripos' {
                    Assert-PhpStringBuiltinArity 'stripos' $callArgs 2 3
                    $hay = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'stripos' 1 'haystack').LowerAscii()
                    $needle = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'stripos' 2 'needle').LowerAscii()
                    $offset = if ($callArgs.Count -eq 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'stripos' 3 'offset' } else { [long]0 }
                    if ($offset -lt 0) { $offset = $hay.Length + $offset }
                    $pos = Find-PhpBytes $hay $needle $offset
                    if ($pos -lt 0) { return $false }
                    return [long]$pos
                }
                'strtok' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ('strtok() expects between 1 and 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    if ($callArgs.Count -eq 2) {
                        $stHay = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strtok' 1 'string').ToArray()
                        $stTok = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'strtok' 2 'token').ToArray()
                        $state['StrtokBytes'] = $stHay
                        $state['StrtokPos'] = 0
                    } else {
                        if (-not $state.ContainsKey('StrtokBytes') -or $null -eq $state['StrtokBytes']) {
                            Write-PhpDiagnostic 2 'strtok(): Both arguments must be provided when starting'
                            return $false
                        }
                        $stHay = [byte[]]$state['StrtokBytes']
                        $stTok = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strtok' 1 'token').ToArray()
                    }
                    $stPos = if ($state.ContainsKey('StrtokPos')) { [int]$state['StrtokPos'] } else { 0 }
                    $stDelims = [System.Collections.Generic.HashSet[byte]]::new()
                    foreach ($tb in $stTok) { [void]$stDelims.Add($tb) }
                    while ($stPos -lt $stHay.Length -and $stDelims.Contains($stHay[$stPos])) {
                        $stPos++
                    }
                    if ($stPos -ge $stHay.Length) {
                        $state['StrtokPos'] = $stPos
                        return $false
                    }
                    $stStart = $stPos
                    while ($stPos -lt $stHay.Length -and -not $stDelims.Contains($stHay[$stPos])) {
                        $stPos++
                    }
                    $stLen = $stPos - $stStart
                    if ($stPos -lt $stHay.Length) { $stPos++ }
                    $state['StrtokPos'] = $stPos
                    $stSlice = [byte[]]::new($stLen)
                    if ($stLen -gt 0) { [Array]::Copy($stHay, $stStart, $stSlice, 0, $stLen) }
                    return ([AllPhp.ByteValues.PhpBytes]::FromBytes($stSlice))
                }
                'strrchr' {
                    Assert-PhpStringBuiltinArity 'strrchr' $callArgs 2 2
                    $hay = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strrchr' 1 'haystack').ToArray()
                    $needle = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'strrchr' 2 'needle').ToArray()
                    if ($needle.Length -eq 0) {
                        Write-PhpDiagnostic 8192 'strrchr(): Passing an empty needle ($needle) is deprecated'
                        $targetByte = [byte]0
                    } else {
                        $targetByte = $needle[0]
                    }
                    $pos = [Array]::LastIndexOf($hay, $targetByte)
                    if ($pos -lt 0) { return $false }
                    $takeLen = $hay.Length - $pos
                    $seg = [byte[]]::new($takeLen)
                    [Array]::Copy($hay, $pos, $seg, 0, $takeLen)
                    return ([AllPhp.ByteValues.PhpBytes]::FromBytes($seg))
                }
                'uniqid' {
                    Assert-PhpStringBuiltinArity 'uniqid' $callArgs 0 2
                    $prefix = if ($callArgs.Count -ge 1) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'uniqid' 1 'prefix') } else { '' }
                    $moreEntropy = if ($callArgs.Count -ge 2) { Is-Truthy $callArgs[1] } else { $false }
                    $epochTicks = [DateTimeOffset]::UtcNow.UtcTicks - [DateTimeOffset]::new(1970,1,1,0,0,0,[TimeSpan]::Zero).UtcTicks
                    $curUs = [long]($epochTicks / 10)
                    $lastUs = if ($state.ContainsKey('LastUniqidUs')) { [long]$state['LastUniqidUs'] } else { [long]0 }
                    if ($curUs -le $lastUs) { $curUs = $lastUs + 1 }
                    $state['LastUniqidUs'] = $curUs
                    $sec = [long][Math]::Floor($curUs / 1000000)
                    $usec = [long]($curUs % 1000000)
                    $idCore = $sec.ToString('x8') + ($usec % 0x100000).ToString('x5')
                    if ($moreEntropy) {
                        if ($null -eq $state.Prng) { $state.Prng = [System.Random]::new() }
                        $ent = ($state.Prng.NextDouble() * 10.0).ToString('0.00000000', [Globalization.CultureInfo]::InvariantCulture)
                        $idCore += $ent
                    }
                    return (To-PhpBytes ($prefix + $idCore))
                }
                'usleep' {
                    Assert-PhpStringBuiltinArity 'usleep' $callArgs 1 1
                    $us = ConvertTo-PhpBuiltinInteger $callArgs[0] 'usleep' 1 'microseconds'
                    if ($us -lt 0) {
                        Throw-PhpError 'ValueError' 'usleep(): Argument #1 ($microseconds) must be greater than or equal to 0'
                    }
                    if ($us -gt 0) {
                        $ms = [int][Math]::Max(1, [Math]::Ceiling($us / 1000.0))
                        [System.Threading.Thread]::Sleep($ms)
                    }
                    return $null
                }
                'strrpos' {
                    Assert-PhpStringBuiltinArity 'strrpos' $callArgs 2 3
                    $hay = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strrpos' 1 'haystack').ToArray()
                    $needle = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'strrpos' 2 'needle').ToArray()
                    $sHay = [Text.Encoding]::GetEncoding(28591).GetString($hay)
                    $sNeedle = [Text.Encoding]::GetEncoding(28591).GetString($needle)
                    $pos = $sHay.LastIndexOf($sNeedle, [StringComparison]::Ordinal)
                    if ($pos -lt 0) { return $false }
                    return [long]$pos
                }
                'strripos' {
                    Assert-PhpStringBuiltinArity 'strripos' $callArgs 2 3
                    $hay = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strripos' 1 'haystack').LowerAscii().ToArray()
                    $needle = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'strripos' 2 'needle').LowerAscii().ToArray()
                    $sHay = [Text.Encoding]::GetEncoding(28591).GetString($hay)
                    $sNeedle = [Text.Encoding]::GetEncoding(28591).GetString($needle)
                    $pos = $sHay.LastIndexOf($sNeedle, [StringComparison]::Ordinal)
                    if ($pos -lt 0) { return $false }
                    return [long]$pos
                }
                'str_ireplace' {
                    Assert-PhpStringBuiltinArity 'str_ireplace' $callArgs 3 3
                    $search = To-PhpText $callArgs[0]
                    $replace = To-PhpText $callArgs[1]
                    $subject = To-PhpText $callArgs[2]
                    $res = [regex]::Replace($subject, [regex]::Escape($search), $replace.Replace('$','$$'), [Text.RegularExpressions.RegexOptions]::IgnoreCase)
                    return (To-PhpBytes $res)
                }
                'substr_count' {
                    Assert-PhpStringBuiltinArity 'substr_count' $callArgs 2 4
                    $hay = ConvertTo-PhpBuiltinBytes $callArgs[0] 'substr_count' 1 'haystack'
                    $needle = ConvertTo-PhpBuiltinBytes $callArgs[1] 'substr_count' 2 'needle'
                    if ($needle.Length -eq 0) { Throw-PhpError 'ValueError' 'substr_count(): Argument #2 ($needle) must not be empty' }
                    $count = [long]0
                    $pos = [long]0
                    while ($pos -le $hay.Length - $needle.Length) {
                        $found = Find-PhpBytes $hay $needle $pos
                        if ($found -lt 0) { break }
                        $count++
                        $pos = $found + $needle.Length
                    }
                    return $count
                }
                'strcmp' {
                    Assert-PhpStringBuiltinArity 'strcmp' $callArgs 2 2
                    $b1 = ConvertTo-PhpBuiltinBytes $callArgs[0] 'strcmp' 1 'string1'
                    $b2 = ConvertTo-PhpBuiltinBytes $callArgs[1] 'strcmp' 2 'string2'
                    return [long]$b1.CompareBinary($b2)
                }
                'strcasecmp' {
                    Assert-PhpStringBuiltinArity 'strcasecmp' $callArgs 2 2
                    $a1 = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strcasecmp' 1 'string1').LowerAscii().ToArray()
                    $a2 = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'strcasecmp' 2 'string2').LowerAscii().ToArray()
                    $minLen = [Math]::Min($a1.Length, $a2.Length)
                    for ($ci = 0; $ci -lt $minLen; $ci++) {
                        if ($a1[$ci] -ne $a2[$ci]) { return ([long]$a1[$ci] - [long]$a2[$ci]) }
                    }
                    if ($a1.Length -lt $a2.Length) { return [long]-1 }
                    if ($a1.Length -gt $a2.Length) { return [long]1 }
                    return [long]0
                }
                'strncmp' {
                    Assert-PhpStringBuiltinArity 'strncmp' $callArgs 3 3
                    $len = ConvertTo-PhpBuiltinInteger $callArgs[2] 'strncmp' 3 'length'
                    if ($len -lt 0) {
                        Throw-PhpError 'ValueError' 'strncmp(): Argument #3 ($length) must be greater than or equal to 0'
                    }
                    $sliceLen = [int][Math]::Min($len, [long][int]::MaxValue)
                    $b1 = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strncmp' 1 'string1').Slice(0, $sliceLen)
                    $b2 = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'strncmp' 2 'string2').Slice(0, $sliceLen)
                    return [long]$b1.CompareBinary($b2)
                }
                'strncasecmp' {
                    Assert-PhpStringBuiltinArity 'strncasecmp' $callArgs 3 3
                    $len = ConvertTo-PhpBuiltinInteger $callArgs[2] 'strncasecmp' 3 'length'
                    if ($len -lt 0) {
                        Throw-PhpError 'ValueError' 'strncasecmp(): Argument #3 ($length) must be greater than or equal to 0'
                    }
                    $sliceLen = [int][Math]::Min($len, [long][int]::MaxValue)
                    $a1 = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strncasecmp' 1 'string1').Slice(0, $sliceLen).LowerAscii().ToArray()
                    $a2 = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'strncasecmp' 2 'string2').Slice(0, $sliceLen).LowerAscii().ToArray()
                    $minLen = [Math]::Min($a1.Length, $a2.Length)
                    for ($ci = 0; $ci -lt $minLen; $ci++) {
                        if ($a1[$ci] -ne $a2[$ci]) { return ([long]$a1[$ci] - [long]$a2[$ci]) }
                    }
                    if ($a1.Length -lt $a2.Length) { return [long]-1 }
                    if ($a1.Length -gt $a2.Length) { return [long]1 }
                    return [long]0
                }
                'urlencode' {
                    Assert-PhpStringBuiltinArity 'urlencode' $callArgs 1 1
                    $bytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'urlencode' 1 'string').ToArray()
                    $sb = [Text.StringBuilder]::new()
                    foreach ($b in $bytes) {
                        if ($b -eq 32) { [void]$sb.Append('+') }
                        elseif (($b -ge 48 -and $b -le 57) -or ($b -ge 65 -and $b -le 90) -or ($b -ge 97 -and $b -le 122) -or $b -in @(45, 95, 46)) {
                            [void]$sb.Append([char]$b)
                        } else {
                            [void]$sb.Append('%' + $b.ToString('X2'))
                        }
                    }
                    return (To-PhpBytes $sb.ToString())
                }
                'rawurlencode' {
                    Assert-PhpStringBuiltinArity 'rawurlencode' $callArgs 1 1
                    $bytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'rawurlencode' 1 'string').ToArray()
                    $sb = [Text.StringBuilder]::new()
                    foreach ($b in $bytes) {
                        if (($b -ge 48 -and $b -le 57) -or ($b -ge 65 -and $b -le 90) -or ($b -ge 97 -and $b -le 122) -or $b -in @(45, 95, 46, 126)) {
                            [void]$sb.Append([char]$b)
                        } else {
                            [void]$sb.Append('%' + $b.ToString('X2'))
                        }
                    }
                    return (To-PhpBytes $sb.ToString())
                }
                'urldecode' {
                    Assert-PhpStringBuiltinArity 'urldecode' $callArgs 1 1
                    $s = (To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'urldecode' 1 'string')).Replace('+', ' ')
                    return (To-PhpBytes ([Uri]::UnescapeDataString($s)))
                }
                'rawurldecode' {
                    Assert-PhpStringBuiltinArity 'rawurldecode' $callArgs 1 1
                    $s = To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'rawurldecode' 1 'string')
                    return (To-PhpBytes ([Uri]::UnescapeDataString($s)))
                }
                'parse_str' {
                    Assert-PhpStringBuiltinArity 'parse_str' $callArgs 2 2
                    $qRaw = if (Is-PhpRefCell $callArgs[0]) { $callArgs[0].Value } else { $callArgs[0] }
                    $qStr = To-PhpText (ConvertTo-PhpBuiltinBytes $qRaw 'parse_str' 1 'string')
                    $resArr = New-PhpArray
                    $psFiltCfg = Resolve-PhpDefaultFilterSettings
                    $psApplyDef = ($psFiltCfg.Name -cne 'unsafe_raw' -and $psFiltCfg.Name -cne 'raw')
                    if ($qStr.Length -gt 0) {
                        foreach ($pair in $qStr.Split([char]'&')) {
                            if ($pair.Length -eq 0) { continue }
                            $eqIdx = $pair.IndexOf('=')
                            $rawK = if ($eqIdx -ge 0) { $pair.Substring(0, $eqIdx) } else { $pair }
                            $rawV = if ($eqIdx -ge 0) { $pair.Substring($eqIdx + 1) } else { '' }
                            $decK = [Uri]::UnescapeDataString($rawK.Replace('+', ' ')).TrimStart([char]' ').Replace(' ', '_').Replace('.', '_')
                            $decV = To-PhpBytes ([Uri]::UnescapeDataString($rawV.Replace('+', ' ')))
                            if ($psApplyDef) {
                                $fv = Invoke-PhpFilterLeaf $decV $psFiltCfg.Id $psFiltCfg.Flags $null $false $null 'parse_str'
                                if ($fv -is [bool]) { $decV = To-PhpBytes $(if ($fv) { '1' } else { '' }) }
                                elseif ($null -eq $fv) { $decV = [AllPhp.ByteValues.PhpBytes]::Empty }
                                else { $decV = To-PhpBytes $fv }
                            }
                            if ($decK.Length -gt 0) {
                                Set-PhpArrayItem $resArr $decK $decV $false
                            }
                        }
                    }
                    if (Is-PhpRefCell $callArgs[1]) {
                        Set-PhpRefCellValue $callArgs[1] $resArr $true
                    }
                    return $null
                }
                { $_ -in @('htmlspecialchars','htmlentities') } {
                    $htmlFn = ConvertTo-PhpAsciiLower $name
                    Assert-PhpStringBuiltinArity $htmlFn $callArgs 1 4
                    $inBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] $htmlFn 1 'string').ToArray()
                    $flags = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] $htmlFn 2 'flags' } else { [long]11 }
                    $encArg = if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[2] $htmlFn 3 'encoding') } else { '' }
                    if ($encArg.Length -eq 0) {
                        $encArg = if ($state.Ini.ContainsKey('default_charset') -and -not [string]::IsNullOrEmpty([string]$state.Ini['default_charset'])) { [string]$state.Ini['default_charset'] } else { 'UTF-8' }
                    }
                    $doubleEncode = if ($callArgs.Count -ge 4) { Is-Truthy $callArgs[3] } else { $true }
                    $isLatin1 = ($encArg -imatch '^(cp1252|windows-1252|iso-8859-1|iso8859-1|latin1)$')
                    $s = if ($isLatin1) { [Text.Encoding]::GetEncoding(28591).GetString($inBytes) } else { [Text.Encoding]::UTF8.GetString($inBytes) }
                    if ($doubleEncode) {
                        $s = $s.Replace('&', '&amp;')
                    } else {
                        $s = [regex]::Replace($s, '&(?!(?:[A-Za-z][A-Za-z0-9]+|#[0-9]+|#[xX][0-9A-Fa-f]+);)', '&amp;')
                    }
                    $s = $s.Replace('<', '&lt;').Replace('>', '&gt;')
                    if (($flags -band 2) -ne 0) { $s = $s.Replace('"', '&quot;') }
                    if (($flags -band 1) -ne 0) { $s = $s.Replace("'", '&#039;') }
                    if ($htmlFn -ceq 'htmlentities') {
                        $entMap = @{
                            [char]0xA0='&nbsp;'; [char]0xA1='&iexcl;'; [char]0xA2='&cent;'; [char]0xA3='&pound;'; [char]0xA4='&curren;';
                            [char]0xA5='&yen;'; [char]0xA6='&brvbar;'; [char]0xA7='&sect;'; [char]0xA8='&uml;'; [char]0xA9='&copy;';
                            [char]0xAA='&ordf;'; [char]0xAB='&laquo;'; [char]0xAC='&not;'; [char]0xAD='&shy;'; [char]0xAE='&reg;';
                            [char]0xAF='&macr;'; [char]0xB0='&deg;'; [char]0xB1='&plusmn;'; [char]0xB2='&sup2;'; [char]0xB3='&sup3;';
                            [char]0xB4='&acute;'; [char]0xB5='&micro;'; [char]0xB6='&para;'; [char]0xB7='&middot;'; [char]0xB8='&cedil;';
                            [char]0xB9='&sup1;'; [char]0xBA='&ordm;'; [char]0xBB='&raquo;'; [char]0xBC='&frac14;'; [char]0xBD='&frac12;';
                            [char]0xBE='&frac34;'; [char]0xBF='&iquest;'; [char]0xC0='&Agrave;'; [char]0xC1='&Aacute;'; [char]0xC2='&Acirc;';
                            [char]0xC3='&Atilde;'; [char]0xC4='&Auml;'; [char]0xC5='&Aring;'; [char]0xC6='&AElig;'; [char]0xC7='&Ccedil;';
                            [char]0xC8='&Egrave;'; [char]0xC9='&Eacute;'; [char]0xCA='&Ecirc;'; [char]0xCB='&Euml;'; [char]0xCC='&Igrave;';
                            [char]0xCD='&Iacute;'; [char]0xCE='&Icirc;'; [char]0xCF='&Iuml;'; [char]0xD0='&ETH;'; [char]0xD1='&Ntilde;';
                            [char]0xD2='&Ograve;'; [char]0xD3='&Oacute;'; [char]0xD4='&Ocirc;'; [char]0xD5='&Otilde;'; [char]0xD6='&Ouml;';
                            [char]0xD7='&times;'; [char]0xD8='&Oslash;'; [char]0xD9='&Ugrave;'; [char]0xDA='&Uacute;'; [char]0xDB='&Ucirc;';
                            [char]0xDC='&Uuml;'; [char]0xDD='&Yacute;'; [char]0xDE='&THORN;'; [char]0xDF='&szlig;'; [char]0xE0='&agrave;';
                            [char]0xE1='&aacute;'; [char]0xE2='&acirc;'; [char]0xE3='&atilde;'; [char]0xE4='&auml;'; [char]0xE5='&aring;';
                            [char]0xE6='&aelig;'; [char]0xE7='&ccedil;'; [char]0xE8='&egrave;'; [char]0xE9='&eacute;'; [char]0xEA='&ecirc;';
                            [char]0xEB='&euml;'; [char]0xEC='&igrave;'; [char]0xED='&iacute;'; [char]0xEE='&icirc;'; [char]0xEF='&iuml;';
                            [char]0xF0='&eth;'; [char]0xF1='&ntilde;'; [char]0xF2='&ograve;'; [char]0xF3='&oacute;'; [char]0xF4='&ocirc;';
                            [char]0xF5='&otilde;'; [char]0xF6='&ouml;'; [char]0xF7='&divide;'; [char]0xF8='&oslash;'; [char]0xF9='&ugrave;';
                            [char]0xFA='&uacute;'; [char]0xFB='&ucirc;'; [char]0xFC='&uuml;'; [char]0xFD='&yacute;'; [char]0xFE='&thorn;';
                            [char]0xFF='&yuml;'; [char]0x20AC='&euro;'
                        }
                        $esb = [System.Text.StringBuilder]::new($s.Length)
                        foreach ($ch in $s.ToCharArray()) {
                            if ($entMap.ContainsKey($ch)) { [void]$esb.Append($entMap[$ch]) }
                            else { [void]$esb.Append($ch) }
                        }
                        $s = $esb.ToString()
                    }
                    if ($isLatin1) { return ([AllPhp.ByteValues.PhpBytes]::FromBytes([Text.Encoding]::GetEncoding(28591).GetBytes($s))) }
                    return (To-PhpBytes $s)
                }
                'html_entity_decode' {
                    Assert-PhpStringBuiltinArity 'html_entity_decode' $callArgs 1 3
                    $inBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'html_entity_decode' 1 'string').ToArray()
                    $flags = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'html_entity_decode' 2 'flags' } else { [long]11 }
                    $encArg = if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[2] 'html_entity_decode' 3 'encoding') } else { '' }
                    if ($encArg.Length -eq 0) {
                        $encArg = if ($state.Ini.ContainsKey('default_charset') -and -not [string]::IsNullOrEmpty([string]$state.Ini['default_charset'])) { [string]$state.Ini['default_charset'] } else { 'UTF-8' }
                    }
                    $isLatin1 = ($encArg -imatch '^(cp1252|windows-1252|iso-8859-1|iso8859-1|latin1)$')
                    $s = if ($isLatin1) { [Text.Encoding]::GetEncoding(28591).GetString($inBytes) } else { [Text.Encoding]::UTF8.GetString($inBytes) }
                    $dec = [System.Net.WebUtility]::HtmlDecode($s)
                    if ($isLatin1) { return ([AllPhp.ByteValues.PhpBytes]::FromBytes([Text.Encoding]::GetEncoding(28591).GetBytes($dec))) }
                    return (To-PhpBytes $dec)
                }
                'htmlspecialchars_decode' {
                    Assert-PhpStringBuiltinArity 'htmlspecialchars_decode' $callArgs 1 2
                    $s = To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'htmlspecialchars_decode' 1 'string')
                    $s = $s.Replace('&quot;', '"').Replace('&#039;', "'").Replace('&apos;', "'").Replace('&lt;', '<').Replace('&gt;', '>').Replace('&amp;', '&')
                    return (To-PhpBytes $s)
                }
                'strip_tags' {
                    Assert-PhpStringBuiltinArity 'strip_tags' $callArgs 1 2
                    $strVal = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strip_tags' 1 'string')
                    $allowedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                    if ($callArgs.Count -ge 2 -and $null -ne $callArgs[1]) {
                        $atArg = $callArgs[1]; if (Is-PhpRefCell $atArg) { $atArg = $atArg.Value }
                        if (Is-PhpArray $atArg) {
                            foreach ($ak in $atArg.Items.Keys) {
                                $tagTxt = (Get-PhpHostText (ConvertTo-PhpBuiltinBytes $atArg.Items[$ak] 'strip_tags' 2 'allowed_tags')).Trim()
                                $tagTxt = $tagTxt.Trim([char[]]@('<','>','/',' ',"`t"))
                                if ($tagTxt.Length -gt 0) { [void]$allowedSet.Add($tagTxt) }
                            }
                        } else {
                            $atStr = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $atArg 'strip_tags' 2 'allowed_tags')
                            foreach ($m in ([regex]::Matches($atStr, '<\s*([A-Za-z0-9:_-]+)[^>]*>'))) {
                                [void]$allowedSet.Add($m.Groups[1].Value)
                            }
                        }
                    }
                    $outSb = [System.Text.StringBuilder]::new($strVal.Length)
                    $si = 0; $slen = $strVal.Length
                    while ($si -lt $slen) {
                        $ch = $strVal[$si]
                        if ($ch -cne '<') {
                            [void]$outSb.Append($ch)
                            $si++; continue
                        }
                        if ($si + 1 -ge $slen) { break }
                        $nx = $strVal[$si + 1]
                        if ($nx -ceq '!' -and $si + 3 -lt $slen -and $strVal[$si + 2] -ceq '-' -and $strVal[$si + 3] -ceq '-') {
                            $endCom = $strVal.IndexOf('-->', $si + 4, [System.StringComparison]::Ordinal)
                            if ($endCom -lt 0) { break }
                            $si = $endCom + 3; continue
                        }
                        if ($nx -ceq '?') {
                            $endPi = $strVal.IndexOf('?>', $si + 2, [System.StringComparison]::Ordinal)
                            if ($endPi -lt 0) { break }
                            $si = $endPi + 2; continue
                        }
                        if (-not ($nx -ceq '/' -or $nx -ceq '!' -or [char]::IsLetter($nx))) {
                            [void]$outSb.Append($ch)
                            $si++; continue
                        }
                        $j = $si + 1
                        $qChar = [char]0
                        while ($j -lt $slen) {
                            $tc = $strVal[$j]
                            if ($qChar -ne [char]0) {
                                if ($tc -ceq $qChar) { $qChar = [char]0 }
                            } else {
                                if ($tc -ceq '"' -or $tc -ceq "'") { $qChar = $tc }
                                elseif ($tc -ceq '>') { break }
                            }
                            $j++
                        }
                        if ($j -ge $slen) { break }
                        $tagInner = $strVal.Substring($si + 1, $j - $si - 1)
                        if ($allowedSet.Count -gt 0 -and $tagInner -match '^\s*/?\s*([A-Za-z0-9:_-]+)(?:[\s/>]|$)') {
                            if ($allowedSet.Contains($Matches[1])) {
                                [void]$outSb.Append($strVal.Substring($si, $j - $si + 1))
                            }
                        }
                        $si = $j + 1
                    }
                    return (To-PhpBytes $outSb.ToString())
                }
                'base_convert' {
                    Assert-PhpStringBuiltinArity 'base_convert' $callArgs 3 3
                    $numStr = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'base_convert' 1 'num')
                    $fromBase = ConvertTo-PhpBuiltinInteger $callArgs[1] 'base_convert' 2 'from_base'
                    $toBase = ConvertTo-PhpBuiltinInteger $callArgs[2] 'base_convert' 3 'to_base'
                    if ($fromBase -lt 2 -or $fromBase -gt 36) {
                        Throw-PhpError 'ValueError' 'base_convert(): Argument #2 ($from_base) must be between 2 and 36'
                    }
                    if ($toBase -lt 2 -or $toBase -gt 36) {
                        Throw-PhpError 'ValueError' 'base_convert(): Argument #3 ($to_base) must be between 2 and 36'
                    }
                    $bigVal = [bigint]0
                    $biFrom = [bigint]$fromBase
                    $hadInvalid = $false
                    foreach ($ch in $numStr.ToCharArray()) {
                        $d = -1
                        if ($ch -ge '0' -and $ch -le '9') { $d = [int]$ch - 48 }
                        elseif ($ch -ge 'a' -and $ch -le 'z') { $d = [int]$ch - 87 }
                        elseif ($ch -ge 'A' -and $ch -le 'Z') { $d = [int]$ch - 55 }
                        if ($d -ge 0 -and $d -lt $fromBase) {
                            $bigVal = ($bigVal * $biFrom) + [bigint]$d
                        } else {
                            $hadInvalid = $true
                        }
                    }
                    if ($hadInvalid -and ($isCli -or $PhpDiagnostics)) {
                        Write-PhpDiagnostic 8192 'Invalid characters passed for attempted conversion, these have been ignored'
                    }
                    if ($bigVal -eq [bigint]0) { return (To-PhpBytes '0') }
                    $digits = '0123456789abcdefghijklmnopqrstuvwxyz'
                    $biTo = [bigint]$toBase
                    $chars = [System.Collections.Generic.List[char]]::new()
                    while ($bigVal -gt [bigint]0) {
                        [bigint]$rem = [bigint]0
                        $bigVal = [bigint]::DivRem($bigVal, $biTo, [ref]$rem)
                        [void]$chars.Add($digits[[int]$rem])
                    }
                    $chars.Reverse()
                    return (To-PhpBytes ([string]::new($chars.ToArray())))
                }
                'similar_text' {
                    if ($callArgs.Count -lt 2 -or $callArgs.Count -gt 3) {
                        Throw-PhpError 'ArgumentCountError' ('similar_text() expects between 2 and 3 arguments, ' + $callArgs.Count + ' given')
                    }
                    $b1 = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'similar_text' 1 'string1').ToArray()
                    $b2 = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'similar_text' 2 'string2').ToArray()
                    $simHelper = {
                        param([byte[]]$x, [int]$p1, [int]$l1, [byte[]]$y, [int]$p2, [int]$l2, $selfFn)
                        $maxL = 0; $pos1 = 0; $pos2 = 0
                        for ($i = 0; $i -lt $l1; $i++) {
                            if (($l1 - $i) -le $maxL) { break }
                            for ($j = 0; $j -lt $l2; $j++) {
                                if (($l2 - $j) -le $maxL) { break }
                                $l = 0
                                while (($i + $l) -lt $l1 -and ($j + $l) -lt $l2 -and $x[$p1 + $i + $l] -eq $y[$p2 + $j + $l]) { $l++ }
                                if ($l -gt $maxL) {
                                    $maxL = $l; $pos1 = $i; $pos2 = $j
                                }
                            }
                        }
                        if ($maxL -eq 0) { return [long]0 }
                        [long]$sum = [long]$maxL
                        if ($pos1 -gt 0 -and $pos2 -gt 0) {
                            $sum += (& $selfFn $x $p1 $pos1 $y $p2 $pos2 $selfFn)
                        }
                        if (($pos1 + $maxL) -lt $l1 -and ($pos2 + $maxL) -lt $l2) {
                            $sum += (& $selfFn $x ($p1 + $pos1 + $maxL) ($l1 - $pos1 - $maxL) $y ($p2 + $pos2 + $maxL) ($l2 - $pos2 - $maxL) $selfFn)
                        }
                        return $sum
                    }
                    [long]$simRes = if ($b1.Length -eq 0 -or $b2.Length -eq 0) { [long]0 } else { & $simHelper $b1 0 $b1.Length $b2 0 $b2.Length $simHelper }
                    if ($callArgs.Count -eq 3) {
                        $pctVal = if (($b1.Length + $b2.Length) -eq 0) { [double]0.0 } else { [double](($simRes * 200.0) / ($b1.Length + $b2.Length)) }
                        if (Is-PhpRefCell $callArgs[2]) {
                            Set-PhpRefCellValue $callArgs[2] $pctVal $false
                        } elseif ($isCli -or $PhpDiagnostics) {
                            Write-PhpDiagnostic 2 'similar_text(): Argument #3 ($percent) must be passed by reference, value given'
                        }
                    }
                    return $simRes
                }
                'number_format' {
                    Assert-PhpStringBuiltinArity 'number_format' $callArgs 1 4
                    $num = ConvertTo-PhpBuiltinFloat $callArgs[0] 'number_format' 1 'num'
                    $dec = if ($callArgs.Count -ge 2) { [int](ConvertTo-PhpBuiltinInteger $callArgs[1] 'number_format' 2 'decimals') } else { 0 }
                    $decSep = if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) { To-PhpText $callArgs[2] } else { '.' }
                    $thouSep = if ($callArgs.Count -ge 4 -and $null -ne $callArgs[3]) { To-PhpText $callArgs[3] } else { ',' }
                    $neg = $num -lt 0
                    $absVal = [Math]::Round([Math]::Abs($num), [Math]::Max(0, $dec), [MidpointRounding]::AwayFromZero)
                    $fmt = if ($dec -gt 0) { '0.' + ('0' * $dec) } else { '0' }
                    $rawStr = $absVal.ToString($fmt, [Globalization.CultureInfo]::InvariantCulture)
                    $parts = $rawStr -split '\.'
                    $intPart = $parts[0]
                    if ($thouSep.Length -gt 0 -and $intPart.Length -gt 3) {
                        $intPart = [regex]::Replace($intPart, '\B(?=(\d{3})+(?!\d))', $thouSep)
                    }
                    $final = if ($dec -gt 0 -and $parts.Length -gt 1) { $intPart + $decSep + $parts[1] } else { $intPart }
                    if ($neg -and $absVal -ne 0) { $final = '-' + $final }
                    return (To-PhpBytes $final)
                }
                'dechex' {
                    Assert-PhpStringBuiltinArity 'dechex' $callArgs 1 1
                    $num = ConvertTo-PhpBuiltinInteger $callArgs[0] 'dechex' 1 'num'
                    return (To-PhpBytes ([Convert]::ToString($num, 16)))
                }
                { $_ -in @('sprintf','printf','vsprintf','vprintf','fprintf') } {
                    $fnName = ConvertTo-PhpAsciiLower $name
                    $spLatin1 = [System.Text.Encoding]::GetEncoding(28591)
                    if ($fnName -ceq 'fprintf') {
                        if ($callArgs.Count -lt 2) {
                            Throw-PhpError 'ArgumentCountError' ('fprintf() expects at least 2 arguments, ' + $callArgs.Count + ' given')
                        }
                        $fpStream = $callArgs[0]; if (Is-PhpRefCell $fpStream) { $fpStream = $fpStream.Value }
                        if ($null -eq $fpStream -or -not ($fpStream -is [pscustomobject] -and (($fpStream.PSObject.Properties['IsPhpResource'] -and [bool]$fpStream.IsPhpResource) -or ($fpStream.PSObject.Properties['PhpType'] -and $fpStream.PhpType -ceq 'resource')))) {
                            Throw-PhpError 'TypeError' ('fprintf(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $fpStream) + ' given')
                        }
                        $fmt = $spLatin1.GetString((ConvertTo-PhpBuiltinBytes $callArgs[1] 'fprintf' 2 'format').ToArray())
                        $fmtArgs = if ($callArgs.Count -gt 2) { @($callArgs[2..($callArgs.Count - 1)]) } else { @() }
                    } else {
                        Assert-PhpStringBuiltinArity $fnName $callArgs 1 ([int]::MaxValue)
                        $fmt = $spLatin1.GetString((ConvertTo-PhpBuiltinBytes $callArgs[0] $fnName 1 'format').ToArray())
                        $fmtArgs = @()
                        if ($fnName -ceq 'vsprintf' -or $fnName -ceq 'vprintf') {
                            if ($callArgs.Count -lt 2) {
                                Throw-PhpError 'ArgumentCountError' ($fnName + '() expects exactly 2 arguments, ' + $callArgs.Count + ' given')
                            }
                            if (Is-PhpArray $callArgs[1]) {
                                $fmtArgs = @($callArgs[1].Items.Values)
                            } else {
                                Throw-PhpError 'TypeError' ($fnName + '(): Argument #2 ($values) must be of type array, ' + (Get-PhpBuiltinTypeName $callArgs[1]) + ' given')
                            }
                        } elseif ($callArgs.Count -gt 1) {
                            $fmtArgs = @($callArgs[1..($callArgs.Count - 1)])
                        }
                    }
                    $state['SprintfIndex'] = 0
                    $state['SprintfMaxReq'] = 0
                    $formatted = [regex]::Replace($fmt, '%(?:(\d+)\$)?([+\-0 #]*)(\d+)?(?:\.(\d+))?([%bcdeEfFgGosuxX])', {
                        param($m)
                        $spec = $m.Groups[5].Value
                        if ($spec -ceq '%') { return '%' }
                        if ($m.Groups[1].Success) {
                            [long]$argPosNum = 0
                            if (-not [long]::TryParse($m.Groups[1].Value, [ref]$argPosNum) -or $argPosNum -le 0 -or $argPosNum -ge 2147483647) {
                                Throw-PhpError 'ValueError' 'Argument number specifier must be greater than zero and less than 2147483647'
                            }
                            $idx = [int]($argPosNum - 1)
                        } else {
                            $curIdx = [int]$state['SprintfIndex']
                            $state['SprintfIndex'] = $curIdx + 1
                            $idx = $curIdx
                        }
                        if (($idx + 1) -gt [int]$state['SprintfMaxReq']) { $state['SprintfMaxReq'] = [int]($idx + 1) }
                        if ($idx -lt 0 -or $idx -ge $fmtArgs.Count) {
                            return ''
                        }
                        $val = $fmtArgs[$idx]
                        if (Is-PhpRefCell $val) { $val = $val.Value }
                        $flags = $m.Groups[2].Value
                        $width = if ($m.Groups[3].Success) { [int]$m.Groups[3].Value } else { 0 }
                        $prec = if ($m.Groups[4].Success) { [int]$m.Groups[4].Value } else { -1 }
                        $res = ''
                        switch -CaseSensitive ($spec) {
                            's' {
                                $res = $spLatin1.GetString((To-PhpBytes $val).ToArray())
                                if ($prec -ge 0 -and $res.Length -gt $prec) { $res = $res.Substring(0, $prec) }
                            }
                            { $_ -in @('d','u') } {
                                $iv = To-PhpInt $val
                                $res = $iv.ToString([Globalization.CultureInfo]::InvariantCulture)
                                if ($flags.Contains('+') -and $iv -ge 0) { $res = '+' + $res }
                            }
                            'b' { $res = [Convert]::ToString((To-PhpInt $val), 2) }
                            'o' { $res = [Convert]::ToString((To-PhpInt $val), 8) }
                            'x' { $res = (To-PhpInt $val).ToString('x', [Globalization.CultureInfo]::InvariantCulture) }
                            'X' { $res = (To-PhpInt $val).ToString('X', [Globalization.CultureInfo]::InvariantCulture) }
                            'c' { $res = [string][char]((To-PhpInt $val) -band 0xFF) }
                            { $_ -in @('f','F') } {
                                $fv = [double](To-Number $val)
                                if ([double]::IsPositiveInfinity($fv)) { $res = 'INF' }
                                elseif ([double]::IsNegativeInfinity($fv)) { $res = '-INF' }
                                elseif ([double]::IsNaN($fv)) { $res = 'NAN' }
                                else {
                                    $p = if ($prec -ge 0) { $prec } else { 6 }
                                    $res = $fv.ToString(('F' + $p), [Globalization.CultureInfo]::InvariantCulture)
                                    if ($spec -ceq 'f') {
                                        $locN = if ($state.ContainsKey('LocaleNumeric') -and -not [string]::IsNullOrEmpty([string]$state.LocaleNumeric)) { [string]$state.LocaleNumeric } elseif ($state.ContainsKey('Locale')) { [string]$state.Locale } else { 'C' }
                                        if ($locN -imatch '^(de|fr|es|it|pt|nl|ru|pl|sv|da|fi|no|cs|hu|tr|el|german|ge)') {
                                            $res = $res.Replace('.', ',')
                                        }
                                    }
                                }
                                if ($res -cne 'NAN' -and -not $res.StartsWith('-')) {
                                    if ($flags.Contains('+')) { $res = '+' + $res }
                                    elseif ($flags.Contains(' ')) { $res = ' ' + $res }
                                }
                            }
                            { $_ -in @('e','E') } {
                                $fv = [double](To-Number $val)
                                if ([double]::IsPositiveInfinity($fv)) { $res = 'INF' }
                                elseif ([double]::IsNegativeInfinity($fv)) { $res = '-INF' }
                                elseif ([double]::IsNaN($fv)) { $res = 'NAN' }
                                else {
                                    $p = if ($prec -ge 0) { $prec } else { 6 }
                                    $res = $fv.ToString(($spec + $p), [Globalization.CultureInfo]::InvariantCulture)
                                }
                                if ($res -cne 'NAN' -and -not $res.StartsWith('-')) {
                                    if ($flags.Contains('+')) { $res = '+' + $res }
                                    elseif ($flags.Contains(' ')) { $res = ' ' + $res }
                                }
                            }
                            { $_ -in @('g','G') } {
                                $fv = [double](To-Number $val)
                                if ([double]::IsPositiveInfinity($fv)) { $res = 'INF' }
                                elseif ([double]::IsNegativeInfinity($fv)) { $res = '-INF' }
                                elseif ([double]::IsNaN($fv)) { $res = 'NAN' }
                                else {
                                    $p = if ($prec -ge 0) { $prec } else { 6 }
                                    $res = $fv.ToString(($spec + $p), [Globalization.CultureInfo]::InvariantCulture)
                                }
                                if ($res -cne 'NAN' -and -not $res.StartsWith('-')) {
                                    if ($flags.Contains('+')) { $res = '+' + $res }
                                    elseif ($flags.Contains(' ')) { $res = ' ' + $res }
                                }
                            }
                            default { $res = $spLatin1.GetString((To-PhpBytes $val).ToArray()) }
                        }
                        if ($width -gt $res.Length) {
                            $padChar = if ($flags.Contains('0')) { '0' } else { ' ' }
                            if ($flags.Contains('-')) { $res = $res.PadRight($width, [char]$padChar) }
                            else { $res = $res.PadLeft($width, [char]$padChar) }
                        }
                        return $res
                    })
                    if ($fnName -cne 'vsprintf' -and $fnName -cne 'vprintf' -and [int]$state['SprintfMaxReq'] -gt $fmtArgs.Count) {
                        $baseArgs = if ($fnName -ceq 'fprintf') { 2 } else { 1 }
                        $reqTotal = [int]$state['SprintfMaxReq'] + $baseArgs
                        $givenTotal = $fmtArgs.Count + $baseArgs
                        Throw-PhpError 'ArgumentCountError' ($reqTotal.ToString() + ' arguments are required, ' + $givenTotal.ToString() + ' given')
                    }
                    $bytesOut = [AllPhp.ByteValues.PhpBytes]::FromBytes($spLatin1.GetBytes($formatted))
                    if ($fnName -ceq 'printf' -or $fnName -ceq 'vprintf') {
                        Write-PhpBytes $bytesOut
                        return [long]$bytesOut.Length
                    }
                    if ($fnName -ceq 'fprintf') {
                        $fpResId = if ($fpStream.PSObject.Properties['ResourceId']) { [long]$fpStream.ResourceId } else { [long]0 }
                        $fpSPath = if ($fpStream.PSObject.Properties['StreamPath']) { [string]$fpStream.StreamPath } else { '' }
                        if ($fpResId -eq 2 -or $fpSPath -ieq 'php://output' -or $fpSPath -ieq 'php://stdout') {
                            Write-PhpBytes $bytesOut $false
                            return [long]$bytesOut.Length
                        }
                        if ($fpResId -eq 3 -or $fpSPath -ieq 'php://stderr') {
                            Write-PhpBytes $bytesOut $true
                            return [long]$bytesOut.Length
                        }
                        if (-not [string]::IsNullOrEmpty($fpSPath) -and -not ($fpSPath -cmatch '^data:')) {
                            $fpCurPos = if ($fpStream.PSObject.Properties['StreamPos']) { [long]$fpStream.StreamPos } else { [long]0 }
                            $fpFs = [IO.File]::Open($fpSPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
                            try {
                                [void]$fpFs.Seek($fpCurPos, [IO.SeekOrigin]::Begin)
                                $fpRawW = $bytesOut.ToArray()
                                $fpFs.Write($fpRawW, 0, $fpRawW.Length)
                                $fpNewPos = $fpCurPos + $fpRawW.Length
                                if ($fpStream.PSObject.Properties['StreamPos']) { $fpStream.StreamPos = $fpNewPos }
                                else { $fpStream | Add-Member -NotePropertyName StreamPos -NotePropertyValue $fpNewPos -Force }
                                return [long]$fpRawW.Length
                            } finally {
                                $fpFs.Dispose()
                            }
                        }
                        return $false
                    }
                    return $bytesOut
                }
                'array_map' {
                    if ($callArgs.Count -lt 2) { Throw-PhpError 'ArgumentCountError' ('array_map() expects at least 2 arguments, ' + $callArgs.Count + ' given') }
                    $cb = $callArgs[0]
                    if (Is-PhpRefCell $cb) { $cb = $cb.Value }
                    if ($null -ne $cb) {
                        try { $cb = Assert-PhpValueCallable $cb 'array_map' }
                        catch {
                            if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                            $cbErr = Get-PhpThrown $_
                            if ($null -ne $cbErr -and $cbErr.Props.ContainsKey('message')) {
                                $mTxt = To-PhpText $cbErr.Props['message']
                                if ($mTxt -like '*must be a valid callback,*') {
                                    $cbErr.Props['message'] = To-PhpBytes ($mTxt.Replace('must be a valid callback,', 'must be a valid callback or null,'))
                                }
                            }
                            throw
                        }
                    }
                    $out = New-PhpArray
                    if ($callArgs.Count -eq 2) {
                        $arr = $callArgs[1]
                        if (-not (Is-PhpArray $arr)) { Throw-PhpError 'TypeError' 'array_map(): Argument #2 ($array) must be of type array' }
                        foreach ($k in @($arr.Items.Keys)) {
                            $v = $arr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                            $mapped = if ($null -eq $cb) { $v } else { Invoke-PhpValueCallable $cb @($v) 'array_map' $callPolicy }
                            if ($k.IsInteger) { Set-PhpArrayItem $out $k.IntegerValue $mapped $false }
                            else { Set-PhpArrayItem $out (Get-PhpKeyValue $k) $mapped $false }
                        }
                        return $out
                    }
                    $arrays = @($callArgs[1..($callArgs.Count - 1)])
                    $maxLen = 0
                    $valLists = [System.Collections.Generic.List[object]]::new()
                    foreach ($a in $arrays) {
                        if (-not (Is-PhpArray $a)) { Throw-PhpError 'TypeError' 'array_map(): Argument must be of type array' }
                        $vs = @($a.Items.Values)
                        if ($vs.Count -gt $maxLen) { $maxLen = $vs.Count }
                        [void]$valLists.Add($vs)
                    }
                    for ($i = 0; $i -lt $maxLen; $i++) {
                        $row = [System.Collections.Generic.List[object]]::new()
                        foreach ($vs in $valLists) {
                            $item = if ($i -lt $vs.Count) { $vs[$i] } else { $null }
                            if (Is-PhpRefCell $item) { $item = $item.Value }
                            [void]$row.Add($item)
                        }
                        if ($null -eq $cb) {
                            $subArr = New-PhpArray
                            foreach ($rItem in $row) { Set-PhpArrayItem $subArr $null $rItem $true }
                            Set-PhpArrayItem $out $null $subArr $true
                        } else {
                            $mapped = Invoke-PhpValueCallable $cb ($row.ToArray()) 'array_map' $callPolicy
                            Set-PhpArrayItem $out $null $mapped $true
                        }
                    }
                    return $out
                }
                'array_filter' {
                    Assert-PhpStringBuiltinArity 'array_filter' $callArgs 1 3
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_filter' 1 'array'
                    $cb = if ($callArgs.Count -ge 2) { $callArgs[1] } else { $null }
                    if (Is-PhpRefCell $cb) { $cb = $cb.Value }
                    if ($null -ne $cb) { [void](Assert-PhpValueCallable $cb 'array_filter') }
                    $mode = if ($callArgs.Count -eq 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'array_filter' 3 'mode' } else { [long]0 }
                    $out = New-PhpArray
                    foreach ($k in @($arr.Items.Keys)) {
                        $v = $arr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        $kv = Get-PhpKeyValue $k
                        $keep = $false
                        if ($null -eq $cb) {
                            $keep = Is-Truthy $v
                        } elseif ($mode -eq 2) {
                            $keep = Is-Truthy (Invoke-PhpValueCallable $cb @($kv) 'array_filter' $callPolicy)
                        } elseif ($mode -eq 1) {
                            $keep = Is-Truthy (Invoke-PhpValueCallable $cb @($v, $kv) 'array_filter' $callPolicy)
                        } else {
                            $keep = Is-Truthy (Invoke-PhpValueCallable $cb @($v) 'array_filter' $callPolicy)
                        }
                        if ($keep) {
                            Set-PhpArrayItem $out $kv $v $false
                        }
                    }
                    return $out
                }
                'array_reduce' {
                    Assert-PhpStringBuiltinArity 'array_reduce' $callArgs 2 3
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_reduce' 1 'array'
                    $cb = $callArgs[1]
                    if (Is-PhpRefCell $cb) { $cb = $cb.Value }
                    [void](Assert-PhpValueCallable $cb 'array_reduce')
                    $acc = if ($callArgs.Count -eq 3) { $callArgs[2] } else { $null }
                    foreach ($k in @($arr.Items.Keys)) {
                        $v = $arr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        $acc = Invoke-PhpValueCallable $cb @($acc, $v) 'array_reduce' $callPolicy
                    }
                    return $acc
                }
                'array_unique' {
                    $uPos = [System.Collections.Generic.List[object]]::new()
                    $uNamed = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    foreach ($ua in @($callArgs)) {
                        if ($null -ne $ua -and $ua.PSObject.Properties['PhpType'] -and $ua.PhpType -ceq 'named_argument') {
                            $uNamed[[string]$ua.Name] = $ua.Value
                        } else {
                            [void]$uPos.Add($ua)
                        }
                    }
                    if ($callArgs.Count -gt 2 -or ($uPos.Count -eq 0 -and -not $uNamed.ContainsKey('array'))) {
                        Assert-PhpStringBuiltinArity 'array_unique' $callArgs 1 2
                    }
                    $rawUArr = if ($uPos.Count -ge 1) { $uPos[0] } else { $uNamed['array'] }
                    $arr = Assert-PhpBuiltinArrayArg $rawUArr 'array_unique' 1 'array'
                    $uFlagsVal = if ($uPos.Count -ge 2) { $uPos[1] } elseif ($uNamed.ContainsKey('flags')) { $uNamed['flags'] } else { [long]2 }
                    $uFlags = ConvertTo-PhpBuiltinInteger $uFlagsVal 'array_unique' 2 'flags'
                    $out = New-PhpArray
                    if ($uFlags -eq 0) {
                        $seenVals = [System.Collections.Generic.List[object]]::new()
                        foreach ($k in @($arr.Items.Keys)) {
                            $v = $arr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                            $dup = $false
                            foreach ($sv in $seenVals) {
                                if (Php-Equal $sv $v $false) { $dup = $true; break }
                            }
                            if (-not $dup) {
                                [void]$seenVals.Add($v)
                                Set-PhpArrayItem $out (Get-PhpKeyValue $k) $v $false
                            }
                        }
                        return $out
                    }
                    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    foreach ($k in @($arr.Items.Keys)) {
                        $v = $arr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        $s = To-PhpText $v
                        if ($seen.Add($s)) {
                            Set-PhpArrayItem $out (Get-PhpKeyValue $k) $v $false
                        }
                    }
                    return $out
                }
                'array_search' {
                    Assert-PhpStringBuiltinArity 'array_search' $callArgs 2 3
                    $needle = $callArgs[0]
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[1] 'array_search' 2 'haystack'
                    $strict = if ($callArgs.Count -eq 3) { Is-Truthy $callArgs[2] } else { $false }
                    foreach ($k in @($arr.Items.Keys)) {
                        $v = $arr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        $match = if ($strict) { Is-StrictEqual $needle $v } else { (Compare-Values $needle $v) -eq 0 }
                        if ($match) { return (Get-PhpKeyValue $k) }
                    }
                    return $false
                }
                'array_combine' {
                    Assert-PhpStringBuiltinArity 'array_combine' $callArgs 2 2
                    $kSrcArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_combine' 1 'keys'
                    $vSrcArr = Assert-PhpBuiltinArrayArg $callArgs[1] 'array_combine' 2 'values'
                    $kArr = @($kSrcArr.Items.Values)
                    $vArr = @($vSrcArr.Items.Values)
                    if ($kArr.Count -ne $vArr.Count) {
                        Throw-PhpError 'ValueError' 'array_combine(): Argument #1 ($keys) and argument #2 ($values) must have the same number of elements'
                    }
                    $out = New-PhpArray
                    for ($i = 0; $i -lt $kArr.Count; $i++) {
                        $kv = $kArr[$i]; if (Is-PhpRefCell $kv) { $kv = $kv.Value }
                        $vv = $vArr[$i]; if (Is-PhpRefCell $vv) { $vv = $vv.Value }
                        if (-not ($kv -is [long]) -and -not (Is-PhpStringValue $kv)) { $kv = To-PhpBytes $kv }
                        Set-PhpArrayItem $out $kv $vv $false
                    }
                    return $out
                }
                'array_chunk' {
                    Assert-PhpStringBuiltinArity 'array_chunk' $callArgs 2 3
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_chunk' 1 'array'
                    $size = ConvertTo-PhpBuiltinInteger $callArgs[1] 'array_chunk' 2 'length'
                    if ($size -le 0) { Throw-PhpError 'ValueError' 'array_chunk(): Argument #2 ($length) must be greater than 0' }
                    $preserve = if ($callArgs.Count -eq 3) { Is-Truthy $callArgs[2] } else { $false }
                    $out = New-PhpArray
                    $chunk = $null
                    $count = 0
                    foreach ($k in @($arr.Items.Keys)) {
                        if ($count -eq 0) { $chunk = New-PhpArray }
                        $v = $arr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        if ($preserve) { Set-PhpArrayItem $chunk (Get-PhpKeyValue $k) $v $false }
                        else { Set-PhpArrayItem $chunk $null $v $true }
                        $count++
                        if ($count -eq $size) {
                            Set-PhpArrayItem $out $null $chunk $true
                            $count = 0
                        }
                    }
                    if ($count -gt 0) { Set-PhpArrayItem $out $null $chunk $true }
                    return $out
                }
                'array_column' {
                    Assert-PhpStringBuiltinArity 'array_column' $callArgs 2 3
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_column' 1 'array'
                    $colKey = $callArgs[1]; if (Is-PhpRefCell $colKey) { $colKey = $colKey.Value }
                    $idxKey = if ($callArgs.Count -eq 3) { $callArgs[2] } else { $null }
                    if (Is-PhpRefCell $idxKey) { $idxKey = $idxKey.Value }
                    $out = New-PhpArray
                    foreach ($k in @($arr.Items.Keys)) {
                        $row = $arr.Items[$k]; if (Is-PhpRefCell $row) { $row = $row.Value }
                        $hasVal = $false; $val = $null
                        if ($null -eq $colKey) { $hasVal = $true; $val = $row }
                        elseif (Is-PhpArray $row) {
                            $rk = To-PhpKey $colKey
                            if ($row.Items.Contains($rk)) { $hasVal = $true; $val = $row.Items[$rk]; if (Is-PhpRefCell $val) { $val = $val.Value } }
                        } elseif (Is-PhpObject $row) {
                            $pName = To-PhpText $colKey
                            if (Test-PhpObjectHasProp $row $pName) { $hasVal = $true; $val = $row.Props[$pName]; if (Is-PhpRefCell $val) { $val = $val.Value } }
                        }
                        if (-not $hasVal) { continue }
                        $targetKey = $null
                        if ($null -ne $idxKey) {
                            if (Is-PhpArray $row) {
                                $ik = To-PhpKey $idxKey
                                if ($row.Items.Contains($ik)) { $targetKey = $row.Items[$ik]; if (Is-PhpRefCell $targetKey) { $targetKey = $targetKey.Value } }
                            } elseif (Is-PhpObject $row) {
                                $ipName = To-PhpText $idxKey
                                if (Test-PhpObjectHasProp $row $ipName) { $targetKey = $row.Props[$ipName]; if (Is-PhpRefCell $targetKey) { $targetKey = $targetKey.Value } }
                            }
                        }
                        if ($null -eq $targetKey) { Set-PhpArrayItem $out $null $val $true }
                        else { Set-PhpArrayItem $out $targetKey $val $false }
                    }
                    return $out
                }
                'array_fill' {
                    Assert-PhpStringBuiltinArity 'array_fill' $callArgs 3 3
                    $start = ConvertTo-PhpBuiltinInteger $callArgs[0] 'array_fill' 1 'start_index'
                    $count = ConvertTo-PhpBuiltinInteger $callArgs[1] 'array_fill' 2 'count'
                    $val = $callArgs[2]
                    if ($count -lt 0) { Throw-PhpError 'ValueError' 'array_fill(): Argument #2 ($count) must be greater than or equal to 0' }
                    if ($count -gt 1073741824) {
                        Throw-PhpRuntimeFatalError ('Possible integer overflow in memory allocation (' + $count + ' * 32 + 32)')
                    }
                    $out = New-PhpArray
                    if ($count -gt 0) {
                        if ($state.MemoryLimitBytes -ge 0) {
                            $fillBytes = if ($count -gt ([long]::MaxValue / 32)) { [long]::MaxValue } else { [long]($count * 32) }
                            Add-PhpMemoryAllocation $fillBytes
                        }
                        $ownedVal = Copy-PhpValue $val
                        if ($count -ge 1024) {
                            if (Is-PhpArray $ownedVal) { $ownedVal.ReferenceBackingShared = $true }
                            $out.TraversalStorage = $null
                            $out.NextIndex = [AllPhp.ByteValues.PhpKey]::FillArrayIntRange($out.Items, $start, $count, $ownedVal)
                        } else {
                            $storage = $out.TraversalStorage
                            $isArrayVal = (Is-PhpArray $ownedVal)
                            for ($i = [long]0; $i -lt $count; $i++) {
                                $kInt = if ($i -eq 0) { $start } else { $nx = [long]$out.NextIndex; if ($nx -eq [long]::MinValue) { [long]0 } else { $nx } }
                                $kObj = [AllPhp.ByteValues.PhpKey]::FromInteger($kInt)
                                $out.Items[$kObj] = if ($isArrayVal) { Copy-PhpValue $ownedVal } else { $ownedVal }
                                $entry = [pscustomobject]@{Identity=[object]::new();Key=$kObj;Live=$true}
                                [void]$storage.Entries.Add($entry)
                                $storage.Live[$kObj] = $entry
                                if ($kInt -ge $out.NextIndex) {
                                    $out.NextIndex = if ($kInt -eq [long]::MaxValue) { [long]::MaxValue } else { [long]($kInt + 1) }
                                }
                            }
                        }
                    }
                    return $out
                }
                'array_fill_keys' {
                    Assert-PhpStringBuiltinArity 'array_fill_keys' $callArgs 2 2
                    $fkArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_fill_keys' 1 'keys'
                    $out = New-PhpArray
                    foreach ($k in @($fkArr.Items.Keys)) {
                        $kv = $fkArr.Items[$k]; if (Is-PhpRefCell $kv) { $kv = $kv.Value }
                        if (-not ($kv -is [long]) -and -not (Is-PhpStringValue $kv)) { $kv = To-PhpBytes $kv }
                        Set-PhpArrayItem $out $kv $callArgs[1] $false
                    }
                    return $out
                }
                'array_flip' {
                    Assert-PhpStringBuiltinArity 'array_flip' $callArgs 1 1
                    $flpArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_flip' 1 'array'
                    $out = New-PhpArray
                    foreach ($k in @($flpArr.Items.Keys)) {
                        $v = $flpArr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        if (-not ($v -is [long]) -and -not (Is-PhpStringValue $v)) {
                            Write-PhpDiagnostic 2 'array_flip(): Can only flip string and integer values, entry skipped'
                            continue
                        }
                        Set-PhpArrayItem $out $v (Get-PhpKeyValue $k) $false
                    }
                    return $out
                }
                'array_diff' {
                    if ($callArgs.Count -lt 1) {
                        if ($isCli -or $PhpDiagnostics) {
                            Throw-PhpError 'ArgumentCountError' 'array_diff() expects at least 1 argument, 0 given'
                        }
                        throw 'ALL PHP: array_diff() requires arrays'
                    }
                    for ($ai = 0; $ai -lt $callArgs.Count; $ai++) {
                        if (-not (Is-PhpArray $callArgs[$ai])) {
                            if ($isCli -or $PhpDiagnostics) {
                                $pn = if ($ai -eq 0) { 'array' } else { 'arrays' }
                                Throw-PhpBuiltinStrictTypeError $callArgs[$ai] 'array_diff' ($ai + 1) $pn 'array'
                            }
                            throw 'ALL PHP: array_diff() requires arrays'
                        }
                    }
                    $base = $callArgs[0]
                    $others = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    for ($i = 1; $i -lt $callArgs.Count; $i++) {
                        foreach ($v in $callArgs[$i].Items.Values) {
                            $uv = if (Is-PhpRefCell $v) { $v.Value } else { $v }
                            [void]$others.Add((To-PhpText $uv))
                        }
                    }
                    $out = New-PhpArray
                    foreach ($k in @($base.Items.Keys)) {
                        $v = $base.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        if (-not $others.Contains((To-PhpText $v))) {
                            Set-PhpArrayItem $out (Get-PhpKeyValue $k) $v $false
                        }
                    }
                    return $out
                }
                'array_diff_key' {
                    Assert-PhpStringBuiltinArity 'array_diff_key' $callArgs 1 ([int]::MaxValue)
                    for ($ai = 0; $ai -lt $callArgs.Count; $ai++) {
                        [void](Assert-PhpBuiltinArrayArg $callArgs[$ai] 'array_diff_key' ($ai + 1) $(if ($ai -eq 0) { 'array' } else { 'arrays' }))
                    }
                    $base = $callArgs[0]
                    $out = New-PhpArray
                    foreach ($k in @($base.Items.Keys)) {
                        $present = $false
                        for ($i = 1; $i -lt $callArgs.Count; $i++) {
                            if ($callArgs[$i].Items.Contains($k)) { $present = $true; break }
                        }
                        if (-not $present) {
                            Set-PhpArrayItem $out (Get-PhpKeyValue $k) $base.Items[$k] $false
                        }
                    }
                    return $out
                }
                'array_intersect' {
                    Assert-PhpStringBuiltinArity 'array_intersect' $callArgs 1 ([int]::MaxValue)
                    for ($ai = 0; $ai -lt $callArgs.Count; $ai++) {
                        [void](Assert-PhpBuiltinArrayArg $callArgs[$ai] 'array_intersect' ($ai + 1) $(if ($ai -eq 0) { 'array' } else { 'arrays' }))
                    }
                    $base = $callArgs[0]
                    $out = New-PhpArray
                    foreach ($k in @($base.Items.Keys)) {
                        $v = $base.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        $sv = To-PhpText $v
                        $allHave = $true
                        for ($i = 1; $i -lt $callArgs.Count; $i++) {
                            $found = $false
                            foreach ($ov in $callArgs[$i].Items.Values) {
                                $uov = if (Is-PhpRefCell $ov) { $ov.Value } else { $ov }
                                if ((To-PhpText $uov) -ceq $sv) { $found = $true; break }
                            }
                            if (-not $found) { $allHave = $false; break }
                        }
                        if ($allHave) { Set-PhpArrayItem $out (Get-PhpKeyValue $k) $v $false }
                    }
                    return $out
                }
                'array_intersect_key' {
                    Assert-PhpStringBuiltinArity 'array_intersect_key' $callArgs 1 ([int]::MaxValue)
                    for ($ai = 0; $ai -lt $callArgs.Count; $ai++) {
                        [void](Assert-PhpBuiltinArrayArg $callArgs[$ai] 'array_intersect_key' ($ai + 1) $(if ($ai -eq 0) { 'array' } else { 'arrays' }))
                    }
                    $base = $callArgs[0]
                    $out = New-PhpArray
                    foreach ($k in @($base.Items.Keys)) {
                        $allHave = $true
                        for ($i = 1; $i -lt $callArgs.Count; $i++) {
                            if (-not $callArgs[$i].Items.Contains($k)) { $allHave = $false; break }
                        }
                        if ($allHave) { Set-PhpArrayItem $out (Get-PhpKeyValue $k) $base.Items[$k] $false }
                    }
                    return $out
                }
                'array_pad' {
                    Assert-PhpStringBuiltinArity 'array_pad' $callArgs 3 3
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_pad' 1 'array'
                    $size = ConvertTo-PhpBuiltinInteger $callArgs[1] 'array_pad' 2 'length'
                    $padVal = $callArgs[2]
                    $absSizeD = if ($size -eq [long]::MinValue) { [decimal]([long]::MaxValue) + 1 } elseif ($size -lt 0) { [decimal](-$size) } else { [decimal]$size }
                    $padNeedD = $absSizeD - [decimal]$arr.Items.Count
                    if ($padNeedD -gt 0 -and $state.MemoryLimitBytes -ge 0) {
                        $padAllocEst = if ($padNeedD -gt [decimal]([long]::MaxValue / 32)) { [long]::MaxValue } else { [long]($padNeedD * 32) }
                        Add-PhpMemoryAllocation $padAllocEst
                    }
                    $absSize = if ($absSizeD -gt [decimal][long]::MaxValue) { [long]::MaxValue } else { [long]$absSizeD }
                    $out = New-PhpArray
                    if ($size -lt 0 -and $absSize -gt $arr.Items.Count) {
                        $padCount = $absSize - $arr.Items.Count
                        for ($i = 0; $i -lt $padCount; $i++) { Set-PhpArrayItem $out $null $padVal $true }
                    }
                    foreach ($k in @($arr.Items.Keys)) {
                        $v = $arr.Items[$k]
                        if ($k.IsInteger) { Set-PhpArrayItem $out $null $v $true }
                        else { Set-PhpArrayItem $out (Get-PhpKeyValue $k) $v $false }
                    }
                    if ($size -gt 0 -and $absSize -gt $arr.Items.Count) {
                        $padCount = $absSize - $arr.Items.Count
                        for ($i = 0; $i -lt $padCount; $i++) { Set-PhpArrayItem $out $null $padVal $true }
                    }
                    return $out
                }
                'array_product' {
                    Assert-PhpStringBuiltinArity 'array_product' $callArgs 1 1
                    $prArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_product' 1 'array'
                    $prod = [long]1
                    foreach ($v in $prArr.Items.Values) {
                        $prod = Php-Mul $prod (To-Number $v)
                    }
                    return $prod
                }
                'array_replace' {
                    Assert-PhpStringBuiltinArity 'array_replace' $callArgs 1 ([int]::MaxValue)
                    $out = New-PhpArray
                    for ($ai = 0; $ai -lt $callArgs.Count; $ai++) {
                        $arr = Assert-PhpBuiltinArrayArg $callArgs[$ai] 'array_replace' ($ai + 1) $(if ($ai -eq 0) { 'array' } else { 'replacements' })
                        foreach ($k in @($arr.Items.Keys)) {
                            Set-PhpArrayItem $out (Get-PhpKeyValue $k) $arr.Items[$k] $false
                        }
                    }
                    return $out
                }
                'array_is_list' {
                    Assert-PhpStringBuiltinArity 'array_is_list' $callArgs 1 1
                    $ilArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_is_list' 1 'array'
                    $idx = [long]0
                    foreach ($k in $ilArr.Items.Keys) {
                        if (-not $k.IsInteger -or $k.IntegerValue -ne $idx) { return $false }
                        $idx++
                    }
                    return $true
                }
                'array_find' {
                    Assert-PhpStringBuiltinArity 'array_find' $callArgs 2 2
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_find' 1 'array'
                    $cb = $callArgs[1]; [void](Assert-PhpValueCallable $cb 'array_find')
                    foreach ($k in @($arr.Items.Keys)) {
                        $v = $arr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        if (Is-Truthy (Invoke-PhpValueCallable $cb @($v, (Get-PhpKeyValue $k)) 'array_find' $callPolicy)) {
                            return $v
                        }
                    }
                    return $null
                }
                'array_find_key' {
                    Assert-PhpStringBuiltinArity 'array_find_key' $callArgs 2 2
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_find_key' 1 'array'
                    $cb = $callArgs[1]; [void](Assert-PhpValueCallable $cb 'array_find_key')
                    foreach ($k in @($arr.Items.Keys)) {
                        $v = $arr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        $kv = Get-PhpKeyValue $k
                        if (Is-Truthy (Invoke-PhpValueCallable $cb @($v, $kv) 'array_find_key' $callPolicy)) {
                            return $kv
                        }
                    }
                    return $null
                }
                'array_any' {
                    Assert-PhpStringBuiltinArity 'array_any' $callArgs 2 2
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_any' 1 'array'
                    $cb = $callArgs[1]; [void](Assert-PhpValueCallable $cb 'array_any')
                    foreach ($k in @($arr.Items.Keys)) {
                        $v = $arr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        if (Is-Truthy (Invoke-PhpValueCallable $cb @($v, (Get-PhpKeyValue $k)) 'array_any' $callPolicy)) {
                            return $true
                        }
                    }
                    return $false
                }
                'array_all' {
                    Assert-PhpStringBuiltinArity 'array_all' $callArgs 2 2
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_all' 1 'array'
                    $cb = $callArgs[1]; [void](Assert-PhpValueCallable $cb 'array_all')
                    foreach ($k in @($arr.Items.Keys)) {
                        $v = $arr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        if (-not (Is-Truthy (Invoke-PhpValueCallable $cb @($v, (Get-PhpKeyValue $k)) 'array_all' $callPolicy))) {
                            return $false
                        }
                    }
                    return $true
                }
                'array_count_values' {
                    Assert-PhpStringBuiltinArity 'array_count_values' $callArgs 1 1
                    $acvArr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_count_values' 1 'array'
                    $out = New-PhpArray
                    foreach ($v in $acvArr.Items.Values) {
                        $uv = if (Is-PhpRefCell $v) { $v.Value } else { $v }
                        $k = To-PhpKey $uv
                        if ($out.Items.Contains($k)) {
                            $out.Items[$k] = [long]$out.Items[$k] + 1
                        } else {
                            Set-PhpArrayItem $out $uv ([long]1) $false
                        }
                    }
                    return $out
                }
                'array_change_key_case' {
                    Assert-PhpStringBuiltinArity 'array_change_key_case' $callArgs 1 2
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_change_key_case' 1 'array'
                    $caseMode = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'array_change_key_case' 2 'case' } else { [long]0 }
                    $out = New-PhpArray
                    foreach ($k in @($arr.Items.Keys)) {
                        if ($k.IsInteger) {
                            Set-PhpArrayItem $out $k.IntegerValue $arr.Items[$k] $false
                        } else {
                            $b = if ($caseMode -eq 1) { $k.BytesValue.UpperAscii() } else { $k.BytesValue.LowerAscii() }
                            Set-PhpArrayItem $out $b $arr.Items[$k] $false
                        }
                    }
                    return $out
                }
                'range' {
                    Assert-PhpStringBuiltinArity 'range' $callArgs 2 3
                    $start = $callArgs[0]; if (Is-PhpRefCell $start) { $start = $start.Value }
                    $end = $callArgs[1]; if (Is-PhpRefCell $end) { $end = $end.Value }
                    $step = if ($callArgs.Count -eq 3) { To-Number $callArgs[2] } else { [long]1 }
                    if ($step -eq 0) { Throw-PhpError 'ValueError' 'range(): Argument #3 ($step) must not be 0' }
                    $out = New-PhpArray
                    if ((Is-PhpStringValue $start) -and (Is-PhpStringValue $end) -and (To-PhpBytes $start).Length -eq 1 -and (To-PhpBytes $end).Length -eq 1) {
                        $bStart = [int](To-PhpBytes $start).GetByte(0)
                        $bEnd = [int](To-PhpBytes $end).GetByte(0)
                        $iStep = [int][Math]::Abs((To-PhpInt $step))
                        if ($bStart -le $bEnd) {
                            for ($c = $bStart; $c -le $bEnd; $c += $iStep) {
                                Set-PhpArrayItem $out $null ([AllPhp.ByteValues.PhpBytes]::FromBytes([byte[]]@([byte]$c))) $true
                            }
                        } else {
                            for ($c = $bStart; $c -ge $bEnd; $c -= $iStep) {
                                Set-PhpArrayItem $out $null ([AllPhp.ByteValues.PhpBytes]::FromBytes([byte[]]@([byte]$c))) $true
                            }
                        }
                        return $out
                    }
                    $nStart = To-Number $start
                    $nEnd = To-Number $end
                    $isFloat = ($nStart -is [double] -or $nEnd -is [double] -or $step -is [double])
                    $absStep = [Math]::Abs([double]$step)
                    $estRangeD = 0.0
                    $estRngBytes = [long]0
                    if ($absStep -gt 0) {
                        $estRangeD = [Math]::Floor([Math]::Abs([double]$nEnd - [double]$nStart) / $absStep) + 1.0
                        if ($estRangeD -gt 1024.0) {
                            $estRngBytes = if ($estRangeD -ge ([double][long]::MaxValue / 32.0)) { [long]::MaxValue } else { [long]($estRangeD * 32.0) }
                            Add-PhpMemoryAllocation $estRngBytes
                            $out | Add-Member -NotePropertyName AllocatedMemoryBytes -NotePropertyValue $estRngBytes -Force
                        }
                    }
                    if (-not $isFloat -and $estRangeD -gt 4096.0 -and [long]$absStep -gt 0) {
                        $out.NextIndex = [AllPhp.ByteValues.PhpKey]::FillIntRange($out.Items, [long]$nStart, [long]$nEnd, [long]$absStep)
                        return $out
                    }
                    if ($nStart -le $nEnd) {
                        for ($cur = [double]$nStart; $cur -le [double]$nEnd + 1e-12; $cur += $absStep) {
                            $item = if ($isFloat) { [double]$cur } else { [long][Math]::Round($cur) }
                            Set-PhpArrayItem $out $null $item $true
                        }
                    } else {
                        for ($cur = [double]$nStart; $cur -ge [double]$nEnd - 1e-12; $cur -= $absStep) {
                            $item = if ($isFloat) { [double]$cur } else { [long][Math]::Round($cur) }
                            Set-PhpArrayItem $out $null $item $true
                        }
                    }
                    return $out
                }
                { $_ -in @('sort','rsort','asort','arsort','ksort','krsort','usort','uasort','uksort') } {
                    $sortFn = ConvertTo-PhpAsciiLower $name
                    if ($sortFn.StartsWith('u')) { Assert-PhpStringBuiltinArity $sortFn $callArgs 2 2 }
                    else { Assert-PhpStringBuiltinArity $sortFn $callArgs 1 2 }
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] $sortFn 1 'array'
                    Separate-PhpReferenceBacking $arr
                    $preSortCount = $arr.Items.Count
                    $preSortKeys = @($arr.Items.Keys)
                    $preSortVals = @($arr.Items.Values)
                    $entries = [System.Collections.Generic.List[object]]::new()
                    foreach ($k in $preSortKeys) {
                        $rawItem = $arr.Items[$k]
                        $v = if (Is-PhpRefCell $rawItem) { $rawItem.Value } else { $rawItem }
                        [void]$entries.Add([pscustomobject]@{ Key = $k; KeyVal = (Get-PhpKeyValue $k); Val = $v; Raw = $rawItem })
                    }
                    $cb = if ($sortFn.StartsWith('u')) { $callArgs[1] } else { $null }
                    if ($sortFn.StartsWith('u')) { [void](Assert-PhpValueCallable $cb $sortFn) }
                    if (-not $state.ContainsKey('ActiveSortBackings') -or $null -eq $state['ActiveSortBackings']) {
                        $state['ActiveSortBackings'] = [System.Collections.Generic.List[object]]::new()
                    }
                    $sortBackingList = $state['ActiveSortBackings']
                    [void]$sortBackingList.Add($arr.ReferenceBacking)
                    try {
                        $n = $entries.Count
                        for ($i = 1; $i -lt $n; $i++) {
                            $curr = $entries[$i]
                            $j = $i - 1
                            while ($j -ge 0) {
                                $prev = $entries[$j]
                                $cmp = 0
                                if ($sortFn -in @('usort','uasort')) {
                                    $cmp = To-PhpInt (Invoke-PhpValueCallable $cb @($prev.Val, $curr.Val) $sortFn $callPolicy)
                                } elseif ($sortFn -ceq 'uksort') {
                                    $cmp = To-PhpInt (Invoke-PhpValueCallable $cb @($prev.KeyVal, $curr.KeyVal) $sortFn $callPolicy)
                                } elseif ($sortFn -in @('ksort','krsort')) {
                                    $cmp = Compare-Values $prev.KeyVal $curr.KeyVal
                                    if ($sortFn -ceq 'krsort') { $cmp = -$cmp }
                                } else {
                                    $cmp = Compare-Values $prev.Val $curr.Val
                                    if ($sortFn -in @('rsort','arsort')) { $cmp = -$cmp }
                                }
                                if ($cmp -gt 0) {
                                    $entries[$j + 1] = $entries[$j]
                                    $j--
                                } else {
                                    break
                                }
                            }
                            $entries[$j + 1] = $curr
                        }
                    } finally {
                        if ($sortBackingList.Count -gt 0) { $sortBackingList.RemoveAt($sortBackingList.Count - 1) }
                    }
                    $arrMutated = ($arr.Items.Count -ne $preSortCount)
                    if (-not $arrMutated -and $preSortCount -gt 0) {
                        $curKeysCheck = @($arr.Items.Keys)
                        for ($ki = 0; $ki -lt $preSortCount; $ki++) {
                            if (-not $curKeysCheck[$ki].Equals($preSortKeys[$ki])) { $arrMutated = $true; break }
                            $oldV = $preSortVals[$ki]
                            $newV = $arr.Items[$curKeysCheck[$ki]]
                            if (-not [object]::ReferenceEquals($oldV, $newV)) {
                                if ($null -eq $oldV -or $null -eq $newV) {
                                    if (-not ($null -eq $oldV -and $null -eq $newV)) { $arrMutated = $true; break }
                                } elseif (($oldV -is [ValueType]) -and ($newV -is [ValueType]) -and $oldV.GetType() -eq $newV.GetType()) {
                                    if (-not $oldV.Equals($newV)) { $arrMutated = $true; break }
                                } else {
                                    $arrMutated = $true; break
                                }
                            }
                        }
                    }
                    if ($arrMutated) { return $true }
                    $preserveKeys = ($sortFn -in @('asort','arsort','ksort','krsort','uasort','uksort'))
                    $replacement = New-PhpArray
                    $repNextIdx = [long]0
                    foreach ($e in $entries) {
                        $rk = if ($preserveKeys) { $e.Key } else { $kTmp = [AllPhp.ByteValues.PhpKey]::FromInteger($repNextIdx); $repNextIdx++; $kTmp }
                        if ($preserveKeys -and $rk.IsInteger) { Update-PhpNextIndex $replacement ([long]$rk.IntegerValue) }
                        $replacement.Items[$rk] = $e.Raw
                        if (Is-PhpRefCell $e.Raw) { $replacement.ReferenceCellsKnownAbsent = $false }
                        Add-PhpTraversalEntry $replacement $rk
                    }
                    if (-not $preserveKeys) { $replacement.NextIndex = $repNextIdx }
                    $arr.Items = $replacement.Items
                    $arr.NextIndex = $replacement.NextIndex
                    $arr.TraversalStorage.Entries = $replacement.TraversalStorage.Entries
                    $arr.TraversalStorage.Live = $replacement.TraversalStorage.Live
                    $arr.ReferenceCellsKnownAbsent = $replacement.ReferenceCellsKnownAbsent
                    return $true
                }
                'array_multisort' {
                    if ($callArgs.Count -lt 1 -or -not (Is-PhpArray $callArgs[0])) {
                        Throw-PhpError 'TypeError' ('array_multisort(): Argument #1 ($array) must be an array or a sort flag')
                    }
                    $arr = $callArgs[0]
                    $sortDir = [long]4
                    $sortFlag = [long]0
                    $companionArrays = [System.Collections.Generic.List[object]]::new()
                    for ($mi = 1; $mi -lt $callArgs.Count; $mi++) {
                        $flagArg = $callArgs[$mi]; if (Is-PhpRefCell $flagArg) { $flagArg = $flagArg.Value }
                        if ($flagArg -is [long]) {
                            if ($companionArrays.Count -eq 0) {
                                if ($flagArg -in @(3, 4)) { $sortDir = $flagArg }
                                else { $sortFlag = $flagArg }
                            }
                        } elseif (Is-PhpArray $flagArg) {
                            [void]$companionArrays.Add($flagArg)
                        }
                    }
                    $savedMsBuiltin = $state.ActiveBuiltinFrame
                    if ($null -ne $savedMsBuiltin) { [void]$state.CallStack.Add($savedMsBuiltin); $state.ActiveBuiltinFrame = $null }
                    try {
                        Separate-PhpReferenceBacking $arr
                        $entries = [System.Collections.Generic.List[object]]::new()
                        $origPos = 0
                        foreach ($k in @($arr.Items.Keys)) {
                            $v = $arr.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                            $cmpVal = if (($sortFlag -band 7) -eq 2) { To-PhpBytes $v } elseif (($sortFlag -band 7) -eq 1) { To-Number $v } else { $v }
                            [void]$entries.Add([pscustomobject]@{ OrigIdx = $origPos; Key = $k; KeyVal = (Get-PhpKeyValue $k); Val = $v; CmpVal = $cmpVal })
                            $origPos++
                        }
                        for ($i = 1; $i -lt $entries.Count; $i++) {
                            $curr = $entries[$i]; $j = $i - 1
                            while ($j -ge 0) {
                                $prev = $entries[$j]
                                $cmp = if (($sortFlag -band 7) -eq 2) { $prev.CmpVal.CompareBinary($curr.CmpVal) } else { Compare-Values $prev.CmpVal $curr.CmpVal }
                                if ($sortDir -eq 3) { $cmp = -$cmp }
                                if ($cmp -gt 0) { $entries[$j + 1] = $entries[$j]; $j-- } else { break }
                            }
                            $entries[$j + 1] = $curr
                        }
                        $replacement = New-PhpArray
                        foreach ($e in $entries) {
                            if ($e.Key.IsInteger) { Set-PhpArrayItem $replacement $null $e.Val $true }
                            else { Set-PhpArrayItem $replacement $e.KeyVal $e.Val $false }
                        }
                        $arr.Items = $replacement.Items
                        $arr.NextIndex = $replacement.NextIndex
                        $arr.TraversalStorage = $replacement.TraversalStorage
                        foreach ($compArr in $companionArrays) {
                            if ($compArr.Items.Count -ne $entries.Count) {
                                Throw-PhpError 'ValueError' 'array_multisort(): Array sizes are inconsistent'
                            }
                            Separate-PhpReferenceBacking $compArr
                            $compSnap = [System.Collections.Generic.List[object]]::new()
                            foreach ($ck in @($compArr.Items.Keys)) {
                                $cv = $compArr.Items[$ck]; if (Is-PhpRefCell $cv) { $cv = $cv.Value }
                                [void]$compSnap.Add([pscustomobject]@{ Key = $ck; KeyVal = (Get-PhpKeyValue $ck); Val = $cv })
                            }
                            $compRepl = New-PhpArray
                            foreach ($e in $entries) {
                                $ce = $compSnap[$e.OrigIdx]
                                if ($ce.Key.IsInteger) { Set-PhpArrayItem $compRepl $null $ce.Val $true }
                                else { Set-PhpArrayItem $compRepl $ce.KeyVal $ce.Val $false }
                            }
                            $compArr.Items = $compRepl.Items
                            $compArr.NextIndex = $compRepl.NextIndex
                            $compArr.TraversalStorage = $compRepl.TraversalStorage
                        }
                        return $true
                    } finally {
                        if ($null -ne $savedMsBuiltin) {
                            if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                            $state.ActiveBuiltinFrame = $savedMsBuiltin
                        }
                    }
                }
                'array_splice' {
                    Assert-PhpStringBuiltinArity 'array_splice' $callArgs 2 4
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'array_splice' 1 'array'
                    if ($state.MemoryLimitBytes -ge 0 -and $arr.Items.Count -gt 4096) {
                        Add-PhpMemoryAllocation ([long]$arr.Items.Count * 32)
                    }
                    Separate-PhpReferenceBacking $arr
                    $keys = @($arr.Items.Keys)
                    $count = $keys.Count
                    $offset = [int](ConvertTo-PhpBuiltinInteger $callArgs[1] 'array_splice' 2 'offset')
                    if ($offset -lt 0) { $offset = [Math]::Max(0, $count + $offset) }
                    if ($offset -gt $count) { $offset = $count }
                    $len = $count - $offset
                    if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) {
                        $rawLen = [int](ConvertTo-PhpBuiltinInteger $callArgs[2] 'array_splice' 3 'length')
                        if ($rawLen -lt 0) { $len = [Math]::Max(0, ($count + $rawLen) - $offset) }
                        else { $len = [Math]::Min($len, $rawLen) }
                    }
                    $repItems = @()
                    if ($callArgs.Count -ge 4) {
                        $repVal = $callArgs[3]
                        if (Is-PhpRefCell $repVal) { $repVal = $repVal.Value }
                        if (Is-PhpArray $repVal) { $repItems = @($repVal.Items.Values) }
                        elseif (Is-PhpObject $repVal) {
                            $repArr = Convert-PhpCast $repVal 'array'
                            $repItems = @($repArr.Items.Values)
                        }
                        else { $repItems = @($repVal) }
                    }
                    $removed = New-PhpArray
                    $kept = New-PhpArray
                    for ($i = 0; $i -lt $offset; $i++) {
                        $k = $keys[$i]; $v = $arr.Items[$k]
                        if ($k.IsInteger) { Set-PhpArrayItem $kept $null $v $true }
                        else { Set-PhpArrayItem $kept (Get-PhpKeyValue $k) $v $false }
                    }
                    for ($i = $offset; $i -lt ($offset + $len); $i++) {
                        $k = $keys[$i]; $v = $arr.Items[$k]
                        if ($k.IsInteger) { Set-PhpArrayItem $removed $null $v $true }
                        else { Set-PhpArrayItem $removed (Get-PhpKeyValue $k) $v $false }
                    }
                    foreach ($rv in $repItems) { Set-PhpArrayItem $kept $null $rv $true }
                    for ($i = $offset + $len; $i -lt $count; $i++) {
                        $k = $keys[$i]; $v = $arr.Items[$k]
                        if ($k.IsInteger) { Set-PhpArrayItem $kept $null $v $true }
                        else { Set-PhpArrayItem $kept (Get-PhpKeyValue $k) $v $false }
                    }
                    $oldStorage = $arr.TraversalStorage
                    $repCount = $repItems.Count
                    foreach ($cursor in $state.ForeachIterators) {
                        foreach ($binding in (@($cursor.Primary) + @($cursor.Copies.ToArray()))) {
                            if (-not [object]::ReferenceEquals($binding.Storage, $oldStorage)) { continue }
                            $liveNextPos = 0
                            $lim = [Math]::Min($binding.Position, $oldStorage.Entries.Count)
                            for ($ei = 0; $ei -lt $lim; $ei++) {
                                if ($oldStorage.Entries[$ei].Live) { $liveNextPos++ }
                            }
                            if ($liveNextPos -le $offset) {
                                $binding.Position = $liveNextPos
                            } elseif ($liveNextPos -ge ($offset + $len)) {
                                $binding.Position = ($liveNextPos - $len) + $repCount
                            } else {
                                $binding.Position = $offset + $repCount
                            }
                        }
                    }
                    $arr.Items = $kept.Items
                    $arr.NextIndex = $kept.NextIndex
                    $arr.TraversalStorage.Entries = $kept.TraversalStorage.Entries
                    $arr.TraversalStorage.Live = $kept.TraversalStorage.Live
                    $arr.ReferenceCellsKnownAbsent = $kept.ReferenceCellsKnownAbsent
                    return $removed
                }
                'compact' {
                    $out = New-PhpArray
                    $collectCompact = $null
                    $collectCompact = {
                        param($item)
                        if (Is-PhpRefCell $item) { $item = $item.Value }
                        if (Is-PhpArray $item) {
                            foreach ($av in @($item.Items.Values)) {
                                & $collectCompact $av
                            }
                            return
                        }
                        if (-not (Is-PhpStringValue $item)) { return }
                        $varName = To-PhpText $item
                        $slot = Get-PhpVariableSlot $varName
                        if ($slot.Store.ContainsKey($slot.Key)) {
                            Set-PhpArrayItem $out $varName (Get-PhpVariableValue $varName) $false
                        } else {
                            Write-PhpDiagnostic 2 ('compact(): Undefined variable $' + $varName)
                        }
                    }
                    foreach ($arg in $callArgs) {
                        & $collectCompact $arg
                    }
                    return $out
                }
                'extract' {
                    Assert-PhpStringBuiltinArity 'extract' $callArgs 1 3
                    $arr = Assert-PhpBuiltinArrayArg $callArgs[0] 'extract' 1 'array'
                    $extracted = [long]0
                    foreach ($k in @($arr.Items.Keys)) {
                        if ($k.IsInteger) { continue }
                        $varName = Get-PhpKeyHostText $k
                        if ($varName -cmatch '^[A-Za-z_-￿][A-Za-z_0-9-￿]*$') {
                            if ($varName -ceq 'this') {
                                Throw-PhpError 'Error' 'Cannot re-assign $this' 'ALL PHP: Cannot re-assign $this'
                            }
                            Set-PhpVariableValue $varName $arr.Items[$k]
                            $extracted++
                        }
                    }
                    return $extracted
                }
                'iterator_to_array' {
                    Assert-PhpStringBuiltinArity 'iterator_to_array' $callArgs 1 2
                    $iter = $callArgs[0]
                    $preserve = if ($callArgs.Count -eq 2) { Is-Truthy $callArgs[1] } else { $true }
                    if (Is-PhpArray $iter) {
                        if ($preserve) { return (Copy-PhpValue $iter) }
                        $out = New-PhpArray
                        foreach ($v in $iter.Items.Values) { Set-PhpArrayItem $out $null $v $true }
                        return $out
                    }
                    if (Is-PhpObject $iter) {
                        Ensure-PhpPrelude
                        $objIter = $iter
                        while ($state.PreludeLoaded -and (Test-PhpInstanceOf $objIter.Class 'IteratorAggregate') -and -not (Test-PhpInstanceOf $objIter.Class 'Iterator')) {
                            $objIter = Invoke-PhpMethod $objIter 'getIterator' @()
                        }
                        $out = New-PhpArray
                        if ($objIter.PSObject.Properties['GeneratorState'] -and $null -ne $objIter.GeneratorState) {
                            $savedI2aBuiltin = $state.ActiveBuiltinFrame
                            $state.ActiveBuiltinFrame = $null
                            $i2aFrame = [pscustomobject]@{ Name='iterator_to_array'; Line=$state.Line; SourcePath=$state.ScriptName; Args=@($callArgs) }
                            [void]$state.CallStack.Add($i2aFrame)
                            try {
                                $gsI2a = $objIter.GeneratorState
                                if ([bool]$gsI2a.Running) { Throw-PhpError 'Error' 'Cannot resume an already running generator' }
                                if (-not $gsI2a.Started) {
                                    Invoke-PhpGeneratorAction $objIter 'prime'
                                } elseif ([bool]$gsI2a.HasAdvanced -or $gsI2a.TargetStep -gt 0 -or [bool]$gsI2a.Finished) {
                                    Throw-PhpError 'Exception' 'Cannot rewind a generator that was already run'
                                }
                                while ($true) {
                                    $effI2a = Get-PhpGeneratorEffectiveState $objIter
                                    if (-not [bool]$effI2a.Valid) { break }
                                    $curVal = Copy-PhpValue $effI2a.Value
                                    if ($preserve) {
                                        $curKey = $effI2a.Key
                                        Set-PhpArrayItem $out $curKey $curVal $false
                                    } else {
                                        Set-PhpArrayItem $out $null $curVal $true
                                    }
                                    Invoke-PhpGeneratorAction $objIter 'next'
                                }
                            } finally {
                                if ($state.CallStack.Count -gt 0 -and [object]::ReferenceEquals($state.CallStack[$state.CallStack.Count - 1], $i2aFrame)) {
                                    $state.CallStack.RemoveAt($state.CallStack.Count - 1)
                                }
                                $state.ActiveBuiltinFrame = $savedI2aBuiltin
                            }
                            return $out
                        }
                        [void](Invoke-PhpMethod $objIter 'rewind' @())
                        while (Is-Truthy (Invoke-PhpMethod $objIter 'valid' @())) {
                            $curVal = Invoke-PhpMethod $objIter 'current' @()
                            if ($preserve) {
                                $curKey = Invoke-PhpMethod $objIter 'key' @()
                                Set-PhpArrayItem $out $curKey $curVal $false
                            } else {
                                Set-PhpArrayItem $out $null $curVal $true
                            }
                            [void](Invoke-PhpMethod $objIter 'next' @())
                        }
                        return $out
                    }
                    Throw-PhpError 'TypeError' 'iterator_to_array(): Argument #1 ($iterator) must be of type Traversable|array'
                }
                'iterator_count' {
                    Assert-PhpStringBuiltinArity 'iterator_count' $callArgs 1 1
                    $iter = $callArgs[0]
                    if (Is-PhpArray $iter) { return [long]$iter.Items.Count }
                    if (Is-PhpObject $iter) {
                        Ensure-PhpPrelude
                        $objIter = $iter
                        while ($state.PreludeLoaded -and (Test-PhpInstanceOf $objIter.Class 'IteratorAggregate') -and -not (Test-PhpInstanceOf $objIter.Class 'Iterator')) {
                            $objIter = Invoke-PhpMethod $objIter 'getIterator' @()
                        }
                        $cnt = [long]0
                        [void](Invoke-PhpMethod $objIter 'rewind' @())
                        while (Is-Truthy (Invoke-PhpMethod $objIter 'valid' @())) {
                            $cnt++
                            [void](Invoke-PhpMethod $objIter 'next' @())
                        }
                        return $cnt
                    }
                    Throw-PhpError 'TypeError' 'iterator_count(): Argument #1 ($iterator) must be of type Traversable|array'
                }
                'preg_quote' {
                    Assert-PhpStringBuiltinArity 'preg_quote' $callArgs 1 2
                    [byte[]]$strBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'preg_quote' 1 'str').ToArray()
                    [byte[]]$delimBytes = [byte[]]@()
                    if ($callArgs.Count -ge 2) {
                        $dArg = $callArgs[1]; if (Is-PhpRefCell $dArg) { $dArg = $dArg.Value }
                        if ($null -ne $dArg) {
                            [byte[]]$delimBytes = (ConvertTo-PhpBuiltinBytes $dArg 'preg_quote' 2 'delimiter').ToArray()
                        }
                    }
                    [byte[]]$quoted = [AllPhp.PcreRuntime.PhpPcreOps]::Quote($strBytes, $delimBytes)
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($quoted)
                }
                'preg_last_error' {
                    Assert-PhpStringBuiltinArity 'preg_last_error' $callArgs 0 0
                    if ($state.ContainsKey('PregLastError')) { return [long]$state['PregLastError'] }
                    return [long]0
                }
                'preg_last_error_msg' {
                    Assert-PhpStringBuiltinArity 'preg_last_error_msg' $callArgs 0 0
                    $errCode = if ($state.ContainsKey('PregLastError')) { [long]$state['PregLastError'] } else { [long]0 }
                    return (To-PhpBytes ([AllPhp.PcreRuntime.PhpPcreOps]::GetErrorMessage($errCode)))
                }
                { $_ -in @('preg_match','preg_match_all','preg_replace','preg_filter','preg_replace_callback','preg_replace_callback_array','preg_split','preg_grep') } {
                    $pFn = ConvertTo-PhpAsciiLower $name

                    $buildSingleMatchArray = {
                        param($entries, [long]$flags)
                        $mArr = New-PhpArray
                        if ($null -eq $entries -or $entries.Count -eq 0) { return $mArr }
                        $isOffCap = (($flags -band [long]256) -ne 0)
                        $isUnmatchedNull = (($flags -band [long]512) -ne 0)
                        $namedSeen = @{}
                        for ($ei = 0; $ei -lt $entries.Count; $ei++) {
                            $ce = $entries[$ei]
                            if ($ce.IsMatched) {
                                $valObj = [AllPhp.ByteValues.PhpBytes]::FromBytes($ce.ValueBytes)
                                $entryVal = if ($isOffCap) {
                                    $pair = New-PhpArray
                                    Set-PhpArrayItem $pair $null $valObj $true
                                    Set-PhpArrayItem $pair $null ([long]$ce.ByteOffset) $true
                                    $pair
                                } else {
                                    $valObj
                                }
                            } else {
                                $emptyVal = if ($isUnmatchedNull) { $null } else { [AllPhp.ByteValues.PhpBytes]::Empty }
                                $entryVal = if ($isOffCap) {
                                    $pair = New-PhpArray
                                    Set-PhpArrayItem $pair $null $emptyVal $true
                                    Set-PhpArrayItem $pair $null ([long]-1) $true
                                    $pair
                                } else {
                                    $emptyVal
                                }
                            }
                            if ($ce.PcreNumber -eq 0) {
                                Set-PhpArrayItem $mArr ([long]0) $entryVal $false
                            } else {
                                if (-not [string]::IsNullOrEmpty($ce.PhpName)) {
                                    if ((-not $namedSeen.ContainsKey($ce.PhpName)) -or $ce.IsMatched) {
                                        Set-PhpArrayItem $mArr $ce.PhpName (Copy-PhpValue $entryVal) $false
                                        $namedSeen[$ce.PhpName] = $true
                                    }
                                }
                                Set-PhpArrayItem $mArr ([long]$ce.PcreNumber) $entryVal $false
                            }
                        }
                        return $mArr
                    }

                    $getMemBudget = {
                        $lim = if ($state.ContainsKey('MemoryLimitBytes')) { [long]$state['MemoryLimitBytes'] } else { [long]-1 }
                        $cur = if ($state.ContainsKey('MemoryBytes')) { [long]$state['MemoryBytes'] } else { [long]0 }
                        return @($lim, $cur)
                    }

                    $toPcreArrayOrStringBytes = {
                        param($val, [string]$fnName, [int]$argNum, [string]$paramName)
                        $v = if (Is-PhpRefCell $val) { $val.Value } else { $val }
                        if (Is-PhpObject $v) {
                            $clsName = [string]$v.Class
                            if (-not ($state.Classes.ContainsKey($clsName) -and $state.Classes[$clsName].Methods.ContainsKey('__tostring'))) {
                                Throw-PhpError 'TypeError' ($fnName + '(): Argument #' + $argNum + ' ($' + $paramName + ') must be of type array|string, ' + (Get-PhpBuiltinTypeName $v) + ' given')
                            }
                        }
                        return (ConvertTo-PhpBuiltinBytes $v $fnName $argNum $paramName).ToArray()
                    }

                    if ($pFn -ceq 'preg_match' -or $pFn -ceq 'preg_match_all') {
                        Assert-PhpStringBuiltinArity $pFn $callArgs 2 5
                        [byte[]]$patBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] $pFn 1 'pattern').ToArray()
                        $subjPhpBytes = ConvertTo-PhpBuiltinBytes $callArgs[1] $pFn 2 'subject'
                        if ($state.ContainsKey('PcreLastSubjObj') -and [object]::ReferenceEquals($subjPhpBytes, $state['PcreLastSubjObj'])) {
                            [byte[]]$subjBytes = $state['PcreLastSubjBytes']
                        } else {
                            [byte[]]$subjBytes = $subjPhpBytes.ToArray()
                            $state['PcreLastSubjObj'] = $subjPhpBytes
                            $state['PcreLastSubjBytes'] = $subjBytes
                        }
                        $hasMatchesRef = ($callArgs.Count -ge 3 -and (Is-PhpRefCell $callArgs[2]))
                        $flags = if ($callArgs.Count -ge 4) { ConvertTo-PhpBuiltinInteger $callArgs[3] $pFn 4 'flags' } else { [long]0 }
                        $offset = if ($callArgs.Count -ge 5) { ConvertTo-PhpBuiltinInteger $callArgs[4] $pFn 5 'offset' } else { [long]0 }

                        if ($offset -eq [long]::MinValue) {
                            Throw-PhpError 'ValueError' ($pFn + '(): Argument #5 ($offset) must be greater than -9223372036854775808')
                        }
                        [int]$offsetInt = if ($offset -lt [long][int]::MinValue) {
                            [int]::MinValue + 1
                        } elseif ($offset -gt [long]$subjBytes.Length) {
                            [int]::MaxValue
                        } else {
                            [int]$offset
                        }

                        # Compile pattern before mutating $matches or validating flags (PHP/PCRE behavior)
                        $compPre = [AllPhp.PcreRuntime.PhpPcreOps]::Compile($patBytes)
                        if ($null -ne $compPre.WarningMessage) {
                            $state['PregLastError'] = [long]$compPre.ErrorCode
                            Write-PhpDiagnostic 2 ($pFn + '(): ' + $compPre.WarningMessage)
                            return $false
                        }

                        if ($pFn -ceq 'preg_match') {
                            if (($flags -band (-bnot ([long]256 -bor [long]512))) -ne 0) {
                                Throw-PhpError 'ValueError' 'preg_match(): Argument #4 ($flags) must be a PREG_* constant'
                            }
                            if ($hasMatchesRef) { $callArgs[2].Value = New-PhpArray }
                            $memInfoOne = & $getMemBudget
                            $pRes = [AllPhp.PcreRuntime.PhpPcreOps]::MatchSingleWithBudget($patBytes, $subjBytes, $subjPhpBytes, [int]$flags, $offsetInt, $hasMatchesRef, $memInfoOne[0], $memInfoOne[1])
                            if ($pRes.OomTriggered) {
                                Throw-PhpRuntimeFatalError ('Allowed memory size of ' + $memInfoOne[0] + ' bytes exhausted (tried to allocate ' + $pRes.OomNeededBytes + ' bytes)')
                            }
                            $state['PregLastError'] = [long]$pRes.ErrorCode
                            if (-not $pRes.Success) {
                                if (-not [string]::IsNullOrEmpty($pRes.WarningMessage)) {
                                    Write-PhpDiagnostic 2 ($pFn + '(): ' + $pRes.WarningMessage)
                                }
                                return $false
                            }
                            if ($pRes.IsOffsetOutOfBounds) { return $false }
                            if ($hasMatchesRef) {
                                $callArgs[2].Value = (& $buildSingleMatchArray $pRes.SingleCaptures $flags)
                            }
                            if ($pRes.Matched) { return [long]1 }
                            return [long]0
                        }

                        # preg_match_all
                        $allowedAllFlags = ([long]1 -bor [long]2 -bor [long]256 -bor [long]512)
                        if (($flags -band (-bnot $allowedAllFlags)) -ne 0 -or ((($flags -band [long]1) -ne 0) -and (($flags -band [long]2) -ne 0))) {
                            Throw-PhpError 'ValueError' 'preg_match_all(): Argument #4 ($flags) must be a PREG_* constant'
                        }
                        if ($hasMatchesRef) { $callArgs[2].Value = New-PhpArray }
                        $memInfoAll = & $getMemBudget
                        $pRes = [AllPhp.PcreRuntime.PhpPcreOps]::MatchAllWithLimit($patBytes, $subjBytes, [int]$flags, $offsetInt, $hasMatchesRef, -1, $memInfoAll[0], $memInfoAll[1])
                        if ($pRes.OomTriggered) {
                            Throw-PhpRuntimeFatalError ('Allowed memory size of ' + $memInfoAll[0] + ' bytes exhausted (tried to allocate ' + $pRes.OomNeededBytes + ' bytes)')
                        }
                        $state['PregLastError'] = [long]$pRes.ErrorCode
                        if (-not $pRes.Success) {
                            if (-not [string]::IsNullOrEmpty($pRes.WarningMessage)) {
                                Write-PhpDiagnostic 2 ($pFn + '(): ' + $pRes.WarningMessage)
                            }
                            return $false
                        }
                        if ($pRes.IsOffsetOutOfBounds) { return $false }
                        if ($hasMatchesRef) {
                            $isSetOrder = (($flags -band [long]2) -ne 0)
                            $isOffCap = (($flags -band [long]256) -ne 0)
                            $isUnmatchedNull = (($flags -band [long]512) -ne 0)
                            $allArr = New-PhpArray
                            if ($isSetOrder) {
                                for ($mi = 0; $mi -lt $pRes.MatchSets.Count; $mi++) {
                                    $rowArr = & $buildSingleMatchArray $pRes.MatchSets[$mi].Entries $flags
                                    Set-PhpArrayItem $allArr $null $rowArr $true
                                }
                            } else {
                                $groupCount = $pRes.MaxPcreGroupNumber
                                $namedCols = @{}
                                $namedOrder = New-Object System.Collections.Generic.List[string]
                                for ($gi = 0; $gi -le $groupCount; $gi++) {
                                    $colArr = New-PhpArray
                                    $colName = $null
                                    for ($mi = 0; $mi -lt $pRes.MatchSets.Count; $mi++) {
                                        $ents = $pRes.MatchSets[$mi].Entries
                                        if ($gi -lt $ents.Count) {
                                            $ce = $ents[$gi]
                                            if ($gi -gt 0 -and -not [string]::IsNullOrEmpty($ce.PhpName)) {
                                                $colName = $ce.PhpName
                                            }
                                            if ($ce.IsMatched) {
                                                $valObj = [AllPhp.ByteValues.PhpBytes]::FromBytes($ce.ValueBytes)
                                                $cellVal = if ($isOffCap) {
                                                    $pair = New-PhpArray
                                                    Set-PhpArrayItem $pair $null $valObj $true
                                                    Set-PhpArrayItem $pair $null ([long]$ce.ByteOffset) $true
                                                    $pair
                                                } else { $valObj }
                                            } else {
                                                $emptyV = if ($isUnmatchedNull) { $null } else { [AllPhp.ByteValues.PhpBytes]::Empty }
                                                $cellVal = if ($isOffCap) {
                                                    $pair = New-PhpArray
                                                    Set-PhpArrayItem $pair $null $emptyV $true
                                                    Set-PhpArrayItem $pair $null ([long]-1) $true
                                                    $pair
                                                } else { $emptyV }
                                            }
                                        } else {
                                            $emptyV = if ($isUnmatchedNull) { $null } else { [AllPhp.ByteValues.PhpBytes]::Empty }
                                            $cellVal = if ($isOffCap) {
                                                $pair = New-PhpArray
                                                Set-PhpArrayItem $pair $null $emptyV $true
                                                Set-PhpArrayItem $pair $null ([long]-1) $true
                                                $pair
                                            } else { $emptyV }
                                        }
                                        Set-PhpArrayItem $colArr $null $cellVal $true
                                    }
                                    if ($gi -gt 0 -and -not [string]::IsNullOrEmpty($colName)) {
                                        Set-PhpArrayItem $allArr $colName (Copy-PhpValue $colArr) $false
                                    }
                                    Set-PhpArrayItem $allArr ([long]$gi) $colArr $false
                                }
                            }
                            $callArgs[2].Value = $allArr
                        }
                        return [long]$pRes.MatchCount
                    }

                    if ($pFn -ceq 'preg_replace' -or $pFn -ceq 'preg_filter') {
                        Assert-PhpStringBuiltinArity $pFn $callArgs 3 5
                        $patArg = $callArgs[0]; if (Is-PhpRefCell $patArg) { $patArg = $patArg.Value }
                        $repArg = $callArgs[1]; if (Is-PhpRefCell $repArg) { $repArg = $repArg.Value }
                        $subjArg = $callArgs[2]; if (Is-PhpRefCell $subjArg) { $subjArg = $subjArg.Value }
                        $limitArg = if ($callArgs.Count -ge 4) { ConvertTo-PhpBuiltinInteger $callArgs[3] $pFn 4 'limit' } else { [long]-1 }
                        $hasCountRef = ($callArgs.Count -ge 5 -and (Is-PhpRefCell $callArgs[4]))
                        $isFilter = ($pFn -ceq 'preg_filter')

                        $patList = New-Object System.Collections.Generic.List[byte[]]
                        $repList = New-Object System.Collections.Generic.List[byte[]]
                        if (-not (Is-PhpArray $patArg)) {
                            if (Is-PhpArray $repArg) {
                                Throw-PhpError 'TypeError' ($pFn + '(): Argument #1 ($pattern) must be of type array when argument #2 ($replacement) is an array, ' + (Get-PhpBuiltinTypeName $patArg) + ' given')
                            }
                            [byte[]]$pb = (& $toPcreArrayOrStringBytes $patArg $pFn 1 'pattern')
                            [byte[]]$rb = (& $toPcreArrayOrStringBytes $repArg $pFn 2 'replacement')
                            $patList.Add($pb)
                            $repList.Add($rb)
                        } else {
                            $repVals = New-Object System.Collections.Generic.List[byte[]]
                            if (Is-PhpArray $repArg) {
                                foreach ($rv in $repArg.Items.Values) {
                                    $repVals.Add((& $toPcreArrayOrStringBytes $rv $pFn 2 'replacement'))
                                }
                            } else {
                                $singleRep = (& $toPcreArrayOrStringBytes $repArg $pFn 2 'replacement')
                            }
                            $idxR = 0
                            foreach ($pv in $patArg.Items.Values) {
                                if (Is-PhpArray $pv) {
                                    Write-PhpDiagnostic 2 'Array to string conversion'
                                    $patList.Add([System.Text.Encoding]::ASCII.GetBytes('Array'))
                                } else {
                                    $patList.Add((& $toPcreArrayOrStringBytes $pv $pFn 1 'pattern'))
                                }
                                if (Is-PhpArray $repArg) {
                                    if ($idxR -lt $repVals.Count) { $repList.Add($repVals[$idxR]) }
                                    else { $repList.Add([byte[]]@()) }
                                } else {
                                    $repList.Add($singleRep)
                                }
                                $idxR++
                            }
                        }

                        $memInfo = & $getMemBudget
                        $totalCount = [long]0
                        $state['PregLastError'] = [long]0

                        $runReplaceOneSubject = {
                            param([byte[]]$curBytes)
                            $subjMatched = $false
                            $subjError = $false
                            for ($pi = 0; $pi -lt $patList.Count; $pi++) {
                                $pRes = [AllPhp.PcreRuntime.PhpPcreOps]::Replace($patList[$pi], $repList[$pi], $curBytes, $limitArg, $memInfo[0], $memInfo[1])
                                if ($pRes.OomTriggered) {
                                    Throw-PhpRuntimeFatalError ('Allowed memory size of ' + $memInfo[0] + ' bytes exhausted (tried to allocate ' + $pRes.OomNeededBytes + ' bytes)')
                                }
                                $state['PregLastError'] = [long]$pRes.ErrorCode
                                if (-not $pRes.Success) {
                                    if (-not [string]::IsNullOrEmpty($pRes.WarningMessage)) {
                                        Write-PhpDiagnostic 2 ($pFn + '(): ' + $pRes.WarningMessage)
                                    }
                                    $subjError = $true
                                    break
                                }
                                if ($pRes.MatchCount -gt 0) {
                                    $subjMatched = $true
                                    $script:pcreBatchTotalCount += [long]$pRes.MatchCount
                                }
                                $curBytes = $pRes.ResultBytes
                            }
                            return ,@($subjError, $subjMatched, $curBytes)
                        }

                        $script:pcreBatchTotalCount = [long]0
                        if (Is-PhpArray $subjArg) {
                            $outArr = New-PhpArray
                            foreach ($sk in $subjArg.Items.Keys) {
                                $sEl = $subjArg.Items[$sk]
                                if (Is-PhpArray $sEl) {
                                    Write-PhpDiagnostic 2 'Array to string conversion'
                                    [byte[]]$sBytes = [System.Text.Encoding]::ASCII.GetBytes('Array')
                                } else {
                                    [byte[]]$sBytes = (& $toPcreArrayOrStringBytes $sEl $pFn 3 'subject')
                                }
                                $oneOut = & $runReplaceOneSubject $sBytes
                                if ($oneOut[0]) {
                                    if ($hasCountRef) { $callArgs[4].Value = [long]$script:pcreBatchTotalCount }
                                    return $null
                                }
                                if ($isFilter -and (-not $oneOut[1])) { continue }
                                Set-PhpArrayItem $outArr (Get-PhpKeyValue $sk) ([AllPhp.ByteValues.PhpBytes]::FromBytes($oneOut[2])) $false
                            }
                            if ($hasCountRef) { $callArgs[4].Value = [long]$script:pcreBatchTotalCount }
                            return $outArr
                        }

                        [byte[]]$sBytes = (& $toPcreArrayOrStringBytes $subjArg $pFn 3 'subject')
                        $oneOut = & $runReplaceOneSubject $sBytes
                        if ($hasCountRef) { $callArgs[4].Value = [long]$script:pcreBatchTotalCount }
                        if ($oneOut[0]) { return $null }
                        if ($isFilter -and (-not $oneOut[1])) { return $null }
                        return [AllPhp.ByteValues.PhpBytes]::FromBytes($oneOut[2])
                    }

                    if ($pFn -ceq 'preg_replace_callback' -or $pFn -ceq 'preg_replace_callback_array') {
                        $isCbArr = ($pFn -ceq 'preg_replace_callback_array')
                        if ($isCbArr) {
                            Assert-PhpStringBuiltinArity $pFn $callArgs 2 5
                            $patArg = Assert-PhpBuiltinArrayArg $callArgs[0] $pFn 1 'pattern'
                            $subjArg = $callArgs[1]; if (Is-PhpRefCell $subjArg) { $subjArg = $subjArg.Value }
                            $limitArg = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] $pFn 3 'limit' } else { [long]-1 }
                            $hasCountRef = ($callArgs.Count -ge 4 -and (Is-PhpRefCell $callArgs[3]))
                            $countRefIdx = 3
                            $flagsArg = if ($callArgs.Count -ge 5) { ConvertTo-PhpBuiltinInteger $callArgs[4] $pFn 5 'flags' } else { [long]0 }
                            $flagsParamNum = 5
                            $subjParamNum = 2
                        } else {
                            Assert-PhpStringBuiltinArity $pFn $callArgs 3 6
                            $patArg = $callArgs[0]; if (Is-PhpRefCell $patArg) { $patArg = $patArg.Value }
                            $cbArg = $callArgs[1]
                            if (-not (Invoke-PhpFunctionCore 'is_callable' @($cbArg))) {
                                Throw-PhpError 'TypeError' 'preg_replace_callback(): Argument #2 ($callback) must be a valid callback'
                            }
                            $subjArg = $callArgs[2]; if (Is-PhpRefCell $subjArg) { $subjArg = $subjArg.Value }
                            $limitArg = if ($callArgs.Count -ge 4) { ConvertTo-PhpBuiltinInteger $callArgs[3] $pFn 4 'limit' } else { [long]-1 }
                            $hasCountRef = ($callArgs.Count -ge 5 -and (Is-PhpRefCell $callArgs[4]))
                            $countRefIdx = 4
                            $flagsArg = if ($callArgs.Count -ge 6) { ConvertTo-PhpBuiltinInteger $callArgs[5] $pFn 6 'flags' } else { [long]0 }
                            $flagsParamNum = 6
                            $subjParamNum = 3
                        }

                        if (($flagsArg -band (-bnot ([long]256 -bor [long]512))) -ne 0) {
                            Throw-PhpError 'ValueError' ($pFn + '(): Argument #' + $flagsParamNum + ' ($flags) must be a PREG_* constant')
                        }

                        $patPairs = New-Object System.Collections.Generic.List[object]
                        if ($isCbArr) {
                            foreach ($pk in $patArg.Items.Keys) {
                                $pkVal = Get-PhpKeyValue $pk
                                if ($pkVal -is [long]) {
                                    Throw-PhpError 'TypeError' 'preg_replace_callback_array(): Argument #1 ($pattern) must contain only string patterns as keys'
                                }
                                $cbItem = $patArg.Items[$pk]
                                if (-not (Invoke-PhpFunctionCore 'is_callable' @($cbItem))) {
                                    Throw-PhpError 'TypeError' 'preg_replace_callback_array(): Argument #1 ($pattern) must contain only valid callbacks'
                                }
                                [byte[]]$pBytes = (ConvertTo-PhpBuiltinBytes $pkVal $pFn 1 'pattern').ToArray()
                                [void]$patPairs.Add(@($pBytes, $cbItem))
                            }
                        } elseif (Is-PhpArray $patArg) {
                            foreach ($pv in $patArg.Items.Values) {
                                [byte[]]$pBytes = (& $toPcreArrayOrStringBytes $pv $pFn 1 'pattern')
                                [void]$patPairs.Add(@($pBytes, $cbArg))
                            }
                        } else {
                            [byte[]]$pBytes = (& $toPcreArrayOrStringBytes $patArg $pFn 1 'pattern')
                            [void]$patPairs.Add(@($pBytes, $cbArg))
                        }

                        $memInfo = & $getMemBudget
                        $script:pcreBatchTotalCount = [long]0
                        $state['PregLastError'] = [long]0

                        $runCbOnePatternOnBytes = {
                            param([byte[]]$pBytes, $cbItem, [byte[]]$curBytes)
                            $mRes = [AllPhp.PcreRuntime.PhpPcreOps]::MatchAllWithLimit($pBytes, $curBytes, ([int]$flagsArg -bor 2), 0, $true, $limitArg, $memInfo[0], $memInfo[1])
                            if ($mRes.OomTriggered) {
                                Throw-PhpRuntimeFatalError ('Allowed memory size of ' + $memInfo[0] + ' bytes exhausted (tried to allocate ' + $mRes.OomNeededBytes + ' bytes)')
                            }
                            $state['PregLastError'] = [long]$mRes.ErrorCode
                            if (-not $mRes.Success) {
                                if (-not [string]::IsNullOrEmpty($mRes.WarningMessage)) {
                                    Write-PhpDiagnostic 2 ($pFn + '(): ' + $mRes.WarningMessage)
                                }
                                return [pscustomobject]@{ Err = $true; Bytes = $null }
                            }
                            if ($mRes.MatchCount -eq 0) {
                                return [pscustomobject]@{ Err = $false; Bytes = $curBytes }
                            }

                            $msOut = New-Object System.IO.MemoryStream
                            $lastBytePos = 0
                            for ($mi = 0; $mi -lt $mRes.MatchSets.Count; $mi++) {
                                $ents = $mRes.MatchSets[$mi].Entries
                                $e0 = $ents[0]
                                $mStartB = $e0.ByteOffset
                                $mEndB = $e0.ByteOffset + $e0.ValueBytes.Length
                                if ($mStartB -gt $lastBytePos) {
                                    $msOut.Write($curBytes, $lastBytePos, $mStartB - $lastBytePos)
                                }
                                $mArr = & $buildSingleMatchArray $ents $flagsArg
                                $cbRet = Invoke-PhpValueCallable $cbItem @($mArr) $pFn $callPolicy
                                if (Is-PhpRefCell $cbRet) { $cbRet = $cbRet.Value }
                                if ($null -eq $cbRet) {
                                    [byte[]]$repB = [byte[]]@()
                                } else {
                                    [byte[]]$repB = (ConvertTo-PhpBuiltinBytes $cbRet $pFn 0 'callback').ToArray()
                                }
                                if ($repB.Length -gt 0) {
                                    $msOut.Write($repB, 0, $repB.Length)
                                }
                                if ($memInfo[0] -gt 0 -and ($memInfo[1] + $msOut.Length) -gt $memInfo[0]) {
                                    Throw-PhpRuntimeFatalError ('Allowed memory size of ' + $memInfo[0] + ' bytes exhausted (tried to allocate ' + ($memInfo[1] + $msOut.Length) + ' bytes)')
                                }
                                $lastBytePos = $mEndB
                                $script:pcreBatchTotalCount++
                            }
                            if ($lastBytePos -lt $curBytes.Length) {
                                $msOut.Write($curBytes, $lastBytePos, $curBytes.Length - $lastBytePos)
                            }
                            return [pscustomobject]@{ Err = $false; Bytes = $msOut.ToArray() }
                        }

                        if (Is-PhpArray $subjArg) {
                            $subjKeys = New-Object System.Collections.Generic.List[object]
                            $subjBufs = New-Object System.Collections.Generic.List[byte[]]
                            $initDone = $false
                            foreach ($sk in $subjArg.Items.Keys) {
                                $subjKeys.Add($sk)
                                $subjBufs.Add($null)
                            }
                            for ($pi = 0; $pi -lt $patPairs.Count; $pi++) {
                                [byte[]]$pBytes = $patPairs[$pi][0]
                                $cbItem = $patPairs[$pi][1]
                                for ($si = 0; $si -lt $subjKeys.Count; $si++) {
                                    if (-not $initDone) {
                                        $sEl = $subjArg.Items[$subjKeys[$si]]
                                        if (Is-PhpArray $sEl) {
                                            Write-PhpDiagnostic 2 'Array to string conversion'
                                            [byte[]]$curSubjB = [System.Text.Encoding]::ASCII.GetBytes('Array')
                                        } else {
                                            [byte[]]$curSubjB = (& $toPcreArrayOrStringBytes $sEl $pFn $subjParamNum 'subject')
                                        }
                                    } else {
                                        [byte[]]$curSubjB = $subjBufs[$si]
                                    }
                                    $stepRes = & $runCbOnePatternOnBytes $pBytes $cbItem $curSubjB
                                    if ($stepRes.Err) {
                                        if ($hasCountRef) { $callArgs[$countRefIdx].Value = [long]$script:pcreBatchTotalCount }
                                        return $null
                                    }
                                    $subjBufs[$si] = $stepRes.Bytes
                                }
                                $initDone = $true
                            }
                            $outArr = New-PhpArray
                            for ($si = 0; $si -lt $subjKeys.Count; $si++) {
                                $sk = $subjKeys[$si]
                                if ($initDone) {
                                    $finB = if ($null -eq $subjBufs[$si]) { [byte[]]@() } else { [byte[]]$subjBufs[$si] }
                                    $finVal = [AllPhp.ByteValues.PhpBytes]::FromBytes($finB)
                                } else {
                                    $sEl = $subjArg.Items[$sk]
                                    if (Is-PhpArray $sEl) {
                                        Write-PhpDiagnostic 2 'Array to string conversion'
                                        $finVal = [AllPhp.ByteValues.PhpBytes]::FromBytes([System.Text.Encoding]::ASCII.GetBytes('Array'))
                                    } else {
                                        $finVal = [AllPhp.ByteValues.PhpBytes]::FromBytes((& $toPcreArrayOrStringBytes $sEl $pFn $subjParamNum 'subject'))
                                    }
                                }
                                Set-PhpArrayItem $outArr (Get-PhpKeyValue $sk) $finVal $false
                            }
                            if ($hasCountRef) { $callArgs[$countRefIdx].Value = [long]$script:pcreBatchTotalCount }
                            return $outArr
                        }

                        [byte[]]$curSubjSingle = (& $toPcreArrayOrStringBytes $subjArg $pFn $subjParamNum 'subject')
                        for ($pi = 0; $pi -lt $patPairs.Count; $pi++) {
                            $stepRes = & $runCbOnePatternOnBytes $patPairs[$pi][0] $patPairs[$pi][1] $curSubjSingle
                            if ($stepRes.Err) {
                                if ($hasCountRef) { $callArgs[$countRefIdx].Value = [long]$script:pcreBatchTotalCount }
                                return $null
                            }
                            $curSubjSingle = $stepRes.Bytes
                        }
                        if ($hasCountRef) { $callArgs[$countRefIdx].Value = [long]$script:pcreBatchTotalCount }
                        if ($null -eq $curSubjSingle) { [byte[]]$curSubjSingle = [byte[]]@() }
                        return [AllPhp.ByteValues.PhpBytes]::FromBytes($curSubjSingle)
                    }

                    if ($pFn -ceq 'preg_split') {
                        Assert-PhpStringBuiltinArity 'preg_split' $callArgs 2 4
                        [byte[]]$patBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'preg_split' 1 'pattern').ToArray()
                        [byte[]]$subjBytes = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'preg_split' 2 'subject').ToArray()
                        $limit = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'preg_split' 3 'limit' } else { [long]-1 }
                        $flags = if ($callArgs.Count -ge 4) { ConvertTo-PhpBuiltinInteger $callArgs[3] 'preg_split' 4 'flags' } else { [long]0 }
                        if (($flags -band (-bnot ([long]1 -bor [long]2 -bor [long]4))) -ne 0) {
                            Throw-PhpError 'ValueError' 'preg_split(): Argument #4 ($flags) must be a PREG_* constant'
                        }
                        $memInfo = & $getMemBudget
                        $sRes = [AllPhp.PcreRuntime.PhpPcreOps]::Split($patBytes, $subjBytes, $limit, [int]$flags, $memInfo[0], $memInfo[1])
                        if ($sRes.OomTriggered) {
                            Throw-PhpRuntimeFatalError ('Allowed memory size of ' + $memInfo[0] + ' bytes exhausted (tried to allocate ' + $sRes.OomNeededBytes + ' bytes)')
                        }
                        $state['PregLastError'] = [long]$sRes.ErrorCode
                        if (-not $sRes.Success) {
                            if (-not [string]::IsNullOrEmpty($sRes.WarningMessage)) {
                                Write-PhpDiagnostic 2 ('preg_split(): ' + $sRes.WarningMessage)
                            }
                            return $false
                        }
                        $out = New-PhpArray
                        $isOffCap = (($flags -band [long]4) -ne 0)
                        for ($si = 0; $si -lt $sRes.SplitParts.Count; $si++) {
                            $partVal = [AllPhp.ByteValues.PhpBytes]::FromBytes($sRes.SplitParts[$si])
                            if ($isOffCap) {
                                $pair = New-PhpArray
                                Set-PhpArrayItem $pair $null $partVal $true
                                Set-PhpArrayItem $pair $null ([long]$sRes.SplitOffsets[$si]) $true
                                Set-PhpArrayItem $out $null $pair $true
                            } else {
                                Set-PhpArrayItem $out $null $partVal $true
                            }
                        }
                        return $out
                    }

                    if ($pFn -ceq 'preg_grep') {
                        Assert-PhpStringBuiltinArity 'preg_grep' $callArgs 2 3
                        [byte[]]$patBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'preg_grep' 1 'pattern').ToArray()
                        $arrArg = Assert-PhpBuiltinArrayArg $callArgs[1] 'preg_grep' 2 'array'
                        $flags = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'preg_grep' 3 'flags' } else { [long]0 }
                        if (($flags -band (-bnot [long]1)) -ne 0) {
                            Throw-PhpError 'ValueError' 'preg_grep(): Argument #3 ($flags) must be a PREG_* constant'
                        }
                        $invert = (($flags -band [long]1) -ne 0)
                        $compCheck = [AllPhp.PcreRuntime.PhpPcreOps]::Compile($patBytes)
                        if ($null -ne $compCheck.WarningMessage) {
                            $state['PregLastError'] = [long]$compCheck.ErrorCode
                            Write-PhpDiagnostic 2 ('preg_grep(): ' + $compCheck.WarningMessage)
                            return $false
                        }
                        $state['PregLastError'] = [long]0
                        $outArr = New-PhpArray
                        foreach ($gk in $arrArg.Items.Keys) {
                            $gRaw = $arrArg.Items[$gk]
                            $gVal = if (Is-PhpRefCell $gRaw) { $gRaw.Value } else { $gRaw }
                            if ($null -eq $gVal) {
                                [byte[]]$elemBytes = [byte[]]@()
                            } elseif (Is-PhpArray $gVal) {
                                Write-PhpDiagnostic 2 'Array to string conversion'
                                [byte[]]$elemBytes = [System.Text.Encoding]::ASCII.GetBytes('Array')
                            } else {
                                [byte[]]$elemBytes = (ConvertTo-PhpBuiltinBytes $gVal 'preg_grep' 2 'array').ToArray()
                            }
                            $gRes = [AllPhp.PcreRuntime.PhpPcreOps]::MatchSingle($patBytes, $elemBytes, 0, 0, $false)
                            $state['PregLastError'] = [long]$gRes.ErrorCode
                            if (-not $gRes.Success) {
                                return $false
                            }
                            if (($gRes.Matched -and (-not $invert)) -or ((-not $gRes.Matched) -and $invert)) {
                                Set-PhpArrayItem $outArr (Get-PhpKeyValue $gk) (Copy-PhpValue $gVal) $false
                            }
                        }
                        return $outArr
                    }
                }
                'register_tick_function' {
                    if ($callArgs.Count -lt 1) { Throw-PhpError 'ArgumentCountError' 'register_tick_function() expects at least 1 argument, 0 given' }
                    $tfCb = $callArgs[0]
                    $tfArgs = @(); if ($callArgs.Count -gt 1) { $tfArgs = @($callArgs[1..($callArgs.Count - 1)]) }
                    [void]$state['TickFunctions'].Add([pscustomobject]@{ Callback=$tfCb; Args=$tfArgs })
                    return $true
                }
                'unregister_tick_function' {
                    if ($callArgs.Count -ne 1) { Throw-PhpError 'ArgumentCountError' "unregister_tick_function() expects exactly 1 argument, $($callArgs.Count) given" }
                    $tfTarget = $callArgs[0]
                    if (Is-PhpRefCell $tfTarget) { $tfTarget = $tfTarget.Value }
                    $tfs = $state['TickFunctions']
                    for ($tfi = $tfs.Count - 1; $tfi -ge 0; $tfi--) {
                        $cand = $tfs[$tfi].Callback
                        if (Is-PhpRefCell $cand) { $cand = $cand.Value }
                        if ([object]::ReferenceEquals($cand, $tfTarget)) {
                            $tfs.RemoveAt($tfi)
                        } elseif ((Is-PhpStringValue $cand) -and (Is-PhpStringValue $tfTarget) -and (To-PhpText $cand) -ieq (To-PhpText $tfTarget)) {
                            $tfs.RemoveAt($tfi)
                        }
                    }
                    return $null
                }
                'class_exists' {
                    $cName = (To-PhpText $callArgs[0]).TrimStart('\')
                    $doAuto = if ($callArgs.Count -ge 2) { Is-Truthy $callArgs[1] } else { $true }
                    if ($phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                    if ($cName -ieq 'stdClass') { return $true }
                    if (-not $state.Classes.ContainsKey($cName) -and -not $state.Interfaces.ContainsKey($cName) -and -not $state.Traits.ContainsKey($cName) -and $doAuto) {
                        [void](Invoke-PhpAutoload $cName)
                    }
                    if ($state.Classes.ContainsKey($cName)) {
                        return (-not ($state.Classes[$cName].PSObject.Properties['Enum'] -and [bool]$state.Classes[$cName].Enum)) -or $true
                    }
                    return $false
                }
                'interface_exists' {
                    $iName = (To-PhpText $callArgs[0]).TrimStart('\')
                    $doAuto = if ($callArgs.Count -ge 2) { Is-Truthy $callArgs[1] } else { $true }
                    if ($phpPreludeTriggers.Contains($iName)) { Ensure-PhpPrelude }
                    if (-not $state.Interfaces.ContainsKey($iName) -and -not $state.Classes.ContainsKey($iName) -and -not $state.Traits.ContainsKey($iName) -and $doAuto) {
                        [void](Invoke-PhpAutoload $iName)
                    }
                    return [bool]$state.Interfaces.ContainsKey($iName)
                }
                'trait_exists' {
                    $tName = (To-PhpText $callArgs[0]).TrimStart('\')
                    $doAuto = if ($callArgs.Count -ge 2) { Is-Truthy $callArgs[1] } else { $true }
                    if (-not $state.Traits.ContainsKey($tName) -and -not $state.Classes.ContainsKey($tName) -and -not $state.Interfaces.ContainsKey($tName) -and $doAuto) {
                        [void](Invoke-PhpAutoload $tName)
                    }
                    return [bool]$state.Traits.ContainsKey($tName)
                }
                'enum_exists' {
                    $eName = (To-PhpText $callArgs[0]).TrimStart('\')
                    $doAuto = if ($callArgs.Count -ge 2) { Is-Truthy $callArgs[1] } else { $true }
                    if ($phpPreludeTriggers.Contains($eName)) { Ensure-PhpPrelude }
                    if (-not $state.Classes.ContainsKey($eName) -and -not $state.Interfaces.ContainsKey($eName) -and -not $state.Traits.ContainsKey($eName) -and $doAuto) {
                        [void](Invoke-PhpAutoload $eName)
                    }
                    return [bool]($state.Classes.ContainsKey($eName) -and $state.Classes[$eName].PSObject.Properties['Enum'] -and $state.Classes[$eName].Enum)
                }
                'method_exists' {
                    $target = $callArgs[0]; if (Is-PhpRefCell $target) { $target = $target.Value }
                    $mName = To-PhpText $callArgs[1]
                    if ($null -ne $target -and $target.PSObject.Properties['PhpType'] -and $target.PhpType -in @('closure','first_class_callable')) {
                        $cName = 'Closure'
                    } elseif (Is-PhpObject $target) {
                        $cName = [string]$target.Class
                    } elseif (Is-PhpStringValue $target) {
                        $cName = (To-PhpText $target).TrimStart('\')
                    } else {
                        Throw-PhpError 'TypeError' ('method_exists(): Argument #1 ($object_or_class) must be of type object|string, ' + (Get-PhpStrictUnionActualType $target) + ' given')
                    }
                    if ($phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                    if ($cName -ieq 'Closure' -and (Test-PhpNameEqual $mName '__invoke')) { return $true }
                    if ($cName -ieq 'stdClass') { return $false }
                    if (-not $state.Classes.ContainsKey($cName) -and -not $state.Interfaces.ContainsKey($cName) -and -not $state.Traits.ContainsKey($cName)) {
                        [void](Invoke-PhpAutoload $cName)
                    }
                    if ($state.Interfaces.ContainsKey($cName)) {
                        foreach ($ifObj in (Get-PhpInterfaceChain $cName)) {
                            if ($ifObj.Methods.ContainsKey($mName)) { return $true }
                        }
                        return $false
                    }
                    if ($state.Traits.ContainsKey($cName)) {
                        foreach ($tm in @($state.Traits[$cName].Methods)) {
                            if (Test-PhpNameEqual ([string]$tm.Name) $mName) { return $true }
                        }
                        return $false
                    }
                    if (-not $state.Classes.ContainsKey($cName)) { return $false }
                    $foundMethod = Find-OptionalPhpMethod $cName $mName
                    if ($null -eq $foundMethod) {
                        if ((Is-PhpObject $target) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $cName 'IteratorIterator')) {
                            $innerCur = $target
                            $guardIt = 0
                            while ($guardIt -lt 64 -and $null -ne $innerCur -and (Is-PhpObject $innerCur) -and (Test-PhpInstanceOf $innerCur.Class 'IteratorIterator') -and $innerCur.PSObject.Properties['InnerIterator'] -and $null -ne $innerCur.InnerIterator) {
                                $innerCur = $innerCur.InnerIterator
                                $guardIt++
                                if (-not (Is-PhpObject $innerCur)) { break }
                                $innerM = Find-OptionalPhpMethod ([string]$innerCur.Class) $mName
                                if ($null -ne $innerM -and -not ($innerM.Visibility -ceq 'private' -and -not (Test-PhpNameEqual $innerM.Owner ([string]$innerCur.Class)))) {
                                    return $true
                                }
                            }
                        }
                        return $false
                    }
                    if ($foundMethod.Visibility -ceq 'private' -and -not (Test-PhpNameEqual $foundMethod.Owner $cName)) { return $false }
                    return $true
                }
                'property_exists' {
                    $target = $callArgs[0]; if (Is-PhpRefCell $target) { $target = $target.Value }
                    $pName = To-PhpText $callArgs[1]
                    if ($null -ne $target -and $target -is [pscustomobject] -and $target.PSObject.Properties['PhpType'] -and $target.PhpType -in @('closure','first_class_callable')) { return $false }
                    if ((Is-PhpObject $target) -and (Test-PhpObjectHasProp $target $pName)) { return $true }
                    $cName = if (Is-PhpObject $target) { [string]$target.Class } elseif (Is-PhpStringValue $target) { (To-PhpText $target).TrimStart('\') } else {
                        Throw-PhpError 'TypeError' ('property_exists(): Argument #1 ($object_or_class) must be of type object|string, ' + (Get-PhpStrictUnionActualType $target) + ' given')
                    }
                    if ($phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                    if (-not $state.Classes.ContainsKey($cName) -and -not $state.Traits.ContainsKey($cName)) {
                        [void](Invoke-PhpAutoload $cName)
                    }
                    if ($state.Traits.ContainsKey($cName)) {
                        foreach ($tp in @($state.Traits[$cName].Properties)) {
                            if (Test-PhpRawNameEqual ([string]$tp.Name) $pName) { return $true }
                        }
                        return $false
                    }
                    if (-not $state.Classes.ContainsKey($cName)) { return $false }
                    return ($null -ne (Find-PhpProperty $cName $pName $false) -or $null -ne (Find-PhpProperty $cName $pName $true))
                }
                'is_a' {
                    $target = $callArgs[0]; if (Is-PhpRefCell $target) { $target = $target.Value }
                    $cName = (To-PhpText $callArgs[1]).TrimStart('\')
                    $allowStr = if ($callArgs.Count -ge 3) { Is-Truthy $callArgs[2] } else { $false }
                    if ($phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                    if ($null -ne $target -and $target.PSObject.Properties['PhpType'] -and $target.PhpType -in @('closure','first_class_callable')) {
                        return (Test-PhpNameEqual $cName 'Closure')
                    }
                    if (Is-PhpObject $target) { return (Test-PhpInstanceOf $target.Class $cName) }
                    if ($allowStr -and (Is-PhpStringValue $target)) {
                        $tName = (To-PhpText $target).TrimStart('\')
                        if ($phpPreludeTriggers.Contains($tName)) { Ensure-PhpPrelude }
                        if ($tName -ine 'stdClass' -and -not $state.Classes.ContainsKey($tName) -and -not $state.Interfaces.ContainsKey($tName)) {
                            [void](Invoke-PhpAutoload $tName)
                        }
                        if ($tName -ine 'stdClass' -and -not $state.Classes.ContainsKey($tName) -and -not $state.Interfaces.ContainsKey($tName)) {
                            return $false
                        }
                        if ($state.Interfaces.ContainsKey($tName)) {
                            foreach ($ifObj in (Get-PhpInterfaceChain $tName)) {
                                if (Test-PhpNameEqual $ifObj.Name $cName) { return $true }
                            }
                            return $false
                        }
                        return (Test-PhpInstanceOf $tName $cName)
                    }
                    return $false
                }
                'is_subclass_of' {
                    $target = $callArgs[0]; if (Is-PhpRefCell $target) { $target = $target.Value }
                    $cName = (To-PhpText $callArgs[1]).TrimStart('\')
                    $allowStr = if ($callArgs.Count -ge 3) { Is-Truthy $callArgs[2] } else { $true }
                    if ($phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                    if (-not (Is-PhpObject $target) -and -not ($allowStr -and (Is-PhpStringValue $target))) { return $false }
                    $tName = if (Is-PhpObject $target) { [string]$target.Class } else { (To-PhpText $target).TrimStart('\') }
                    if ($phpPreludeTriggers.Contains($tName)) { Ensure-PhpPrelude }
                    if ($tName -ine 'stdClass' -and -not $state.Classes.ContainsKey($tName) -and -not $state.Interfaces.ContainsKey($tName)) {
                        [void](Invoke-PhpAutoload $tName)
                    }
                    if ($tName -ine 'stdClass' -and -not $state.Classes.ContainsKey($tName) -and -not $state.Interfaces.ContainsKey($tName)) {
                        return $false
                    }
                    if ($state.Classes.ContainsKey($tName)) { $tName = [string]$state.Classes[$tName].Name }
                    elseif ($state.Interfaces.ContainsKey($tName)) { $tName = [string]$state.Interfaces[$tName].Name }
                    $resolvedTargetCls = $cName
                    if ($state.ClassAliases.ContainsKey($cName)) { $resolvedTargetCls = $state.ClassAliases[$cName] }
                    if (Test-PhpNameEqual $tName $resolvedTargetCls) { return $false }
                    if ($state.Interfaces.ContainsKey($tName)) {
                        foreach ($ifObj in (Get-PhpInterfaceChain $tName)) {
                            if (-not (Test-PhpNameEqual $ifObj.Name $tName) -and (Test-PhpNameEqual $ifObj.Name $resolvedTargetCls)) { return $true }
                        }
                        return $false
                    }
                    return (Test-PhpInstanceOf $tName $cName)
                }
                'get_parent_class' {
                    if ($callArgs.Count -gt 1) {
                        Throw-PhpError 'ArgumentCountError' ('get_parent_class() expects at most 1 argument, ' + $callArgs.Count + ' given')
                    }
                    if ($callArgs.Count -eq 0) {
                        Write-PhpDiagnostic 8192 'Calling get_parent_class() without arguments is deprecated'
                        $cName = $state.ClassContext
                        if ($null -ne $cName -and $state.Classes.ContainsKey($cName) -and $null -ne $state.Classes[$cName].Parent) {
                            return (To-PhpBytes ([string]$state.Classes[$cName].Parent))
                        }
                        return $false
                    }
                    $target = $callArgs[0]
                    if (Is-PhpRefCell $target) { $target = $target.Value }
                    if (Is-PhpObject $target) {
                        $cName = [string]$target.Class
                        if ($state.Classes.ContainsKey($cName) -and $null -ne $state.Classes[$cName].Parent) {
                            return (To-PhpBytes ([string]$state.Classes[$cName].Parent))
                        }
                        return $false
                    }
                    if ($null -ne $target -and $target -is [pscustomobject] -and $target.PSObject.Properties['PhpType'] -and $target.PhpType -in @('closure','first_class_callable')) {
                        return $false
                    }
                    if (Is-PhpStringValue $target) {
                        $cName = (To-PhpText $target).TrimStart('\')
                        if ($cName.Length -gt 0) {
                            if ($cName -ieq 'stdClass' -or $phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                            if ($cName -ine 'stdClass' -and -not $state.Classes.ContainsKey($cName) -and -not $state.Interfaces.ContainsKey($cName) -and -not $state.Traits.ContainsKey($cName)) {
                                [void](Invoke-PhpAutoload $cName)
                            }
                            if ($state.Classes.ContainsKey($cName)) {
                                if ($null -ne $state.Classes[$cName].Parent) {
                                    return (To-PhpBytes ([string]$state.Classes[$cName].Parent))
                                }
                                return $false
                            }
                            if ($cName -ieq 'stdClass' -or $state.Interfaces.ContainsKey($cName) -or $state.Traits.ContainsKey($cName)) {
                                return $false
                            }
                        }
                        Throw-PhpError 'TypeError' 'get_parent_class(): Argument #1 ($object_or_class) must be an object or a valid class name, string given'
                    }
                    Throw-PhpError 'TypeError' ('get_parent_class(): Argument #1 ($object_or_class) must be an object or a valid class name, ' + (Get-PhpBuiltinTypeName $target) + ' given')
                }
                'class_alias' {
                    if ($callArgs.Count -lt 2 -or $callArgs.Count -gt 3) {
                        Throw-PhpError 'ArgumentCountError' ('class_alias() expects between 2 and 3 arguments, ' + $callArgs.Count + ' given')
                    }
                    $orig = (To-PhpText $callArgs[0]).TrimStart('\')
                    $alias = (To-PhpText $callArgs[1]).TrimStart('\')
                    $doAuto = if ($callArgs.Count -ge 3) { Is-Truthy $callArgs[2] } else { $true }
                    $aliasShort = ($alias -split '\\')[-1]
                    if ($aliasShort -ceq '_') {
                        Write-PhpDiagnostic 8192 'Using "_" as a class alias is deprecated since 8.4'
                    }
                    $aliasShortLow = ConvertTo-PhpAsciiLower $aliasShort
                    if ($aliasShortLow -in @('int','float','bool','string','true','false','null','void','iterable','object','mixed','never','resource','numeric','self','parent','static','array','callable')) {
                        Throw-PhpRuntimeFatalError ('Cannot use "' + $aliasShortLow + '" as a class alias as it is reserved') 'ALL PHP: Reserved class alias'
                    }
                    if ($orig -ieq 'stdClass' -or $phpPreludeTriggers.Contains($orig)) { Ensure-PhpPrelude }
                    if (-not $state.Classes.ContainsKey($orig) -and -not $state.Interfaces.ContainsKey($orig) -and -not $state.Traits.ContainsKey($orig) -and $doAuto) {
                        [void](Invoke-PhpAutoload $orig)
                    }
                    $origObj = $null
                    $origKind = ''
                    if ($state.Classes.ContainsKey($orig)) {
                        $origObj = $state.Classes[$orig]
                        $origKind = if ($origObj.PSObject.Properties['Enum'] -and [bool]$origObj.Enum) { 'enum' } else { 'class' }
                    } elseif ($state.Interfaces.ContainsKey($orig)) {
                        $origObj = $state.Interfaces[$orig]
                        $origKind = 'interface'
                    } elseif ($state.Traits.ContainsKey($orig)) {
                        $origObj = $state.Traits[$orig]
                        $origKind = 'trait'
                    } else {
                        Write-PhpDiagnostic 2 ('Class "' + $orig + '" not found')
                        return $false
                    }
                    if ($state.Classes.ContainsKey($alias) -or $state.Interfaces.ContainsKey($alias) -or $state.Traits.ContainsKey($alias)) {
                        $prevLoc = ''
                        if ($origObj.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$origObj.SourcePath) -and
                            $origObj.PSObject.Properties['Line'] -and $null -ne $origObj.Line -and [long]$origObj.Line -gt 0) {
                            $prevLoc = ' (previously declared in ' + [string]$origObj.SourcePath + ':' + [long]$origObj.Line + ')'
                        }
                        Write-PhpDiagnostic 2 ('Cannot redeclare ' + $origKind + ' ' + $alias + $prevLoc)
                        return $false
                    }
                    if ($origKind -in @('class','enum')) {
                        $state.Classes[$alias] = $origObj
                        $state.ClassAliases[$alias] = [string]$origObj.Name
                        return $true
                    }
                    if ($origKind -ceq 'interface') {
                        $state.Interfaces[$alias] = $origObj
                        $state.ClassAliases[$alias] = [string]$origObj.Name
                        return $true
                    }
                    $trKeyLow = $alias.ToLowerInvariant()
                    $state.Traits[$trKeyLow] = $origObj
                    $state.ClassAliases[$alias] = [string]$origObj.Name
                    return $true
                }
                'class_implements' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ('class_implements() expects between 1 and 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $target = $callArgs[0]; if (Is-PhpRefCell $target) { $target = $target.Value }
                    $doAuto = if ($callArgs.Count -ge 2) { Is-Truthy $callArgs[1] } else { $true }
                    $cName = if (Is-PhpObject $target) { [string]$target.Class } elseif (Is-PhpStringValue $target) { (To-PhpText $target).TrimStart('\') } else { return $false }
                    if ($phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                    if ($cName -ine 'stdClass' -and -not $state.Classes.ContainsKey($cName) -and -not $state.Interfaces.ContainsKey($cName) -and $doAuto) {
                        [void](Invoke-PhpAutoload $cName)
                    }
                    $out = New-PhpArray
                    if ($state.Interfaces.ContainsKey($cName)) {
                        foreach ($iface in (Get-PhpInterfaceChain $cName)) {
                            if (-not (Test-PhpNameEqual $iface.Name $cName)) {
                                Set-PhpArrayItem $out ([string]$iface.Name) (To-PhpBytes ([string]$iface.Name)) $false
                            }
                        }
                        return $out
                    }
                    if ($cName -ieq 'stdClass') { return $out }
                    if (-not $state.Classes.ContainsKey($cName)) {
                        Write-PhpDiagnostic 2 ('class_implements(): Class ' + $cName + ' does not exist and could not be loaded')
                        return $false
                    }
                    foreach ($cls in (Get-PhpClassChain $cName)) {
                        foreach ($ifName in $cls.Interfaces) {
                            foreach ($iface in (Get-PhpInterfaceChain $ifName)) {
                                Set-PhpArrayItem $out ([string]$iface.Name) (To-PhpBytes ([string]$iface.Name)) $false
                            }
                        }
                    }
                    return $out
                }
                'class_parents' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ('class_parents() expects between 1 and 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $target = $callArgs[0]; if (Is-PhpRefCell $target) { $target = $target.Value }
                    $doAuto = if ($callArgs.Count -ge 2) { Is-Truthy $callArgs[1] } else { $true }
                    $cName = if (Is-PhpObject $target) { [string]$target.Class } elseif (Is-PhpStringValue $target) { (To-PhpText $target).TrimStart('\') } else { return $false }
                    if ($phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                    if ($cName -ine 'stdClass' -and -not $state.Classes.ContainsKey($cName) -and $doAuto) {
                        [void](Invoke-PhpAutoload $cName)
                    }
                    $out = New-PhpArray
                    if ($cName -ieq 'stdClass') { return $out }
                    if (-not $state.Classes.ContainsKey($cName)) {
                        Write-PhpDiagnostic 2 ('class_parents(): Class ' + $cName + ' does not exist and could not be loaded')
                        return $false
                    }
                    $chain = Get-PhpClassChain $cName
                    for ($i = 1; $i -lt $chain.Count; $i++) {
                        $pName = [string]$chain[$i].Name
                        Set-PhpArrayItem $out $pName (To-PhpBytes $pName) $false
                    }
                    return $out
                }
                'get_class_methods' {
                    $target = $callArgs[0]; if (Is-PhpRefCell $target) { $target = $target.Value }
                    $cName = if (Is-PhpObject $target) { [string]$target.Class } elseif (Is-PhpStringValue $target) { (To-PhpText $target).TrimStart('\') } else {
                        Throw-PhpError 'TypeError' ('get_class_methods(): Argument #1 ($object_or_class) must be of type object|string, ' + (Get-PhpStrictUnionActualType $target) + ' given')
                    }
                    if ($phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                    if ($cName -ieq 'stdClass') { return (New-PhpArray) }
                    if (-not $state.Classes.ContainsKey($cName) -and -not $state.Interfaces.ContainsKey($cName) -and -not $state.Traits.ContainsKey($cName)) {
                        [void](Invoke-PhpAutoload $cName)
                    }
                    if ($state.Interfaces.ContainsKey($cName)) {
                        $out = New-PhpArray
                        $seen = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                        foreach ($iface in (Get-PhpInterfaceChain $cName)) {
                            foreach ($m in $iface.Methods.Values) {
                                if ($seen.Add([string]$m.Name)) { Set-PhpArrayItem $out $null (To-PhpBytes ([string]$m.Name)) $true }
                            }
                        }
                        return $out
                    }
                    if (-not $state.Classes.ContainsKey($cName)) { return $null }
                    $out = New-PhpArray
                    $seen = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    foreach ($cls in (Get-PhpClassChain $cName)) {
                        foreach ($m in $cls.Methods.Values) {
                            $visOk = Test-PhpVisibilityAllowed $m.Visibility $m.Owner 'method' $m.Name
                            if ($visOk -and $seen.Add([string]$m.Name)) {
                                Set-PhpArrayItem $out $null (To-PhpBytes ([string]$m.Name)) $true
                            }
                        }
                    }
                    return $out
                }
                'spl_object_hash' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('spl_object_hash() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $obj = $callArgs[0]; if (Is-PhpRefCell $obj) { $obj = $obj.Value }
                    if ($null -ne $obj -and $obj.PSObject.Properties['Id']) {
                        return (To-PhpBytes (('{0:x16}0000000000000000' -f [long]$obj.Id)))
                    }
                    Throw-PhpError 'TypeError' ('spl_object_hash(): Argument #1 ($object) must be of type object, ' + (Get-PhpStrictUnionActualType $obj) + ' given')
                }
                'spl_autoload_register' {
                    if ($callArgs.Count -gt 3) {
                        Throw-PhpError 'ArgumentCountError' ('spl_autoload_register() expects at most 3 arguments, ' + $callArgs.Count + ' given')
                    }
                    $cbArg = if ($callArgs.Count -ge 1) { $callArgs[0] } else { $null }
                    if (Is-PhpRefCell $cbArg) { $cbArg = $cbArg.Value }
                    if ($callArgs.Count -ge 2) {
                        $doThrow = $callArgs[1]; if (Is-PhpRefCell $doThrow) { $doThrow = $doThrow.Value }
                        if (-not (Is-Truthy $doThrow)) {
                            Write-PhpDiagnostic 8192 'spl_autoload_register(): Argument #2 ($do_throw) has been ignored since PHP 8.0, as spl_autoload_register() will always throw'
                        }
                    }
                    $prepend = if ($callArgs.Count -ge 3) { Is-Truthy $callArgs[2] } else { $false }
                    $toStore = $null
                    if ($null -eq $cbArg) {
                        $toStore = '__default_spl_autoload__'
                    } else {
                        $validCb = Assert-PhpValueCallable $cbArg 'spl_autoload_register'
                        if ($validCb -is [string] -and $validCb -ieq 'spl_autoload') {
                            $toStore = '__default_spl_autoload__'
                        } else {
                            $toStore = $validCb
                        }
                    }
                    for ($ai = $state.Autoloaders.Count - 1; $ai -ge 0; $ai--) {
                        $ex = $state.Autoloaders[$ai]
                        $same = $false
                        if ($ex -is [string] -and $toStore -is [string] -and $ex -ieq $toStore) { $same = $true }
                        elseif ([object]::ReferenceEquals($ex, $toStore)) { $same = $true }
                        elseif ((Is-PhpArray $ex) -and (Is-PhpArray $toStore)) {
                            $same = (Php-Equal $ex $toStore $true)
                        }
                        if ($same) {
                            if (-not $prepend) { return $true }
                            $state.Autoloaders.RemoveAt($ai)
                        }
                    }
                    if ($prepend) { $state.Autoloaders.Insert(0, $toStore) }
                    else { [void]$state.Autoloaders.Add($toStore) }
                    return $true
                }
                'spl_autoload_unregister' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('spl_autoload_unregister() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $cbArg = $callArgs[0]; if (Is-PhpRefCell $cbArg) { $cbArg = $cbArg.Value }
                    if ((Is-PhpStringValue $cbArg) -and (To-PhpText $cbArg) -ieq 'spl_autoload_call') {
                        $state.Autoloaders.Clear()
                        return $true
                    }
                    $found = $false
                    for ($ai = $state.Autoloaders.Count - 1; $ai -ge 0; $ai--) {
                        $ex = $state.Autoloaders[$ai]
                        $same = $false
                        if ($ex -eq '__default_spl_autoload__' -and (Is-PhpStringValue $cbArg) -and (To-PhpText $cbArg) -ieq 'spl_autoload') { $same = $true }
                        elseif ($ex -is [string] -and (Is-PhpStringValue $cbArg) -and $ex -ieq (To-PhpText $cbArg).TrimStart('\')) { $same = $true }
                        elseif ([object]::ReferenceEquals($ex, $cbArg)) { $same = $true }
                        elseif ((Is-PhpArray $ex) -and (Is-PhpArray $cbArg)) {
                            $e0 = Get-PhpArrayItem $ex 0; $e1 = To-PhpText (Get-PhpArrayItem $ex 1)
                            $c0 = Get-PhpArrayItem $cbArg 0; $c1 = To-PhpText (Get-PhpArrayItem $cbArg 1)
                            if ($e1 -ieq $c1) {
                                if ((Is-PhpObject $e0) -and (Is-PhpObject $c0) -and [object]::ReferenceEquals($e0, $c0)) { $same = $true }
                                elseif (($e0 -is [string] -or (Is-PhpStringValue $e0)) -and ($c0 -is [string] -or (Is-PhpStringValue $c0)) -and (To-PhpText $e0).TrimStart('\') -ieq (To-PhpText $c0).TrimStart('\')) { $same = $true }
                            }
                        }
                        if ($same) {
                            $state.Autoloaders.RemoveAt($ai)
                            $found = $true
                        }
                    }
                    return $found
                }
                'spl_autoload_functions' {
                    if ($callArgs.Count -ne 0) {
                        Throw-PhpError 'ArgumentCountError' ('spl_autoload_functions() expects exactly 0 arguments, ' + $callArgs.Count + ' given')
                    }
                    $out = New-PhpArray
                    foreach ($al in $state.Autoloaders) {
                        if ($al -eq '__default_spl_autoload__') {
                            Set-PhpArrayItem $out $null (To-PhpBytes 'spl_autoload') $true
                        } elseif ($al -is [string]) {
                            Set-PhpArrayItem $out $null (To-PhpBytes $al) $true
                        } else {
                            Set-PhpArrayItem $out $null (Copy-PhpValue $al) $true
                        }
                    }
                    return $out
                }
                'spl_autoload_call' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('spl_autoload_call() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $cName = (To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'spl_autoload_call' 1 'class')).TrimStart('\')
                    if ($state.Autoloaders.Count -eq 0) {
                        Invoke-PhpDefaultSplAutoload $cName
                        return $null
                    }
                    foreach ($loader in @($state.Autoloaders.ToArray())) {
                        if ($loader -eq '__default_spl_autoload__') {
                            Invoke-PhpDefaultSplAutoload $cName
                        } else {
                            [void](Invoke-PhpValueCallable $loader @((To-PhpBytes $cName)) '' (New-PhpInternalCallPolicy $false))
                        }
                        if ($state.Classes.ContainsKey($cName) -or $state.Interfaces.ContainsKey($cName) -or $state.Traits.ContainsKey($cName) -or $state.ClassAliases.ContainsKey($cName)) {
                            break
                        }
                    }
                    return $null
                }
                'spl_autoload' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ('spl_autoload() expects between 1 and 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $cName = (To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'spl_autoload' 1 'class')).TrimStart('\')
                    $exts = if ($callArgs.Count -eq 2 -and $null -ne $callArgs[1]) { To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'spl_autoload' 2 'file_extensions') } else { '' }
                    Invoke-PhpDefaultSplAutoload $cName $exts
                    return $null
                }
                'spl_autoload_extensions' {
                    if ($callArgs.Count -gt 1) {
                        Throw-PhpError 'ArgumentCountError' ('spl_autoload_extensions() expects at most 1 argument, ' + $callArgs.Count + ' given')
                    }
                    if ($callArgs.Count -eq 1 -and $null -ne $callArgs[0]) {
                        $state.AutoloadExtensions = To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'spl_autoload_extensions' 1 'file_extensions')
                    }
                    return (To-PhpBytes ([string]$state.AutoloadExtensions))
                }
                'get_object_vars' {
                    Assert-PhpStringBuiltinArity 'get_object_vars' $callArgs 1 1
                    $govArg = $callArgs[0]; if (Is-PhpRefCell $govArg) { $govArg = $govArg.Value }
                    if (-not (Is-PhpObject $govArg)) {
                        Throw-PhpError 'TypeError' ('get_object_vars(): Argument #1 ($object) must be of type object, ' + (Get-PhpBuiltinTypeName $govArg) + ' given')
                    }
                    $obj = $govArg
                    [void](Initialize-PhpLazyObject $obj)
                    $realObj = Resolve-PhpRealObject $obj
                    $out = New-PhpArray
                    $seenGovNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    $govEntries = Get-PhpObjectHookedEntries $realObj $true $true
                    $govRefCtx = $null
                    foreach ($entry in $govEntries) {
                        if (-not $entry.Present -or -not $seenGovNames.Add([string]$entry.Name)) { continue }
                        $govVal = $entry.Value
                        if (Is-PhpRefCell $govVal) {
                            if ($null -eq $govRefCtx) { $govRefCtx = New-PhpReferenceContext @($realObj) }
                            if ((Get-PhpRefCellCount $govRefCtx $govVal) -le 1) {
                                $govVal = Copy-PhpValue $govVal.Value
                            }
                        } elseif (Is-PhpArray $govVal) {
                            $govVal = Copy-PhpValue $govVal
                        }
                        Set-PhpArrayItem $out $entry.Name $govVal $false
                    }
                    return $out
                }
                'get_mangled_object_vars' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('get_mangled_object_vars() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $obj = $callArgs[0]; if (Is-PhpRefCell $obj) { $obj = $obj.Value }
                    if (-not (Is-PhpObject $obj)) {
                        Throw-PhpError 'TypeError' ('get_mangled_object_vars(): Argument #1 ($object) must be of type object, ' + (Get-PhpStrictUnionActualType $obj) + ' given')
                    }
                    return (Convert-PhpCast $obj 'array' $false)
                }
                'spl_object_id' {
                    Assert-PhpStringBuiltinArity 'spl_object_id' $callArgs 1 1
                    $obj = $callArgs[0]; if (Is-PhpRefCell $obj) { $obj = $obj.Value }
                    if ($null -ne $obj -and $obj.PSObject.Properties['Id']) { return [long]$obj.Id }
                    Throw-PhpError 'TypeError' ('spl_object_id(): Argument #1 ($object) must be of type object, ' + (Get-PhpBuiltinTypeName $obj) + ' given')
                }
                'var_export' {
                    Assert-PhpStringBuiltinArity 'var_export' $callArgs 1 2
                    $ret = if ($callArgs.Count -eq 2) { Is-Truthy $callArgs[1] } else { $false }
                    $escapeExportStr = {
                        param([string]$s)
                        $esc = "'" + $s.Replace('\', '\\').Replace("'", "\'") + "'"
                        return [regex]::Replace($esc, "\x00+", { param($m) "' . `"" + ('\0' * $m.Value.Length) + "`" . '" })
                    }
                    $formatExport = {
                        param($v, [string]$ind)
                        if (Is-PhpRefCell $v) { $v = $v.Value }
                        if ($null -eq $v) { return 'NULL' }
                        if ($v -is [bool]) { return $(if ($v) { 'true' } else { 'false' }) }
                        if ($v -is [long]) { return $v.ToString([Globalization.CultureInfo]::InvariantCulture) }
                        if ($v -is [double]) {
                            $fStr = Format-PhpFloat $v (Get-PhpSerializePrecision)
                            if (-not [double]::IsNaN($v) -and -not [double]::IsInfinity($v) -and $fStr.IndexOfAny([char[]]@('.','E','e')) -lt 0) {
                                $fStr += '.0'
                            }
                            return $fStr
                        }
                        if (Is-PhpStringValue $v) {
                            $s = To-PhpText $v
                            return (& $escapeExportStr $s)
                        }
                        if (Is-PhpArray $v) {
                            $sb = [Text.StringBuilder]::new()
                            [void]$sb.Append("array (`n")
                            foreach ($k in $v.Items.Keys) {
                                $kStr = if ($k.IsInteger) { $k.IntegerValue.ToString() } else { & $escapeExportStr (Get-PhpKeyHostText $k) }
                                $rawItem = $v.Items[$k]
                                if (Is-PhpRefCell $rawItem) { $rawItem = $rawItem.Value }
                                $vStr = & $formatExport $rawItem ($ind + '  ')
                                if ((Is-PhpObject $rawItem) -and $rawItem.PSObject.Properties['EnumCase'] -and -not [string]::IsNullOrEmpty([string]$rawItem.EnumCase)) {
                                    [void]$sb.Append($ind + '  ' + $kStr + " => `n" + $ind + '  ' + $vStr + ",`n")
                                } else {
                                    [void]$sb.Append($ind + '  ' + $kStr + ' => ' + $vStr + ",`n")
                                }
                            }
                            [void]$sb.Append($ind + ')')
                            return $sb.ToString()
                        }
                        if (Is-PhpObject $v) {
                            if ($v.PSObject.Properties['EnumCase'] -and -not [string]::IsNullOrEmpty([string]$v.EnumCase)) {
                                return ('\' + $v.Class + '::' + $v.EnumCase)
                            }
                            [void](Initialize-PhpLazyObject $v)
                            $realExport = Resolve-PhpRealObject $v
                            $osb = [Text.StringBuilder]::new()
                            if ($v.Class -eq 'stdClass') {
                                [void]$osb.Append("(object) array(`n")
                            } else {
                                [void]$osb.Append('\' + $v.Class + "::__set_state(array(`n")
                            }
                            if ($realExport.Class -cne 'SensitiveParameterValue') {
                            foreach ($pe in (Get-PhpObjectHookedEntries $realExport $false)) {
                                if (-not $pe.Present) { continue }
                                $pk = & $escapeExportStr ([string]$pe.Name)
                                $rawPv = $pe.Value
                                if (Is-PhpRefCell $rawPv) { $rawPv = $rawPv.Value }
                                $pvStr = & $formatExport $rawPv ($ind + '  ')
                                if (Is-PhpArray $rawPv) {
                                    [void]$osb.Append($ind + '   ' + $pk + " => `n" + $ind + '  ' + $pvStr + ",`n")
                                } else {
                                    [void]$osb.Append($ind + '   ' + $pk + ' => ' + $pvStr + ",`n")
                                }
                            }
                            }
                            if ($v.Class -eq 'stdClass') { [void]$osb.Append($ind + ')') }
                            else { [void]$osb.Append($ind + '))') }
                            return $osb.ToString()
                        }
                        return 'NULL'
                    }
                    $exported = To-PhpBytes (& $formatExport $callArgs[0] '')
                    if ($ret) { return $exported }
                    Write-PhpBytes $exported
                    return $null
                }
                'serialize' {
                    Assert-PhpStringBuiltinArity 'serialize' $callArgs 1 1
                    $savedSerBuiltin = $state.ActiveBuiltinFrame
                    if ($null -ne $savedSerBuiltin) { [void]$state.CallStack.Add($savedSerBuiltin); $state.ActiveBuiltinFrame = $null }
                    try {
                    $serState = @{
                        Seq = [long]0
                        ObjMap = [System.Collections.Generic.Dictionary[int,long]]::new()
                        RefMap = [System.Collections.Generic.Dictionary[int,long]]::new()
                        ArrActive = [System.Collections.Generic.Dictionary[int,long]]::new()
                    }
                    $outBuf = [AllPhp.ByteValues.PhpByteBuilder]::new()
                    $ser = {
                        param($v, [AllPhp.ByteValues.PhpByteBuilder]$buf)
                        $idxAssigned = $false
                        $myIdx = [long]0
                        if (Is-PhpRefCell $v) {
                            $rHid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($v)
                            if ($serState.RefMap.ContainsKey($rHid)) {
                                $buf.AppendUtf8('R:' + $serState.RefMap[$rHid] + ';')
                                return
                            }
                            $serState.Seq++
                            $myIdx = $serState.Seq
                            $serState.RefMap[$rHid] = $myIdx
                            $idxAssigned = $true
                            $v = $v.Value
                        }
                        if ($null -eq $v) {
                            if (-not $idxAssigned) { $serState.Seq++ }
                            $buf.AppendUtf8('N;')
                            return
                        }
                        if ($v -is [bool]) {
                            if (-not $idxAssigned) { $serState.Seq++ }
                            $buf.AppendUtf8('b:' + $(if ($v) { '1' } else { '0' }) + ';')
                            return
                        }
                        if ($v -is [long]) {
                            if (-not $idxAssigned) { $serState.Seq++ }
                            $buf.AppendUtf8('i:' + $v.ToString([Globalization.CultureInfo]::InvariantCulture) + ';')
                            return
                        }
                        if ($v -is [double]) {
                            if (-not $idxAssigned) { $serState.Seq++ }
                            $forceSciSer = ($state.Ini.ContainsKey('serialize_precision') -and ([string]$state.Ini['serialize_precision']).Trim() -ceq '0')
                            $buf.AppendUtf8('d:' + (Format-PhpFloat $v (Get-PhpSerializePrecision) $forceSciSer) + ';')
                            return
                        }
                        if (Is-PhpStringValue $v) {
                            if (-not $idxAssigned) { $serState.Seq++ }
                            $b = To-PhpBytes $v
                            $buf.AppendUtf8('s:' + $b.Length + ':"')
                            $buf.Append($b)
                            $buf.AppendUtf8('";')
                            return
                        }
                        if (Is-PhpArray $v) {
                            $aHid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($v.ReferenceBacking)
                            if ($serState.ArrActive.ContainsKey($aHid)) {
                                $buf.AppendUtf8('R:' + $serState.ArrActive[$aHid] + ';')
                                return
                            }
                            if (-not $idxAssigned) {
                                $serState.Seq++
                                $myIdx = $serState.Seq
                            }
                            $serState.ArrActive[$aHid] = $myIdx
                            try {
                                $buf.AppendUtf8('a:' + $v.Items.Count + ':{')
                                foreach ($k in $v.Items.Keys) {
                                    if ($k.IsInteger) {
                                        $buf.AppendUtf8('i:' + $k.IntegerValue + ';')
                                    } else {
                                        $buf.AppendUtf8('s:' + $k.BytesValue.Length + ':"')
                                        $buf.Append($k.BytesValue)
                                        $buf.AppendUtf8('";')
                                    }
                                    & $ser $v.Items[$k] $buf
                                }
                                $buf.AppendUtf8('}')
                                return
                            } finally {
                                [void]$serState.ArrActive.Remove($aHid)
                            }
                        }
                        if ($null -ne $v -and $v.PSObject.Properties['PhpType'] -and $v.PhpType -in @('closure','first_class_callable')) {
                            Throw-PhpError 'Exception' "Serialization of 'Closure' is not allowed"
                        }
                        if (Is-PhpObject $v) {
                            if ($v.Class -ceq 'SensitiveParameterValue') {
                                Throw-PhpError 'Exception' "Serialization of 'SensitiveParameterValue' is not allowed"
                            }
                            if ($v.Class -in @('Fiber','WeakReference','WeakMap','WeakMapIterator','Generator','Random\Engine\Secure','ReflectionClass','ReflectionObject','ReflectionMethod','ReflectionFunction','ReflectionProperty','ReflectionParameter','ReflectionNamedType','ReflectionUnionType','ReflectionIntersectionType','ReflectionClassConstant','ReflectionConstant','ReflectionAttribute','XMLParser')) {
                                Throw-PhpError 'Exception' ("Serialization of '" + $v.Class + "' is not allowed")
                            }
                            if ($v.Class -like '*@anonymous*') {
                                Throw-PhpError 'Exception' "Serialization of 'class@anonymous' is not allowed"
                            }
                            $oHid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($v)
                            if ($serState.ObjMap.ContainsKey($oHid)) {
                                $buf.AppendUtf8('r:' + $serState.ObjMap[$oHid] + ';')
                                return
                            }
                            if (-not $idxAssigned) {
                                $serState.Seq++
                                $myIdx = $serState.Seq
                            }
                            $serState.ObjMap[$oHid] = $myIdx
                            if ($v.PSObject.Properties['EnumCase'] -and -not [string]::IsNullOrEmpty([string]$v.EnumCase)) {
                                $eTag = $v.Class + ':' + $v.EnumCase
                                $eBytes = [Text.Encoding]::UTF8.GetBytes($eTag)
                                $buf.AppendUtf8('E:' + $eBytes.Length + ':"' + $eTag + '";')
                                return
                            }
                            if ($v.Class -ieq '__PHP_Incomplete_Class') {
                                $origCls = if ($v.Props.ContainsKey('__PHP_Incomplete_Class_Name')) { To-PhpText $v.Props['__PHP_Incomplete_Class_Name'] } else { '__PHP_Incomplete_Class' }
                                $cBytes = [Text.Encoding]::UTF8.GetBytes($origCls)
                                $innerBuf = [AllPhp.ByteValues.PhpByteBuilder]::new()
                                $cnt = 0
                                foreach ($pk in $v.Props.Keys) {
                                    if ($pk -ceq '__PHP_Incomplete_Class_Name') { continue }
                                    $kBytes = [Text.Encoding]::UTF8.GetBytes([string]$pk)
                                    $innerBuf.AppendUtf8('s:' + $kBytes.Length + ':"' + $pk + '";')
                                    & $ser $v.Props[$pk] $innerBuf
                                    $cnt++
                                }
                                $buf.AppendUtf8('O:' + $cBytes.Length + ':"' + $origCls + '":' + $cnt + ':{')
                                $buf.Append($innerBuf.ToPhpBytes())
                                $buf.AppendUtf8('}')
                                return
                            }
                            if ($v.Class -in @('Uri\Rfc3986\Uri','Uri\WhatWg\Url')) {
                                $uStr = if ($v.Class -ceq 'Uri\WhatWg\Url') { [string]$v.UriData.ascii_str } else { [string]$v.UriData.raw_str }
                                $uBytes = [Text.Encoding]::UTF8.GetBytes($uStr)
                                $cBytes = [Text.Encoding]::UTF8.GetBytes($v.Class)
                                $buf.AppendUtf8('O:' + $cBytes.Length + ':"' + $v.Class + '":2:{i:0;a:1:{s:3:"uri";s:' + $uBytes.Length + ':"' + $uStr + '";}i:1;a:0:{}}')
                                return
                            }
                            $serHook = Find-OptionalPhpMethod $v.Class '__serialize'
                            if ($null -ne $serHook) {
                                $sArr = Invoke-PhpMethod $v '__serialize' @()
                                if (-not (Is-PhpArray $sArr)) {
                                    Throw-PhpError 'TypeError' ($v.Class + '::__serialize() must return an array')
                                }
                                $cBytes = [Text.Encoding]::UTF8.GetBytes($v.Class)
                                $buf.AppendUtf8('O:' + $cBytes.Length + ':"' + $v.Class + '":' + $sArr.Items.Count + ':{')
                                foreach ($sk in $sArr.Items.Keys) {
                                    if ($sk.IsInteger) {
                                        $buf.AppendUtf8('i:' + $sk.IntegerValue + ';')
                                    } else {
                                        $buf.AppendUtf8('s:' + $sk.BytesValue.Length + ':"')
                                        $buf.Append($sk.BytesValue)
                                        $buf.AppendUtf8('";')
                                    }
                                    & $ser $sArr.Items[$sk] $buf
                                }
                                $buf.AppendUtf8('}')
                                return
                            }
                            if ($v.Class -ne 'stdClass' -and $state.PreludeLoaded -and (Test-PhpInstanceOf $v.Class 'Serializable')) {
                                $sRes = Invoke-PhpMethod $v 'serialize' @()
                                if ($null -eq $sRes) { $buf.AppendUtf8('N;'); return }
                                if (-not (Is-PhpStringValue $sRes)) {
                                    Throw-PhpError 'Exception' ($v.Class + '::serialize() must return a string or NULL')
                                }
                                $sBytes = To-PhpBytes $sRes
                                $cBytes = [Text.Encoding]::UTF8.GetBytes($v.Class)
                                $buf.AppendUtf8('C:' + $cBytes.Length + ':"' + $v.Class + '":' + $sBytes.Length + ':{')
                                $buf.Append($sBytes)
                                $buf.AppendUtf8('}')
                                return
                            }
                            $sleepHook = Find-OptionalPhpMethod $v.Class '__sleep'
                            if ($null -ne $sleepHook) {
                                $leafBeforeSleep = Resolve-PhpRealObject $v
                                $skipSerFlagSleep = ((Test-PhpIsUninitializedLazy $leafBeforeSleep) -and (($leafBeforeSleep.LazyState.Options -band 8) -ne 0))
                                $sleepArr = Invoke-PhpMethod $v '__sleep' @()
                                if (-not (Is-PhpArray $sleepArr)) {
                                    Write-PhpDiagnostic 2 'serialize(): __sleep should return an array only containing the names of instance-variables to serialize'
                                    $buf.AppendUtf8('N;')
                                    return
                                }
                                $serRealObj = Resolve-PhpRealObject $v
                                if ((Test-PhpIsUninitializedLazy $serRealObj) -and -not $skipSerFlagSleep) {
                                    foreach ($sk in $sleepArr.Items.Keys) {
                                        $rawSv = $sleepArr.Items[$sk]; if (Is-PhpRefCell $rawSv) { $rawSv = $rawSv.Value }
                                        $mName = To-PhpText $rawSv
                                        $declS = if ($serRealObj.Class -ne 'stdClass') { Find-PhpProperty $serRealObj.Class $mName $false } else { $null }
                                        if ($null -eq $declS -or $serRealObj.LazyState.LazyProps.Contains((Get-PhpLazySlotKeyForDeclared $serRealObj.Class $declS))) {
                                            [void](Initialize-PhpLazyObject $serRealObj)
                                            $serRealObj = Resolve-PhpRealObject $v
                                            break
                                        }
                                    }
                                }
                                $dumpEntries = Get-PhpObjectDumpEntries $serRealObj
                                $cBytes = [Text.Encoding]::UTF8.GetBytes($v.Class)
                                $innerBuf = [AllPhp.ByteValues.PhpByteBuilder]::new()
                                $writtenCnt = 0
                                foreach ($sk in $sleepArr.Items.Keys) {
                                    $rawSv = $sleepArr.Items[$sk]; if (Is-PhpRefCell $rawSv) { $rawSv = $rawSv.Value }
                                    $mName = To-PhpText $rawSv
                                    $matchedEntry = $null
                                    if ($mName.StartsWith([string][char]0)) {
                                        foreach ($de in $dumpEntries) {
                                            if (-not $de.Present) { continue }
                                            if ($de.Visibility -ceq 'private' -and $mName -ceq ([string][char]0 + $de.Owner + [char]0 + $de.Name)) {
                                                $matchedEntry = $de; break
                                            }
                                            if ($de.Visibility -ceq 'protected' -and $mName -ceq ([string][char]0 + '*' + [char]0 + $de.Name)) {
                                                $matchedEntry = $de; break
                                            }
                                        }
                                    }
                                    if ($null -eq $matchedEntry) {
                                        foreach ($de in $dumpEntries) {
                                            if (-not $de.Present) { continue }
                                            if ($de.Visibility -ceq 'private' -and (Test-PhpNameEqual $de.Owner $v.Class) -and $de.Name -ceq $mName) {
                                                $matchedEntry = $de; break
                                            }
                                        }
                                    }
                                    if ($null -eq $matchedEntry) {
                                        foreach ($de in $dumpEntries) {
                                            if (-not $de.Present) { continue }
                                            if ($de.Visibility -cne 'private' -and $de.Name -ceq $mName) {
                                                $matchedEntry = $de; break
                                            }
                                        }
                                    }
                                    if ($null -eq $matchedEntry) {
                                        $isDeclaredUninitProp = $false
                                        if ($serRealObj.Class -ne 'stdClass') {
                                            $declSl = Find-PhpProperty $serRealObj.Class $mName $false
                                            if ($null -ne $declSl) {
                                                if ($skipSerFlagSleep -and (Test-PhpIsUninitializedLazy $serRealObj) -and $serRealObj.LazyState.LazyProps.Contains((Get-PhpLazySlotKeyForDeclared $serRealObj.Class $declSl))) {
                                                    $isDeclaredUninitProp = $true
                                                } elseif (-not [string]::IsNullOrEmpty([string]$declSl.TypeName)) {
                                                    $isDeclaredUninitProp = $true
                                                }
                                            }
                                        }
                                        if (-not $isDeclaredUninitProp) {
                                            Write-PhpDiagnostic 2 ('serialize(): "' + $mName + '" returned as member variable from __sleep() but does not exist')
                                        }
                                        continue
                                    }
                                    $mKey = if ($matchedEntry.Visibility -ceq 'private') {
                                        [string][char]0 + $matchedEntry.Owner + [char]0 + $matchedEntry.Name
                                    } elseif ($matchedEntry.Visibility -ceq 'protected') {
                                        [string][char]0 + '*' + [char]0 + $matchedEntry.Name
                                    } else {
                                        $matchedEntry.Name
                                    }
                                    $mKeyBytes = [Text.Encoding]::UTF8.GetBytes($mKey)
                                    $innerBuf.AppendUtf8('s:' + $mKeyBytes.Length + ':"' + $mKey + '";')
                                    & $ser $matchedEntry.Value $innerBuf
                                    $writtenCnt++
                                }
                                $buf.AppendUtf8('O:' + $cBytes.Length + ':"' + $v.Class + '":' + $writtenCnt + ':{')
                                $buf.Append($innerBuf.ToPhpBytes())
                                $buf.AppendUtf8('}')
                                return
                            }
                            $leafSer = Resolve-PhpRealObject $v
                            if ((Test-PhpIsUninitializedLazy $leafSer) -and (($leafSer.LazyState.Options -band 8) -eq 0)) {
                                [void](Initialize-PhpLazyObject $leafSer)
                                $leafSer = Resolve-PhpRealObject $v
                            }
                            $dumpEntries = Get-PhpObjectDumpEntries $leafSer
                            $cBytes = [Text.Encoding]::UTF8.GetBytes($v.Class)
                            $innerBuf = [AllPhp.ByteValues.PhpByteBuilder]::new()
                            $writtenCnt = 0
                            foreach ($de in $dumpEntries) {
                                if (-not $de.Present) { continue }
                                $mKey = if ($de.Visibility -ceq 'private') {
                                    [string][char]0 + $de.Owner + [char]0 + $de.Name
                                } elseif ($de.Visibility -ceq 'protected') {
                                    [string][char]0 + '*' + [char]0 + $de.Name
                                } else {
                                    $de.Name
                                }
                                $mKeyBytes = [Text.Encoding]::UTF8.GetBytes($mKey)
                                $innerBuf.AppendUtf8('s:' + $mKeyBytes.Length + ':"' + $mKey + '";')
                                & $ser $de.Value $innerBuf
                                $writtenCnt++
                            }
                            $buf.AppendUtf8('O:' + $cBytes.Length + ':"' + $v.Class + '":' + $writtenCnt + ':{')
                            $buf.Append($innerBuf.ToPhpBytes())
                            $buf.AppendUtf8('}')
                            return
                        }
                        if (-not $idxAssigned) { $serState.Seq++ }
                        $buf.AppendUtf8('N;')
                    }
                    & $ser $callArgs[0] $outBuf
                    return $outBuf.ToPhpBytes()
                    } finally {
                        if ($null -ne $savedSerBuiltin) {
                            if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                            $state.ActiveBuiltinFrame = $savedSerBuiltin
                        }
                    }
                }
                'unserialize' {
                    Assert-PhpStringBuiltinArity 'unserialize' $callArgs 1 2
                    $rawPhpBytes = ConvertTo-PhpBuiltinBytes $callArgs[0] 'unserialize' 1 'data'
                    $rawBytes = $rawPhpBytes.ToArray()
                    $rawLen = $rawBytes.Length
                    if ($rawLen -eq 0) { return $false }
                    $savedUnserBuiltin = $state.ActiveBuiltinFrame
                    if ($null -ne $savedUnserBuiltin) { [void]$state.CallStack.Add($savedUnserBuiltin); $state.ActiveBuiltinFrame = $null }
                    try {
                    $unserFail = { param([int]$off) throw [System.FormatException]::new('ALLPHP_UNSER_ERR:' + $off) }
                    $uFindByte = {
                        param([byte]$bVal, [int]$from)
                        for ($fi = $from; $fi -lt $rawLen; $fi++) {
                            if ($rawBytes[$fi] -eq $bVal) { return $fi }
                        }
                        return -1
                    }
                    $uAsciiStr = {
                        param([int]$st, [int]$cnt)
                        if ($cnt -le 0) { return '' }
                        return [Text.Encoding]::ASCII.GetString($rawBytes, $st, $cnt)
                    }
                    $uUtf8Str = {
                        param([int]$st, [int]$cnt)
                        if ($cnt -le 0) { return '' }
                        return [Text.Encoding]::UTF8.GetString($rawBytes, $st, $cnt)
                    }
                    $uSliceBytes = {
                        param([int]$st, [int]$cnt)
                        if ($cnt -le 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                        $buf = [byte[]]::new($cnt)
                        [Array]::Copy($rawBytes, $st, $buf, 0, $cnt)
                        return [AllPhp.ByteValues.PhpBytes]::FromBytes($buf)
                    }
                    $script:unserPos = 0
                    $invokeUnserCallback = {
                        param([string]$missingClassName)
                        if ($state.Classes.ContainsKey($missingClassName)) { return }
                        $ucbRaw = if ($state.Ini.ContainsKey('unserialize_callback_func')) { ([string]$state.Ini['unserialize_callback_func']).Trim() } else { '' }
                        if ([string]::IsNullOrEmpty($ucbRaw)) { return }
                        $validatedUcb = $null
                        try {
                            $validatedUcb = Assert-PhpValueCallable $ucbRaw ''
                        } catch {
                            if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                            $ucbThrown = Get-PhpThrown $_
                            if ($null -ne $ucbThrown -and $ucbThrown.Class -ceq 'Error') {
                                Remove-PhpCaughtThrown $_
                                Write-PhpDiagnostic 2 ("unserialize(): defined ($ucbRaw) was not found")
                                return
                            }
                            throw
                        }
                        [void](Invoke-PhpValueCallable $validatedUcb @((To-PhpBytes $missingClassName)) '' (New-PhpInternalCallPolicy) $true)
                    }
                    $unserRefs = [System.Collections.Generic.List[object]]::new()
                    [void]$unserRefs.Add($null)
                    $unserRefCells = [System.Collections.Generic.Dictionary[int,object]]::new()
                    $delayedUnserHooks = [System.Collections.Generic.List[object]]::new()
                    $unser = {
                        param([bool]$track = $true)
                        if ($script:unserPos -ge $rawLen) { & $unserFail $rawLen }
                        $tag = [char]$rawBytes[$script:unserPos]
                        if ($tag -ceq 'N') {
                            if ($script:unserPos + 2 -gt $rawLen -or $rawBytes[$script:unserPos + 1] -ne 59) { & $unserFail $script:unserPos }
                            $script:unserPos += 2
                            if ($track) { [void]$unserRefs.Add($null) }
                            return $null
                        }
                        if ($tag -ceq 'b') {
                            if ($script:unserPos + 4 -gt $rawLen -or $rawBytes[$script:unserPos + 1] -ne 58 -or $rawBytes[$script:unserPos + 3] -ne 59) { & $unserFail $script:unserPos }
                            $val = ($rawBytes[$script:unserPos + 2] -eq 49)
                            $script:unserPos += 4
                            if ($track) { [void]$unserRefs.Add($val) }
                            return $val
                        }
                        if ($tag -ceq 'i') {
                            if ($script:unserPos + 2 -gt $rawLen -or $rawBytes[$script:unserPos + 1] -ne 58) { & $unserFail $script:unserPos }
                            $semi = & $uFindByte 59 ($script:unserPos + 2)
                            if ($semi -lt 0) { & $unserFail $rawLen }
                            [long]$num = 0
                            if (-not [long]::TryParse((& $uAsciiStr ($script:unserPos + 2) ($semi - ($script:unserPos + 2))), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$num)) { & $unserFail $script:unserPos }
                            $script:unserPos = $semi + 1
                            if ($track) { [void]$unserRefs.Add($num) }
                            return $num
                        }
                        if ($tag -ceq 'd') {
                            if ($script:unserPos + 2 -gt $rawLen -or $rawBytes[$script:unserPos + 1] -ne 58) { & $unserFail $script:unserPos }
                            $semi = & $uFindByte 59 ($script:unserPos + 2)
                            if ($semi -lt 0) { & $unserFail $rawLen }
                            $dSub = & $uAsciiStr ($script:unserPos + 2) ($semi - ($script:unserPos + 2))
                            $num = if ($dSub -ceq 'INF') { [double]::PositiveInfinity } elseif ($dSub -ceq '-INF') { [double]::NegativeInfinity } elseif ($dSub -ceq 'NAN') { [double]::NaN } else { Parse-PhpExactFloat $dSub }
                            $script:unserPos = $semi + 1
                            if ($track) { [void]$unserRefs.Add($num) }
                            return $num
                        }
                        if ($tag -ceq 's') {
                            if ($script:unserPos + 2 -gt $rawLen -or $rawBytes[$script:unserPos + 1] -ne 58) { & $unserFail $script:unserPos }
                            $colon = & $uFindByte 58 ($script:unserPos + 2)
                            if ($colon -lt 0) { & $unserFail $rawLen }
                            [int]$len = 0
                            if (-not [int]::TryParse((& $uAsciiStr ($script:unserPos + 2) ($colon - ($script:unserPos + 2))), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$len) -or $len -lt 0) { & $unserFail $script:unserPos }
                            $start = $colon + 2
                            if ($start + $len + 2 -gt $rawLen) { & $unserFail $rawLen }
                            $val = & $uSliceBytes $start $len
                            $script:unserPos = $start + $len + 2
                            if ($track) { [void]$unserRefs.Add($val) }
                            return $val
                        }
                        if ($tag -ceq 'r') {
                            if ($script:unserPos + 2 -gt $rawLen -or $rawBytes[$script:unserPos + 1] -ne 58) { & $unserFail $script:unserPos }
                            $semi = & $uFindByte 59 ($script:unserPos + 2)
                            if ($semi -lt 0) { & $unserFail $rawLen }
                            [int]$refIdx = 0
                            if (-not [int]::TryParse((& $uAsciiStr ($script:unserPos + 2) ($semi - ($script:unserPos + 2))), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$refIdx)) { & $unserFail $script:unserPos }
                            $script:unserPos = $semi + 1
                            $rTarget = if ($refIdx -gt 0 -and $refIdx -lt $unserRefs.Count) { $unserRefs[$refIdx] } else { $null }
                            if (Is-PhpRefCell $rTarget) { $rTarget = $rTarget.Value }
                            if (Is-PhpArray $rTarget) { return (Copy-PhpValue $rTarget) }
                            return $rTarget
                        }
                        if ($tag -ceq 'R') {
                            if ($script:unserPos + 2 -gt $rawLen -or $rawBytes[$script:unserPos + 1] -ne 58) { & $unserFail $script:unserPos }
                            $semi = & $uFindByte 59 ($script:unserPos + 2)
                            if ($semi -lt 0) { & $unserFail $rawLen }
                            [int]$refIdx = 0
                            if (-not [int]::TryParse((& $uAsciiStr ($script:unserPos + 2) ($semi - ($script:unserPos + 2))), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$refIdx)) { & $unserFail $script:unserPos }
                            $script:unserPos = $semi + 1
                            if (-not $unserRefCells.ContainsKey($refIdx)) {
                                $rTarget = if ($refIdx -gt 0 -and $refIdx -lt $unserRefs.Count) { $unserRefs[$refIdx] } else { $null }
                                $newRc = if (Is-PhpRefCell $rTarget) { $rTarget } else { [pscustomobject]@{ PhpType='refcell'; Value=$rTarget } }
                                $unserRefCells[$refIdx] = $newRc
                            }
                            return $unserRefCells[$refIdx]
                        }
                        if ($tag -ceq 'E') {
                            $eStartOff = $script:unserPos
                            if ($script:unserPos + 2 -gt $rawLen -or $rawBytes[$script:unserPos + 1] -ne 58) { & $unserFail $eStartOff }
                            $colon = & $uFindByte 58 ($script:unserPos + 2)
                            if ($colon -lt 0) { & $unserFail $rawLen }
                            [int]$len = 0
                            if (-not [int]::TryParse((& $uAsciiStr ($script:unserPos + 2) ($colon - ($script:unserPos + 2))), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$len) -or $len -lt 0) { & $unserFail $eStartOff }
                            $start = $colon + 2
                            if ($start + $len + 2 -gt $rawLen) { & $unserFail $rawLen }
                            $eTag = & $uUtf8Str $start $len
                            $script:unserPos = $start + $len + 2
                            $sp = $eTag.IndexOf(':')
                            if ($sp -lt 0) {
                                Write-PhpDiagnostic 2 ("unserialize(): Invalid enum name '" + $eTag + "' (missing colon)")
                                Write-PhpDiagnostic 2 ('unserialize(): Error at offset ' + $eStartOff + ' of ' + $rawLen + ' bytes')
                                return $false
                            }
                            $eCls = $eTag.Substring(0, $sp)
                            $eCase = $eTag.Substring($sp + 1)
                            if (-not $state.Classes.ContainsKey($eCls) -and -not $state.Interfaces.ContainsKey($eCls) -and -not $state.Traits.ContainsKey($eCls)) {
                                [void](Invoke-PhpAutoload $eCls)
                            }
                            if (-not $state.Classes.ContainsKey($eCls) -or -not ($state.Classes[$eCls].PSObject.Properties['Enum'] -and [bool]$state.Classes[$eCls].Enum)) {
                                Write-PhpDiagnostic 2 ("unserialize(): Class '" + $eCls + "' is not an enum")
                                Write-PhpDiagnostic 2 ('unserialize(): Error at offset ' + $eStartOff + ' of ' + $rawLen + ' bytes')
                                return $false
                            }
                            $eObj = $state.Classes[$eCls]
                            Ensure-PhpEnumCasesInitialized $eObj
                            if (-not $eObj.Constants.ContainsKey($eCase)) {
                                Write-PhpDiagnostic 2 ('unserialize(): Undefined constant ' + (Format-PhpClassDisplayName $eCls) + '::' + $eCase)
                                Write-PhpDiagnostic 2 ('unserialize(): Error at offset ' + $script:unserPos + ' of ' + $rawLen + ' bytes')
                                return $false
                            }
                            $eEntry = $eObj.Constants[$eCase]
                            if (-not ($eEntry.PSObject.Properties['IsEnumCase'] -and [bool]$eEntry.IsEnumCase)) {
                                Write-PhpDiagnostic 2 ('unserialize(): ' + (Format-PhpClassDisplayName $eCls) + '::' + $eCase + ' is not an enum case')
                                Write-PhpDiagnostic 2 ('unserialize(): Error at offset ' + $script:unserPos + ' of ' + $rawLen + ' bytes')
                                return $false
                            }
                            $eVal = Evaluate-PhpLazyConstantEntry $eEntry $eCase
                            if (-not (Is-PhpObject $eVal) -or -not $eVal.PSObject.Properties['EnumCase']) {
                                Write-PhpDiagnostic 2 ('unserialize(): Error at offset ' + $script:unserPos + ' of ' + $rawLen + ' bytes')
                                return $false
                            }
                            Ensure-PhpEnumCaseId $eVal
                            if ($track) { [void]$unserRefs.Add($eVal) }
                            return $eVal
                        }
                        if ($tag -ceq 'a') {
                            if ($script:unserPos + 2 -gt $rawLen -or $rawBytes[$script:unserPos + 1] -ne 58) { & $unserFail $script:unserPos }
                            $colon = & $uFindByte 58 ($script:unserPos + 2)
                            if ($colon -lt 0) { & $unserFail $rawLen }
                            [int]$cnt = 0
                            if (-not [int]::TryParse((& $uAsciiStr ($script:unserPos + 2) ($colon - ($script:unserPos + 2))), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$cnt) -or $cnt -lt 0) { & $unserFail $script:unserPos }
                            if ($colon + 2 -gt $rawLen -or $rawBytes[$colon + 1] -ne 123) { & $unserFail ($colon + 1) }
                            if ($cnt -gt 0 -and $state.MemoryLimitBytes -ge 0 -and ($cnt -gt 1024 -or $rawLen -ge 1024)) {
                                $aAllocSz = [Math]::Max([long]320, [long]$cnt * 128)
                                Add-PhpMemoryAllocation $aAllocSz
                            }
                            $script:unserPos = $colon + 2
                            $arr = New-PhpArray
                            if ($track) { [void]$unserRefs.Add($arr) }
                            for ($i = 0; $i -lt $cnt; $i++) {
                                $k = & $unser $false
                                $v = & $unser $true
                                $kObj = To-PhpKey $k
                                if ($kObj.IsInteger) { Update-PhpNextIndex $arr ([long]$kObj.IntegerValue) }
                                $arr.Items[$kObj] = $v
                                if (Is-PhpRefCell $v) {
                                    $arr.ReferenceCellsKnownAbsent = $false
                                    Register-PhpTrackedArray $arr
                                }
                                Add-PhpTraversalEntry $arr $kObj
                            }
                            if ($script:unserPos -ge $rawLen -or $rawBytes[$script:unserPos] -ne 125) {
                                & $unserFail $(if ($script:unserPos -ge $rawLen) { $rawLen } else { $script:unserPos })
                            }
                            $script:unserPos++
                            return $arr
                        }
                        if ($tag -ceq 'C') {
                            if ($script:unserPos + 2 -gt $rawLen -or $rawBytes[$script:unserPos + 1] -ne 58) { & $unserFail $script:unserPos }
                            $colon1 = & $uFindByte 58 ($script:unserPos + 2)
                            if ($colon1 -lt 0) { & $unserFail $rawLen }
                            [int]$cLen = 0
                            if (-not [int]::TryParse((& $uAsciiStr ($script:unserPos + 2) ($colon1 - ($script:unserPos + 2))), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$cLen) -or $cLen -lt 0) { & $unserFail $script:unserPos }
                            if ($colon1 + 2 + $cLen + 2 -gt $rawLen) { & $unserFail $rawLen }
                            $cName = & $uUtf8Str ($colon1 + 2) $cLen
                            if ($state.MemoryLimitBytes -ge 0 -and $cName.Length -gt 65536) {
                                Add-PhpMemoryAllocation ([long]$cName.Length)
                                if ($cName -cne $cName.ToLowerInvariant()) {
                                    Add-PhpMemoryAllocation ([long]$cName.Length)
                                }
                            }
                            $colon2Start = $colon1 + 2 + $cLen + 2
                            $colon2 = & $uFindByte 58 $colon2Start
                            if ($colon2 -lt 0) { & $unserFail $rawLen }
                            [int]$pLen = 0
                            if (-not [int]::TryParse((& $uAsciiStr $colon2Start ($colon2 - $colon2Start)), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$pLen) -or $pLen -lt 0) { & $unserFail $colon2Start }
                            $pStart = $colon2 + 2
                            if ($pStart + $pLen + 1 -gt $rawLen) { & $unserFail $rawLen }
                            $payloadBytes = & $uSliceBytes $pStart $pLen
                            $script:unserPos = $pStart + $pLen + 1
                            if ($phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                            if ($cName -in @('WeakReference','WeakMap','WeakMapIterator','Closure','Generator','XMLParser')) {
                                Throw-PhpError 'Exception' ("Unserialization of '" + $cName + "' is not allowed")
                            }
                            if (-not $state.Classes.ContainsKey($cName)) {
                                [void](Invoke-PhpAutoload $cName)
                                & $invokeUnserCallback $cName
                            }
                            if ($state.Classes.ContainsKey($cName)) {
                                Ensure-PhpPrelude
                                $chain = Get-PhpClassChain $cName
                                $inst = [pscustomobject]@{
                                    PhpType='object'; Id=(New-PhpObjectId); Class=[string]$state.Classes[$cName].Name
                                    Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                    PrivateProps=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                    UnsetProps=[System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                                }
                                if ($track) { [void]$unserRefs.Add($inst) }
                                if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($inst) }
                                Initialize-PhpObjectProperties $inst $chain $false
                                if ($state.PreludeLoaded -and (Test-PhpInstanceOf $inst.Class 'SplDoublyLinkedList')) {
                                    $payloadEnd = $pStart + $pLen
                                    $savedUnserPos = $script:unserPos
                                    $script:unserPos = $pStart
                                    $dllFlags = & $unser $false
                                    $dllList = New-PhpArray
                                    while ($script:unserPos -lt $payloadEnd -and $rawBytes[$script:unserPos] -eq 58) {
                                        $script:unserPos++
                                        $dllEl = & $unser $true
                                        if (Is-PhpRefCell $dllEl) {
                                            $dKey = Allocate-PhpAppendKey $dllList
                                            if ($dKey.IsInteger) { Update-PhpNextIndex $dllList ([long]$dKey.IntegerValue) }
                                            $dllList.Items[$dKey] = $dllEl
                                            $dllList.ReferenceCellsKnownAbsent = $false
                                            Add-PhpTraversalEntry $dllList $dKey
                                            Register-PhpTrackedArray $dllList
                                        } else {
                                            Set-PhpArrayItem $dllList $null $dllEl $true
                                        }
                                    }
                                    $script:unserPos = $savedUnserPos
                                    Register-PhpTrackedArray $dllList
                                    if (Test-PhpNameEqual $inst.Class 'SplDoublyLinkedList') {
                                        $inst.Props['flags'] = [long]$dllFlags
                                        $inst.Props['dllist'] = $dllList
                                    } else {
                                        $inst.PrivateProps['SplDoublyLinkedList::flags'] = [long]$dllFlags
                                        $inst.PrivateProps['SplDoublyLinkedList::dllist'] = $dllList
                                    }
                                } else {
                                    [void](Invoke-PhpMethod $inst 'unserialize' @($payloadBytes))
                                }
                                if ($null -ne (Find-OptionalPhpMethod $inst.Class '__destruct')) {
                                    $inst | Add-Member -NotePropertyName Destructed -NotePropertyValue $false -Force
                                    [void]$state.LiveObjects.Add($inst)
                                }
                                return $inst
                            }
                            Ensure-PhpPrelude
                            $inc = [pscustomobject]@{
                                PhpType='object'; Id=(New-PhpObjectId); Class='__PHP_Incomplete_Class'
                                Props=[System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
                            }
                            if ($track) { [void]$unserRefs.Add($inc) }
                            $inc.Props['__PHP_Incomplete_Class_Name'] = To-PhpBytes $cName
                            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($inc) }
                            return $inc
                        }
                        if ($tag -ceq 'O') {
                            if ($script:unserPos + 2 -gt $rawLen -or $rawBytes[$script:unserPos + 1] -ne 58) { & $unserFail $script:unserPos }
                            $colon1 = & $uFindByte 58 ($script:unserPos + 2)
                            if ($colon1 -lt 0) { & $unserFail $rawLen }
                            [int]$cLen = 0
                            if (-not [int]::TryParse((& $uAsciiStr ($script:unserPos + 2) ($colon1 - ($script:unserPos + 2))), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$cLen) -or $cLen -lt 0) { & $unserFail $script:unserPos }
                            if ($colon1 + 2 + $cLen + 2 -ge $rawLen) { & $unserFail $rawLen }
                            $cName = & $uUtf8Str ($colon1 + 2) $cLen
                            if ($state.MemoryLimitBytes -ge 0 -and $cName.Length -gt 65536) {
                                Add-PhpMemoryAllocation ([long]$cName.Length)
                                if ($cName -cne $cName.ToLowerInvariant()) {
                                    Add-PhpMemoryAllocation ([long]$cName.Length)
                                }
                            }
                            $colon2Start = $colon1 + 2 + $cLen + 2
                            $colon2 = & $uFindByte 58 $colon2Start
                            if ($colon2 -lt 0) { & $unserFail $rawLen }
                            [int]$pCnt = 0
                            if (-not [int]::TryParse((& $uAsciiStr $colon2Start ($colon2 - $colon2Start)), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$pCnt) -or $pCnt -lt 0) { & $unserFail $colon2Start }
                            if ($colon2 + 2 -gt $rawLen -or $rawBytes[$colon2 + 1] -ne 123) { & $unserFail ($colon2 + 1) }
                            if ($state.MemoryLimitBytes -ge 0 -and ($pCnt -gt 1024 -or $rawLen -ge 1024)) {
                                $oAllocSz = if ($pCnt -gt 0) { [long]$pCnt * 128 } else { [long]64 }
                                Add-PhpMemoryAllocation $oAllocSz
                            }
                            $script:unserPos = $colon2 + 2
                            if ($phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                            if ($cName -in @('WeakReference','WeakMap','WeakMapIterator','Closure','Generator','XMLParser')) {
                                Throw-PhpError 'Exception' ("Unserialization of '" + $cName + "' is not allowed")
                            }
                            if ($cName -ine 'stdClass' -and $cName -notin @('Uri\Rfc3986\Uri','Uri\WhatWg\Url') -and -not $state.Classes.ContainsKey($cName)) {
                                [void](Invoke-PhpAutoload $cName)
                                & $invokeUnserCallback $cName
                            }
                            $preObj = $null
                            $preSlotIdx = -1
                            $unserHookPre = $null
                            $preChain = $null
                            $preRealCls = ''
                            if ($cName -ieq 'stdClass') {
                                $preObj = New-PhpStdObject
                                if ($track) { [void]$unserRefs.Add($preObj) }
                            } elseif ($cName -notin @('Uri\Rfc3986\Uri','Uri\WhatWg\Url') -and $state.Classes.ContainsKey($cName)) {
                                $preRealCls = [string]$state.Classes[$cName].Name
                                $preChain = Get-PhpClassChain $preRealCls
                                $unserHookPre = Find-OptionalPhpMethod $preRealCls '__unserialize'
                                if ($null -eq $unserHookPre) {
                                    $preObj = [pscustomobject]@{
                                        PhpType='object'; Id=(New-PhpObjectId); Class=$preRealCls
                                        Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                        PrivateProps=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                        UnsetProps=[System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                                    }
                                    if ($track) { [void]$unserRefs.Add($preObj) }
                                    if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($preObj) }
                                    Initialize-PhpObjectProperties $preObj $preChain $false
                                } elseif ($track) {
                                    $preSlotIdx = $unserRefs.Count
                                    [void]$unserRefs.Add($null)
                                }
                            } elseif ($track) {
                                $preSlotIdx = $unserRefs.Count
                                [void]$unserRefs.Add($null)
                            }
                            $pArr = New-PhpArray
                            $pValOffsets = [System.Collections.Generic.List[int]]::new()
                            $pPropEntries = [System.Collections.Generic.List[object]]::new()
                            for ($oi = 0; $oi -lt $pCnt; $oi++) {
                                $ok = & $unser $false
                                $valOff = $script:unserPos
                                $ov = & $unser $true
                                if (Is-PhpRefCell $ov) {
                                    $kObj = To-PhpKey $ok
                                    if ($kObj.IsInteger) { Update-PhpNextIndex $pArr ([long]$kObj.IntegerValue) }
                                    $pArr.Items[$kObj] = $ov
                                    $pArr.ReferenceCellsKnownAbsent = $false
                                    Add-PhpTraversalEntry $pArr $kObj
                                } else {
                                    Set-PhpArrayItem $pArr $ok $ov $false
                                }
                                [void]$pValOffsets.Add($valOff)
                                [void]$pPropEntries.Add([pscustomobject]@{ Key=$ok; Val=$ov; Offset=$valOff })
                            }
                            if ($script:unserPos -ge $rawLen -or $rawBytes[$script:unserPos] -ne 125) {
                                & $unserFail $(if ($script:unserPos -ge $rawLen) { $rawLen } else { $script:unserPos })
                            }
                            $script:unserPos++
                            if ($phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                            if ($cName -in @('Uri\Rfc3986\Uri','Uri\WhatWg\Url')) {
                                $uObj = [pscustomobject]@{
                                    PhpType = 'object'; Id = (New-PhpObjectId); Class = $cName
                                    Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                    PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                    UnsetProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                                }
                                if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($uObj) }
                                if ($preSlotIdx -ge 0) { $unserRefs[$preSlotIdx] = $uObj }
                                Restore-PhpUriFromSerializedData $uObj $cName $pArr
                                return $uObj
                            }
                            if ($cName -ieq 'stdClass') {
                                foreach ($pEntry in $pPropEntries) {
                                    $pkStr = Get-PhpHostText (To-PhpBytes $pEntry.Key)
                                    $preObj.Props[$pkStr] = if (Is-PhpRefCell $pEntry.Val) { $pEntry.Val } else { Copy-PhpValue $pEntry.Val }
                                }
                                return $preObj
                            }
                            if ($null -ne $preObj) {
                                $inst = $preObj
                                $realCls = $preRealCls
                                $chain = $preChain
                                foreach ($pEntry in $pPropEntries) {
                                    $rawKeyStr = Get-PhpHostText (To-PhpBytes $pEntry.Key)
                                    $uVal = if (Is-PhpRefCell $pEntry.Val) { $pEntry.Val } else { Copy-PhpValue $pEntry.Val }
                                    $uDecl = $null
                                    if ($rawKeyStr.Length -ge 3 -and $rawKeyStr[0] -ceq [char]0) {
                                        $secNul = $rawKeyStr.IndexOf([char]0, 1)
                                        if ($secNul -gt 1) {
                                            $mOwner = $rawKeyStr.Substring(1, $secNul - 1)
                                            $mProp = $rawKeyStr.Substring($secNul + 1)
                                            if ($mOwner -ceq '*') {
                                                $uDecl = Find-PhpProperty $realCls $mProp $false
                                            } elseif ($state.Classes.ContainsKey($mOwner)) {
                                                foreach ($op in $state.Classes[$mOwner].Properties) {
                                                    if (-not $op.Static -and (Test-PhpRawNameEqual $op.Name $mProp)) { $uDecl = $op; break }
                                                }
                                            }
                                            if ($null -ne $uDecl -and (Test-PhpPropertyIsVirtual $uDecl)) {
                                                Write-PhpDiagnostic 2 ('unserialize(): Cannot unserialize value for virtual property ' + (Format-PhpClassDisplayName $uDecl.Owner) + '::$' + $uDecl.Name)
                                                Write-PhpDiagnostic 2 ('unserialize(): Error at offset ' + $pEntry.Offset + ' of ' + $rawLen + ' bytes')
                                                return $false
                                            }
                                            if ($null -ne $uDecl -and -not [string]::IsNullOrEmpty([string]$uDecl.TypeName)) {
                                                $rawUCheck = if (Is-PhpRefCell $uVal) { $uVal.Value } else { $uVal }
                                                $typedUVal = Convert-PhpTypedValue $rawUCheck ([string]$uDecl.TypeName) ('property ' + $uDecl.Name) $false (New-PhpPropertyTypedContext $uDecl)
                                                if (Is-PhpRefCell $uVal) { $uVal.Value = $typedUVal } else { $uVal = $typedUVal }
                                            }
                                            if ($mOwner -ceq '*') {
                                                $inst.Props[$mProp] = $uVal
                                            } else {
                                                $ownerIdx = -1
                                                for ($ci = 0; $ci -lt $chain.Count; $ci++) {
                                                    if (Test-PhpNameEqual $chain[$ci].Name $mOwner) { $ownerIdx = $ci; break }
                                                }
                                                if ($ownerIdx -gt 0 -or ($ownerIdx -eq 0 -and (Test-PhpPrivateShadowed $chain 0 $mProp))) {
                                                    $inst.PrivateProps[$mOwner + '::' + $mProp] = $uVal
                                                } else {
                                                    $inst.Props[$mProp] = $uVal
                                                }
                                            }
                                            continue
                                        }
                                    }
                                    $uDecl = Find-PhpProperty $realCls $rawKeyStr $false
                                    if ($null -ne $uDecl -and (Test-PhpPropertyIsVirtual $uDecl)) {
                                        Write-PhpDiagnostic 2 ('unserialize(): Cannot unserialize value for virtual property ' + (Format-PhpClassDisplayName $uDecl.Owner) + '::$' + $uDecl.Name)
                                        Write-PhpDiagnostic 2 ('unserialize(): Error at offset ' + $pEntry.Offset + ' of ' + $rawLen + ' bytes')
                                        return $false
                                    }
                                    if ($null -ne $uDecl -and -not [string]::IsNullOrEmpty([string]$uDecl.TypeName)) {
                                        $rawUCheck = if (Is-PhpRefCell $uVal) { $uVal.Value } else { $uVal }
                                        $typedUVal = Convert-PhpTypedValue $rawUCheck ([string]$uDecl.TypeName) ('property ' + $uDecl.Name) $false (New-PhpPropertyTypedContext $uDecl)
                                        if (Is-PhpRefCell $uVal) { $uVal.Value = $typedUVal } else { $uVal = $typedUVal }
                                    }
                                    if ($null -eq $uDecl -and -not $inst.Props.ContainsKey($rawKeyStr) -and $state.Classes.ContainsKey($realCls) -and [bool]$state.Classes[$realCls].Readonly) {
                                        Throw-PhpError 'Error' ('Cannot create dynamic property ' + (Format-PhpClassDisplayName $realCls) + '::$' + $rawKeyStr) 'ALL PHP: Cannot create dynamic property on readonly class'
                                    }
                                    if ($null -eq $uDecl -and -not $inst.Props.ContainsKey($rawKeyStr) -and $isCli -and -not (Test-PhpInstanceOf $realCls 'stdClass')) {
                                        $allowsDynUnser = $false
                                        foreach ($uChainCls in $chain) {
                                            if ($uChainCls.PSObject.Properties['Attributes'] -and $null -ne $uChainCls.Attributes) {
                                                foreach ($uca in @($uChainCls.Attributes)) {
                                                    if (Test-PhpNameEqual ([string]$uca.Name).TrimStart([char]92) 'AllowDynamicProperties') {
                                                        $allowsDynUnser = $true; break
                                                    }
                                                }
                                            }
                                            if ($allowsDynUnser) { break }
                                        }
                                        if (-not $allowsDynUnser) {
                                            Write-PhpDiagnostic 8192 ('Creation of dynamic property ' + (Format-PhpClassDisplayName $realCls) + '::$' + $rawKeyStr + ' is deprecated')
                                        }
                                    }
                                    $inst.Props[$rawKeyStr] = $uVal
                                }
                                $wakeupHook = Find-OptionalPhpMethod $realCls '__wakeup'
                                if ($null -ne $wakeupHook) {
                                    [void]$delayedUnserHooks.Add([pscustomobject]@{ Kind='wakeup'; Inst=$inst; Arg=$null })
                                }
                                if ($null -ne (Find-OptionalPhpMethod $realCls '__destruct')) {
                                    $inst | Add-Member -NotePropertyName Destructed -NotePropertyValue $false -Force
                                    [void]$state.LiveObjects.Add($inst)
                                }
                                return $inst
                            }
                            if ($state.Classes.ContainsKey($cName)) {
                                $realCls = $preRealCls
                                $chain = $preChain
                                $inst = [pscustomobject]@{
                                    PhpType='object'; Id=(New-PhpObjectId); Class=$realCls
                                    Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                    PrivateProps=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                    UnsetProps=[System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                                }
                                if ($preSlotIdx -ge 0) { $unserRefs[$preSlotIdx] = $inst }
                                if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($inst) }
                                Initialize-PhpObjectProperties $inst $chain $false
                                [void]$delayedUnserHooks.Add([pscustomobject]@{ Kind='unserialize'; Inst=$inst; Arg=$pArr })
                                if ($null -ne (Find-OptionalPhpMethod $realCls '__destruct')) {
                                    $inst | Add-Member -NotePropertyName Destructed -NotePropertyValue $false -Force
                                    [void]$state.LiveObjects.Add($inst)
                                }
                                return $inst
                            }
                            Ensure-PhpPrelude
                            $inc = [pscustomobject]@{
                                PhpType='object'; Id=(New-PhpObjectId); Class='__PHP_Incomplete_Class'
                                Props=[System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
                            }
                            if ($preSlotIdx -ge 0) { $unserRefs[$preSlotIdx] = $inc }
                            $inc.Props['__PHP_Incomplete_Class_Name'] = To-PhpBytes $cName
                            foreach ($pEntry in $pPropEntries) {
                                $inc.Props[(Get-PhpHostText (To-PhpBytes $pEntry.Key))] = if (Is-PhpRefCell $pEntry.Val) { $pEntry.Val } else { Copy-PhpValue $pEntry.Val }
                            }
                            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($inc) }
                            return $inc
                        }
                        & $unserFail $script:unserPos
                    }
                    try {
                        $uRootVal = (& $unser)
                        if ($delayedUnserHooks.Count -gt 0) {
                            foreach ($dHook in $delayedUnserHooks) {
                                if ($dHook.Kind -ceq 'wakeup') {
                                    [void](Invoke-PhpMethod $dHook.Inst '__wakeup' @())
                                } else {
                                    [void](Invoke-PhpMethod $dHook.Inst '__unserialize' @($dHook.Arg))
                                }
                            }
                        }
                        return $uRootVal
                    } catch {
                        if ($_.Exception -is [System.FormatException] -and $_.Exception.Message -like 'ALLPHP_UNSER_ERR:*') {
                            $errOff = [int]$_.Exception.Message.Substring(17)
                            Write-PhpDiagnostic 2 ('unserialize(): Error at offset ' + $errOff + ' of ' + $rawLen + ' bytes')
                            return $false
                        }
                        throw
                    }
                    } finally {
                        if ($null -ne $savedUnserBuiltin) {
                            if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                            $state.ActiveBuiltinFrame = $savedUnserBuiltin
                        }
                    }
                }
                'func_num_args' {
                    Assert-PhpStringBuiltinArity 'func_num_args' $callArgs 0 0
                    $frame = Get-PhpCurrentUserCallFrame 'func_num_args'
                    return [long]$frame.PassedArgs.Count
                }
                'func_get_args' {
                    Assert-PhpStringBuiltinArity 'func_get_args' $callArgs 0 0
                    $frame = Get-PhpCurrentUserCallFrame 'func_get_args'
                    $out = New-PhpArray
                    for ($i = 0; $i -lt $frame.PassedArgs.Count; $i++) {
                        $val = if ($i -lt $frame.ParamNames.Count) {
                            if ($state.Vars.ContainsKey($frame.ParamNames[$i])) { Get-PhpVariableValue $frame.ParamNames[$i] } else { $null }
                        } else {
                            $frame.PassedArgs[$i]
                        }
                        Set-PhpArrayItem $out $null (Copy-PhpValue $val) $true
                    }
                    return $out
                }
                'func_get_arg' {
                    Assert-PhpStringBuiltinArity 'func_get_arg' $callArgs 1 1
                    $frame = Get-PhpCurrentUserCallFrame 'func_get_arg'
                    $pos = ConvertTo-PhpBuiltinInteger $callArgs[0] 'func_get_arg' 1 'position'
                    if ($pos -lt 0) {
                        Throw-PhpError 'ValueError' 'func_get_arg(): Argument #1 ($position) must be greater than or equal to 0'
                    }
                    if ($pos -ge $frame.PassedArgs.Count) {
                        Throw-PhpError 'ValueError' 'func_get_arg(): Argument #1 ($position) must be less than the number of the arguments passed to the currently executed function'
                    }
                    $val = if ($pos -lt $frame.ParamNames.Count) {
                        if ($state.Vars.ContainsKey($frame.ParamNames[$pos])) { Get-PhpVariableValue $frame.ParamNames[$pos] } else { $null }
                    } else {
                        $frame.PassedArgs[$pos]
                    }
                    return (Copy-PhpValue $val)
                }
                'settype' {
                    Assert-PhpStringBuiltinArity 'settype' $callArgs 2 2
                    $cell = $callArgs[0]
                    if (-not (Is-PhpRefCell $cell)) {
                        Throw-PhpError 'Error' 'settype(): Argument #1 ($var) cannot be passed by reference'
                    }
                    $tName = (To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'settype' 2 'type')).ToLowerInvariant()
                    $cur = $cell.Value
                    $isNanCur = ($cur -is [double] -and [double]::IsNaN($cur))
                    $newTypedVal = $null
                    switch ($tName) {
                        { $_ -in @('boolean','bool') } { $newTypedVal = Convert-PhpCast $cur 'bool' }
                        { $_ -in @('integer','int') } { $newTypedVal = Convert-PhpCast $cur 'int' }
                        { $_ -in @('float','double') } { $newTypedVal = Convert-PhpCast $cur 'float' }
                        'string' { $newTypedVal = Convert-PhpCast $cur 'string' }
                        'array' {
                            if ($isNanCur) {
                                if ($isCli -or $PhpDiagnostics) { Write-PhpDiagnostic 2 'unexpected NAN value was coerced to array' }
                                $fresh = $cell.Value
                                $a = New-PhpArray
                                Set-PhpArrayItem $a ([long]0) (Copy-PhpValue $fresh) $false
                                $newTypedVal = $a
                            } else {
                                $newTypedVal = Convert-PhpCast $cur 'array'
                            }
                        }
                        'object' {
                            if ($isNanCur) {
                                if ($isCli -or $PhpDiagnostics) { Write-PhpDiagnostic 2 'unexpected NAN value was coerced to object' }
                                $fresh = $cell.Value
                                $o = New-PhpStdObject
                                $o.Props['scalar'] = Copy-PhpValue $fresh
                                $newTypedVal = $o
                            } else {
                                $newTypedVal = Convert-PhpCast $cur 'object'
                            }
                        }
                        'null' {
                            if ($isNanCur -and ($isCli -or $PhpDiagnostics)) { Write-PhpDiagnostic 2 'unexpected NAN value was coerced to null' }
                            $newTypedVal = $null
                        }
                        'resource' { Throw-PhpError 'ValueError' 'Cannot convert to resource type' }
                        default { Throw-PhpError 'ValueError' 'settype(): Argument #2 ($type) must be a valid type' }
                    }
                    Set-PhpRefCellValue $cell $newTypedVal $false
                    return $true
                }
                'get_class_vars' {
                    Assert-PhpStringBuiltinArity 'get_class_vars' $callArgs 1 1
                    $cName = (To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'get_class_vars' 1 'class')).TrimStart('\')
                    if ($phpPreludeTriggers.Contains($cName)) { Ensure-PhpPrelude }
                    if ($cName -ieq 'stdClass') { return (New-PhpArray) }
                    if (-not $state.Classes.ContainsKey($cName)) {
                        [void](Invoke-PhpAutoload $cName)
                    }
                    if (-not $state.Classes.ContainsKey($cName)) {
                        Throw-PhpError 'TypeError' ('get_class_vars(): Argument #1 ($class) must be a valid class name, ' + $cName + ' given')
                    }
                    Ensure-PhpClassStaticsInitialized $cName
                    $out = New-PhpArray
                    $chain = Get-PhpClassChain $cName
                    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    foreach ($passStatic in @($false, $true)) {
                        foreach ($cls in $chain) {
                            foreach ($prop in $cls.Properties) {
                                if ([bool]$prop.Static -ne $passStatic) { continue }
                                if (Test-PhpPropertyIsVirtual $prop) { continue }
                                if (-not (Test-PhpVisibilityAllowed $prop.Visibility $prop.Owner 'property' $prop.Name)) { continue }
                                if (-not $seen.Add([string]$prop.Name)) { continue }
                                if ($prop.Static) {
                                    $sStore = $state.Classes[$prop.Owner].StaticValues
                                    if (-not $sStore.ContainsKey($prop.Name)) {
                                        Set-PhpArrayItem $out $prop.Name $null $false
                                        continue
                                    }
                                    $v = $sStore[$prop.Name]
                                    if (Is-PhpRefCell $v) { $v = $v.Value }
                                    Set-PhpArrayItem $out $prop.Name (Copy-PhpValue $v) $false
                                } else {
                                    $prevGcvCtx = $state.ClassContext
                                    $state.ClassContext = [string]$prop.Owner
                                    try {
                                        $v = if ($null -ne $prop.Default) { Invoke-PhpExpr $prop.Default } else { $null }
                                    } finally {
                                        $state.ClassContext = $prevGcvCtx
                                    }
                                    Set-PhpArrayItem $out $prop.Name (Copy-PhpValue $v) $false
                                }
                            }
                        }
                    }
                    return $out
                }
                'strtr' {
                    if ($callArgs.Count -lt 2 -or $callArgs.Count -gt 3) {
                        Throw-PhpError 'ArgumentCountError' ('strtr() expects between 2 and 3 arguments, ' + $callArgs.Count + ' given')
                    }
                    $srcBytes = ConvertTo-PhpBuiltinBytes $callArgs[0] 'strtr' 1 'string'
                    if ($callArgs.Count -eq 2) {
                        $pairsArg = $callArgs[1]; if (Is-PhpRefCell $pairsArg) { $pairsArg = $pairsArg.Value }
                        if (-not (Is-PhpArray $pairsArg)) {
                            Throw-PhpError 'TypeError' ('strtr(): Argument #2 ($from) must be of type array, ' + (Get-PhpBuiltinTypeName $pairsArg) + ' given')
                        }
                        if ($srcBytes.Length -eq 0 -or $pairsArg.Items.Count -eq 0) { return $srcBytes }
                        $srcStr = Get-PhpHostText $srcBytes
                        $pairMap = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::Ordinal)
                        foreach ($pk in $pairsArg.Items.Keys) {
                            $kStr = Get-PhpKeyHostText $pk
                            if ($kStr.Length -eq 0) { continue }
                            $pv = $pairsArg.Items[$pk]; if (Is-PhpRefCell $pv) { $pv = $pv.Value }
                            $pairMap[$kStr] = Get-PhpHostText (To-PhpBytes $pv)
                        }
                        if ($pairMap.Count -eq 0) { return $srcBytes }
                        $sortedKeys = [string[]]@($pairMap.Keys | Sort-Object -Property Length -Descending)
                        $altParts = [string[]]::new($sortedKeys.Count)
                        for ($ki = 0; $ki -lt $sortedKeys.Count; $ki++) {
                            $altParts[$ki] = [regex]::Escape($sortedKeys[$ki])
                        }
                        $trRx = [regex]::new(($altParts -join '|'), [System.Text.RegularExpressions.RegexOptions]::CultureInvariant)
                        $trEval = [System.Text.RegularExpressions.MatchEvaluator]{ param($m) $pairMap[$m.Value] }
                        return (To-PhpBytes ($trRx.Replace($srcStr, $trEval)))
                    }
                    $fromB = ConvertTo-PhpBuiltinBytes $callArgs[1] 'strtr' 2 'from'
                    $toB = ConvertTo-PhpBuiltinBytes $callArgs[2] 'strtr' 3 'to'
                    $mapLen = [Math]::Min($fromB.Length, $toB.Length)
                    if ($srcBytes.Length -eq 0 -or $mapLen -eq 0) { return $srcBytes }
                    $bMap = [byte[]]::new(256)
                    for ($bi = 0; $bi -lt 256; $bi++) { $bMap[$bi] = [byte]$bi }
                    $fArr = $fromB.ToArray(); $tArr = $toB.ToArray()
                    for ($mi = 0; $mi -lt $mapLen; $mi++) { $bMap[$fArr[$mi]] = $tArr[$mi] }
                    $rawSrc = $srcBytes.ToArray()
                    for ($si = 0; $si -lt $rawSrc.Length; $si++) { $rawSrc[$si] = $bMap[$rawSrc[$si]] }
                    return ([AllPhp.ByteValues.PhpBytes]::FromBytes($rawSrc))
                }
                'substr_replace' {
                    Assert-PhpStringBuiltinArity 'substr_replace' $callArgs 3 4
                    $s = ConvertTo-PhpBuiltinBytes $callArgs[0] 'substr_replace' 1 'string'
                    $rep = ConvertTo-PhpBuiltinBytes $callArgs[1] 'substr_replace' 2 'replace'
                    $off = ConvertTo-PhpBuiltinInteger $callArgs[2] 'substr_replace' 3 'offset'
                    $start = if ($off -lt 0) { [Math]::Max([long]0, $s.Length + $off) } else { [Math]::Min([long]$s.Length, $off) }
                    $len = $s.Length - $start
                    if ($callArgs.Count -eq 4 -and $null -ne $callArgs[3]) {
                        $rawL = ConvertTo-PhpBuiltinInteger $callArgs[3] 'substr_replace' 4 'length'
                        if ($rawL -lt 0) { $len = [Math]::Max([long]0, ($s.Length + $rawL) - $start) }
                        else { $len = [Math]::Min($s.Length - $start, $rawL) }
                    }
                    return $s.Slice(0, $start).Concat($rep).Concat($s.Slice($start + $len, $s.Length - ($start + $len)))
                }
                'chunk_split' {
                    Assert-PhpStringBuiltinArity 'chunk_split' $callArgs 1 3
                    $bytes = ConvertTo-PhpBuiltinBytes $callArgs[0] 'chunk_split' 1 'string'
                    $cLen = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'chunk_split' 2 'length' } else { [long]76 }
                    if ($cLen -le 0) { Throw-PhpError 'ValueError' 'chunk_split(): Argument #2 ($length) must be greater than 0' }
                    $sep = if ($callArgs.Count -eq 3) { ConvertTo-PhpBuiltinBytes $callArgs[2] 'chunk_split' 3 'separator' } else { To-PhpBytes "`r`n" }
                    if ($bytes.Length -eq 0) { return $sep }
                    $builder = [AllPhp.ByteValues.PhpByteBuilder]::new()
                    for ($off = [long]0; $off -lt $bytes.Length; $off += $cLen) {
                        $take = [Math]::Min($cLen, $bytes.Length - $off)
                        $builder.Append($bytes.Slice($off, $take))
                        $builder.Append($sep)
                    }
                    return $builder.ToPhpBytes()
                }
                'wordwrap' {
                    Assert-PhpStringBuiltinArity 'wordwrap' $callArgs 1 4
                    $str = To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'wordwrap' 1 'string')
                    $width = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'wordwrap' 2 'width' } else { [long]75 }
                    $brk = if ($callArgs.Count -ge 3) { To-PhpText (ConvertTo-PhpBuiltinBytes $callArgs[2] 'wordwrap' 3 'break') } else { "`n" }
                    $cut = if ($callArgs.Count -eq 4) { Is-Truthy $callArgs[3] } else { $false }
                    if ($brk.Length -eq 0) { Throw-PhpError 'ValueError' 'wordwrap(): Argument #3 ($break) must not be empty' }
                    if ($width -eq 0 -and $cut) { Throw-PhpError 'ValueError' 'wordwrap(): Cannot force cut when width is zero' }
                    if ($str.Length -eq 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    $sb = [System.Text.StringBuilder]::new()
                    $lastStart = 0
                    $lastSpace = 0
                    $textLen = $str.Length
                    $brkLen = $brk.Length
                    $current = 0
                    for ($current = 0; $current -lt $textLen; $current++) {
                        if ($current + $brkLen -le $textLen -and [string]::CompareOrdinal($str, $current, $brk, 0, $brkLen) -eq 0) {
                            [void]$sb.Append($str, $lastStart, ($current - $lastStart) + $brkLen)
                            $current += $brkLen - 1
                            $lastStart = $current + 1
                            $lastSpace = $lastStart
                        } elseif ($str[$current] -eq [char]' ') {
                            if (($current - $lastStart) -ge $width) {
                                [void]$sb.Append($str, $lastStart, $current - $lastStart)
                                [void]$sb.Append($brk)
                                $lastStart = $current + 1
                            }
                            $lastSpace = $current
                        } elseif (($current - $lastStart) -ge $width -and $cut -and $lastStart -ge $lastSpace) {
                            [void]$sb.Append($str, $lastStart, $current - $lastStart)
                            [void]$sb.Append($brk)
                            $lastStart = $current
                            $lastSpace = $current
                        } elseif (($current - $lastStart) -ge $width -and $lastStart -lt $lastSpace) {
                            [void]$sb.Append($str, $lastStart, $lastSpace - $lastStart)
                            [void]$sb.Append($brk)
                            $lastSpace++
                            $lastStart = $lastSpace
                        }
                    }
                    if ($lastStart -ne $current) {
                        [void]$sb.Append($str, $lastStart, $current - $lastStart)
                    }
                    return (To-PhpBytes $sb.ToString())
                }
                'quotemeta' {
                    Assert-PhpStringBuiltinArity 'quotemeta' $callArgs 1 1
                    $b = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'quotemeta' 1 'string').ToArray()
                    if ($b.Length -eq 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    $out = [System.Collections.Generic.List[byte]]::new()
                    $meta = [byte[]]@(46, 92, 43, 42, 63, 91, 94, 93, 40, 36, 41)
                    foreach ($byte in $b) {
                        if ($meta -contains $byte) { [void]$out.Add([byte]92) }
                        [void]$out.Add($byte)
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($out.ToArray())
                }
                'addslashes' {
                    Assert-PhpStringBuiltinArity 'addslashes' $callArgs 1 1
                    $b = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'addslashes' 1 'string').ToArray()
                    $out = [System.Collections.Generic.List[byte]]::new()
                    foreach ($byte in $b) {
                        if ($byte -eq 0) { [void]$out.Add([byte]92); [void]$out.Add([byte]48) }
                        elseif ($byte -in @(39, 34, 92)) { [void]$out.Add([byte]92); [void]$out.Add($byte) }
                        else { [void]$out.Add($byte) }
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($out.ToArray())
                }
                'addcslashes' {
                    Assert-PhpStringBuiltinArity 'addcslashes' $callArgs 2 2
                    $strBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'addcslashes' 1 'string').ToArray()
                    $charlistBytes = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'addcslashes' 2 'characters').ToArray()
                    $mask = [bool[]]::new(256)
                    for ($ci = 0; $ci -lt $charlistBytes.Length; $ci++) {
                        $cb1 = [int]$charlistBytes[$ci]
                        if ($ci + 3 -lt $charlistBytes.Length -and $charlistBytes[$ci + 1] -eq 46 -and $charlistBytes[$ci + 2] -eq 46) {
                            $cb2 = [int]$charlistBytes[$ci + 3]
                            if ($cb1 -gt $cb2) {
                                Write-PhpDiagnostic 2 "addcslashes(): Invalid '..'-range, '..'-range needs to be incrementing"
                                $mask[$cb1] = $true; $mask[46] = $true; $mask[$cb2] = $true
                            } else {
                                for ($rk = $cb1; $rk -le $cb2; $rk++) { $mask[$rk] = $true }
                            }
                            $ci += 3
                        } else {
                            $mask[$cb1] = $true
                        }
                    }
                    $out = [System.Collections.Generic.List[byte]]::new($strBytes.Length)
                    foreach ($b in $strBytes) {
                        $bi = [int]$b
                        if ($mask[$bi]) {
                            [void]$out.Add([byte]92)
                            switch ($bi) {
                                10 { [void]$out.Add([byte]110) }
                                13 { [void]$out.Add([byte]114) }
                                9  { [void]$out.Add([byte]116) }
                                11 { [void]$out.Add([byte]118) }
                                12 { [void]$out.Add([byte]102) }
                                7  { [void]$out.Add([byte]97) }
                                8  { [void]$out.Add([byte]98) }
                                default {
                                    if ($bi -lt 32 -or $bi -ge 127) {
                                        $oct = [Convert]::ToString($bi, 8).PadLeft(3, [char]'0')
                                        foreach ($oc in $oct.ToCharArray()) { [void]$out.Add([byte][int]$oc) }
                                    } else {
                                        [void]$out.Add($b)
                                    }
                                }
                            }
                        } else {
                            [void]$out.Add($b)
                        }
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($out.ToArray())
                }
                'stripslashes' {
                    Assert-PhpStringBuiltinArity 'stripslashes' $callArgs 1 1
                    $b = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'stripslashes' 1 'string').ToArray()
                    $out = [System.Collections.Generic.List[byte]]::new()
                    for ($i = 0; $i -lt $b.Length; $i++) {
                        if ($b[$i] -eq 92) {
                            if ($i + 1 -lt $b.Length) {
                                $i++
                                if ($b[$i] -eq 48) { [void]$out.Add([byte]0) }
                                else { [void]$out.Add($b[$i]) }
                            }
                        } else {
                            [void]$out.Add($b[$i])
                        }
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromBytes($out.ToArray())
                }
                'soundex' {
                    Assert-PhpStringBuiltinArity 'soundex' $callArgs 1 1
                    $bytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'soundex' 1 'string').ToArray()
                    $soundexMap = '01230120022455012623010202'
                    $code = [System.Text.StringBuilder]::new(4)
                    $prev = [char]0
                    foreach ($rawB in $bytes) {
                        $b = $rawB
                        if ($b -ge 97 -and $b -le 122) { $b = [byte]($b - 32) }
                        if ($b -ge 65 -and $b -le 90) {
                            $mapped = $soundexMap[$b - 65]
                            if ($code.Length -eq 0) {
                                [void]$code.Append([char]$b)
                                $prev = $mapped
                            } else {
                                if ($mapped -cne '0' -and $mapped -cne $prev) {
                                    [void]$code.Append($mapped)
                                    if ($code.Length -ge 4) { break }
                                }
                                $prev = $mapped
                            }
                        }
                    }
                    if ($code.Length -eq 0) { return (To-PhpBytes '0000') }
                    while ($code.Length -lt 4) { [void]$code.Append('0') }
                    return (To-PhpBytes $code.ToString())
                }
                'array_diff_assoc' {
                    Assert-PhpStringBuiltinArity 'array_diff_assoc' $callArgs 1 ([int]::MaxValue)
                    for ($ai = 0; $ai -lt $callArgs.Count; $ai++) {
                        [void](Assert-PhpBuiltinArrayArg $callArgs[$ai] 'array_diff_assoc' ($ai + 1) $(if ($ai -eq 0) { 'array' } else { 'arrays' }))
                    }
                    $base = $callArgs[0]
                    $out = New-PhpArray
                    foreach ($k in @($base.Items.Keys)) {
                        $v = $base.Items[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        $sv = To-PhpText $v
                        $found = $false
                        for ($i = 1; $i -lt $callArgs.Count; $i++) {
                            $other = $callArgs[$i]
                            if ($other.Items.Contains($k)) {
                                $ov = $other.Items[$k]; if (Is-PhpRefCell $ov) { $ov = $ov.Value }
                                if ((To-PhpText $ov) -ceq $sv) { $found = $true; break }
                            }
                        }
                        if (-not $found) { Set-PhpArrayItem $out (Get-PhpKeyValue $k) $v $false }
                    }
                    return $out
                }
                { $_ -cin @('current','pos') } {
                    if ($callArgs.Count -ne 1) { Throw-PhpError 'ArgumentCountError' ($name + '() expects exactly 1 argument, ' + $callArgs.Count + ' given') }
                    return (Move-PhpArrayPointer $callArgs[0] 'current' $name)
                }
                { $_ -cin @('key','next','prev','reset','end') } {
                    if ($callArgs.Count -ne 1) { Throw-PhpError 'ArgumentCountError' ($name + '() expects exactly 1 argument, ' + $callArgs.Count + ' given') }
                    return (Move-PhpArrayPointer $callArgs[0] (ConvertTo-PhpAsciiLower $name) $name)
                }
                'array_walk' {
                    if ($callArgs.Count -lt 2 -or $callArgs.Count -gt 3) { Throw-PhpError 'ArgumentCountError' ('array_walk() expects between 2 and 3 arguments, ' + $callArgs.Count + ' given') }
                    $hasUd = ($callArgs.Count -ge 3)
                    $ud = if ($hasUd) { $callArgs[2] } else { $null }
                    return (Invoke-PhpArrayWalk $callArgs[0] $callArgs[1] $ud $hasUd $false 'array_walk')
                }
                'array_walk_recursive' {
                    if ($callArgs.Count -lt 2 -or $callArgs.Count -gt 3) { Throw-PhpError 'ArgumentCountError' ('array_walk_recursive() expects between 2 and 3 arguments, ' + $callArgs.Count + ' given') }
                    $hasUd = ($callArgs.Count -ge 3)
                    $ud = if ($hasUd) { $callArgs[2] } else { $null }
                    return (Invoke-PhpArrayWalk $callArgs[0] $callArgs[1] $ud $hasUd $true 'array_walk_recursive')
                }
                'ob_start' {
                    if ($callArgs.Count -gt 3) { Throw-PhpError 'ArgumentCountError' ('ob_start() expects at most 3 arguments, ' + $callArgs.Count + ' given') }
                    if ([bool]$state['InObHandler']) {
                        Trigger-PhpObReentrantFatal 'ob_start'
                    }
                    if ([bool]$state['ObDeactivated']) {
                        Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                        return $false
                    }
                    $cb = $null
                    $hName = 'default output handler'
                    $hType = [long]0
                    if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) {
                        $cbRaw = $callArgs[0]
                        if (Is-PhpRefCell $cbRaw) { $cbRaw = $cbRaw.Value }
                        if ((Is-PhpStringValue $cbRaw) -and (To-PhpText $cbRaw).Length -eq 0) {
                            $cb = $null
                        } elseif ($cbRaw -is [pscustomobject] -and $cbRaw.PSObject.Properties['PhpType'] -and $cbRaw.PhpType -ceq 'closure') {
                            $cb = $cbRaw
                            $hName = Get-PhpDefaultCallableName $cbRaw.Definition
                            $hType = [long]1
                        } elseif ($cbRaw -is [pscustomobject] -and $cbRaw.PSObject.Properties['PhpType'] -and $cbRaw.PhpType -ceq 'first_class_callable') {
                            $cb = Assert-PhpValueCallable $cbRaw
                            $hName = 'Closure::__invoke'
                            $hType = [long]1
                        } elseif (Is-PhpStringValue $cbRaw) {
                            $cbText = (Get-PhpHostText $cbRaw).TrimStart('\')
                            if ($cbText.Contains('::')) {
                                $sp = $cbText.Split(@('::'), 2, [StringSplitOptions]::None)
                                $cName = $sp[0]; $mName = $sp[1]
                                if (-not $state.Classes.ContainsKey($cName)) {
                                    Write-PhpDiagnostic 2 ('ob_start(): class "' + $cName + '" not found')
                                    Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                                    return $false
                                }
                                $mDef = Find-OptionalPhpMethod $cName $mName
                                if ($null -eq $mDef) {
                                    Write-PhpDiagnostic 2 ('ob_start(): class ' + (Format-PhpClassDisplayName $cName) + ' does not have a method "' + $mName + '"')
                                    Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                                    return $false
                                }
                                if (-not [bool]$mDef.Static) {
                                    Write-PhpDiagnostic 2 ('ob_start(): non-static method ' + (Format-PhpClassDisplayName $cName) + '::' + $mName + '() cannot be called statically')
                                    Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                                    return $false
                                }
                                $cb = $cbRaw
                                $hName = (Format-PhpClassDisplayName $cName) + '::' + $mDef.Name
                                $hType = [long]1
                            } elseif (-not ($state.Functions.ContainsKey($cbText) -or $phpBuiltinNames.Contains($cbText))) {
                                Write-PhpDiagnostic 2 ('ob_start(): function "' + $cbText + '" not found or invalid function name')
                                Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                                return $false
                            } else {
                                $cb = $cbRaw
                                $hName = $cbText
                                $hType = [long]1
                            }
                        } elseif (Is-PhpArray $cbRaw) {
                            if ($cbRaw.Items.Count -ne 2) {
                                Write-PhpDiagnostic 2 'ob_start(): array callback must have exactly two members'
                                Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                                return $false
                            }
                            $arrVals = @($cbRaw.Items.Values)
                            $t0 = $arrVals[0]; if (Is-PhpRefCell $t0) { $t0 = $t0.Value }
                            $t1 = $arrVals[1]; if (Is-PhpRefCell $t1) { $t1 = $t1.Value }
                            if (-not (Is-PhpStringValue $t1)) {
                                Write-PhpDiagnostic 2 'ob_start(): no array or string given'
                                Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                                return $false
                            }
                            $mName = Get-PhpHostText $t1
                            if (Is-PhpObject $t0) {
                                $mDef = Find-OptionalPhpMethod $t0.Class $mName
                                if ($null -eq $mDef) {
                                    Write-PhpDiagnostic 2 ('ob_start(): class ' + (Format-PhpClassDisplayName $t0.Class) + ' does not have a method "' + $mName + '"')
                                    Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                                    return $false
                                }
                                $cb = $cbRaw
                                $hName = (Format-PhpClassDisplayName $t0.Class) + '::' + $mDef.Name
                                $hType = [long]1
                            } elseif (Is-PhpStringValue $t0) {
                                $cName = (Get-PhpHostText $t0).TrimStart('\')
                                if (-not $state.Classes.ContainsKey($cName)) {
                                    Write-PhpDiagnostic 2 ('ob_start(): class "' + $cName + '" not found')
                                    Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                                    return $false
                                }
                                $mDef = Find-OptionalPhpMethod $cName $mName
                                if ($null -eq $mDef) {
                                    Write-PhpDiagnostic 2 ('ob_start(): class ' + (Format-PhpClassDisplayName $cName) + ' does not have a method "' + $mName + '"')
                                    Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                                    return $false
                                }
                                if (-not [bool]$mDef.Static) {
                                    Write-PhpDiagnostic 2 ('ob_start(): non-static method ' + (Format-PhpClassDisplayName $cName) + '::' + $mName + '() cannot be called statically')
                                    Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                                    return $false
                                }
                                $cb = $cbRaw
                                $hName = (Format-PhpClassDisplayName $cName) + '::' + $mDef.Name
                                $hType = [long]1
                            } else {
                                Write-PhpDiagnostic 2 'ob_start(): no array or string given'
                                Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                                return $false
                            }
                        } elseif (Is-PhpObject $cbRaw) {
                            $invDef = Find-OptionalPhpMethod $cbRaw.Class '__invoke'
                            if ($null -eq $invDef) {
                                Write-PhpDiagnostic 2 'ob_start(): no array or string given'
                                Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                                return $false
                            }
                            $cb = $cbRaw
                            $hName = (Format-PhpClassDisplayName $cbRaw.Class) + '::__invoke'
                            $hType = [long]1
                        } else {
                            Write-PhpDiagnostic 2 'ob_start(): no array or string given'
                            Write-PhpDiagnostic 8 'ob_start(): Failed to create buffer'
                            return $false
                        }
                    }
                    $chunkSize = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'ob_start' 2 'chunk_size' } else { [long]0 }
                    if ($chunkSize -lt 0) { $chunkSize = [long]0 }
                    $rawFlags = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'ob_start' 3 'flags' } else { [long]112 }
                    $effFlags = ($rawFlags -band [long]112) -bor $hType
                    $bufSize = if ($chunkSize -le 0) { [long]16384 } elseif ($chunkSize -eq 1) { [long]4096 } else { [long]([Math]::Ceiling($chunkSize / 4096.0) * 4096) }
                    $hIdx = [long]$state.OutputBuffers.Count
                    [void]$state.OutputBuffers.Add([pscustomobject]@{
                        Builder=[AllPhp.ByteValues.PhpByteBuilder]::new(); Callback=$cb
                        Name=$hName; HandlerType=$hType; HandlerIndex=$hIdx
                        ChunkSize=$chunkSize; BufferSize=$bufSize; Flags=$effFlags; Started=$false; Disabled=$false
                    })
                    return $true
                }
                'ob_get_level' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('ob_get_level() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return [long]$state.OutputBuffers.Count
                }
                'ob_get_length' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('ob_get_length() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    if ($state.OutputBuffers.Count -eq 0) { return $false }
                    return [long]$state.OutputBuffers[$state.OutputBuffers.Count - 1].Builder.ToPhpBytes().Length
                }
                'ob_get_contents' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('ob_get_contents() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    if ($state.OutputBuffers.Count -eq 0) { return $false }
                    return $state.OutputBuffers[$state.OutputBuffers.Count - 1].Builder.ToPhpBytes()
                }
                'ob_clean' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('ob_clean() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    if ([bool]$state['InObHandler']) { Trigger-PhpObReentrantFatal 'ob_clean' }
                    if ($state.OutputBuffers.Count -eq 0) {
                        Write-PhpDiagnostic 8 'ob_clean(): Failed to delete buffer. No buffer to delete'
                        return $false
                    }
                    $idx = $state.OutputBuffers.Count - 1
                    $ob = $state.OutputBuffers[$idx]
                    $obFlags = if ($ob.PSObject.Properties['Flags']) { [long]$ob.Flags } else { [long]112 }
                    $hName = if ($ob.PSObject.Properties['Name']) { [string]$ob.Name } else { 'default output handler' }
                    if (($obFlags -band 16) -eq 0) {
                        Write-PhpDiagnostic 8 ('ob_clean(): Failed to delete buffer of ' + $hName + ' (' + $idx + ')')
                        return $false
                    }
                    $raw = $ob.Builder.ToPhpBytes()
                    Free-PhpMemoryAllocation $raw.Length
                    $ob.Builder = [AllPhp.ByteValues.PhpByteBuilder]::new()
                    if ($null -ne $ob.Callback -and -not ($ob.PSObject.Properties['Disabled'] -and [bool]$ob.Disabled)) {
                        $hRes = Invoke-PhpObHandler $ob $raw ([long]2) 'ob_clean'
                        $hadSide = if ($hRes -is [pscustomobject] -and $hRes.PSObject.Properties['HadSideOutput']) { [bool]$hRes.HadSideOutput } else { $false }
                        Test-PhpObOutputDeprecation $ob 'ob_clean' $hadSide
                    }
                    return $true
                }
                'ob_flush' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('ob_flush() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    if ([bool]$state['InObHandler']) { Trigger-PhpObReentrantFatal 'ob_flush' }
                    if ($state.OutputBuffers.Count -eq 0) {
                        Write-PhpDiagnostic 8 'ob_flush(): Failed to flush buffer. No buffer to flush'
                        return $false
                    }
                    $idx = $state.OutputBuffers.Count - 1
                    $ob = $state.OutputBuffers[$idx]
                    $obFlags = if ($ob.PSObject.Properties['Flags']) { [long]$ob.Flags } else { [long]112 }
                    $hName = if ($ob.PSObject.Properties['Name']) { [string]$ob.Name } else { 'default output handler' }
                    if (($obFlags -band 32) -eq 0) {
                        Write-PhpDiagnostic 8 ('ob_flush(): Failed to flush buffer of ' + $hName + ' (' + $idx + ')')
                        return $false
                    }
                    $raw = $ob.Builder.ToPhpBytes()
                    $ob.Builder = [AllPhp.ByteValues.PhpByteBuilder]::new()
                    $outBytes = $raw
                    $hadSide = $false
                    if ($ob.PSObject.Properties['Disabled'] -and [bool]$ob.Disabled) {
                        $outBytes = $raw
                    } else {
                        try {
                            $hRes = Invoke-PhpObHandler $ob $raw ([long]4) 'ob_flush'
                            if ($hRes -is [AllPhp.ByteValues.PhpBytes]) { $outBytes = $hRes }
                            else { $outBytes = $hRes.Bytes; $hadSide = [bool]$hRes.HadSideOutput }
                        } catch {
                            if ($isCli -and (Test-PhpCliExit $_)) { throw }
                            if ($idx -gt 0) { $state.OutputBuffers[$idx - 1].Builder.Append($raw) }
                            else { Write-PhpBytesDirect $raw $false }
                            throw
                        }
                    }
                    $state.OutputBuffers.RemoveAt($idx)
                    try {
                        try {
                            Test-PhpObOutputDeprecation $ob 'ob_flush' $hadSide
                        } finally {
                            if ($state.OutputBuffers.Count -gt 0) { $state.OutputBuffers[$state.OutputBuffers.Count - 1].Builder.Append($outBytes) }
                            else { Write-PhpBytesDirect $outBytes $false }
                        }
                    } finally {
                        $state.OutputBuffers.Insert([Math]::Min($idx, $state.OutputBuffers.Count), $ob)
                    }
                    return $true
                }
                'ob_end_clean' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('ob_end_clean() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return (Pop-PhpOutputBuffer $false $false 'ob_end_clean')
                }
                'ob_get_clean' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('ob_get_clean() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return (Pop-PhpOutputBuffer $false $true 'ob_get_clean')
                }
                'ob_end_flush' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('ob_end_flush() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return (Pop-PhpOutputBuffer $true $false 'ob_end_flush')
                }
                'ob_get_flush' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('ob_get_flush() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return (Pop-PhpOutputBuffer $true $true 'ob_get_flush')
                }
                'ob_list_handlers' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('ob_list_handlers() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    $arr = New-PhpArray
                    foreach ($ob in $state.OutputBuffers) {
                        $hn = if ($ob.PSObject.Properties['Name']) { [string]$ob.Name } else { 'default output handler' }
                        Set-PhpArrayItem $arr $null (To-PhpBytes $hn) $true
                    }
                    return $arr
                }
                'ob_get_status' {
                    if ($callArgs.Count -gt 1) { Throw-PhpError 'ArgumentCountError' ('ob_get_status() expects at most 1 argument, ' + $callArgs.Count + ' given') }
                    $full = if ($callArgs.Count -ge 1) { ConvertTo-PhpBuiltinBoolean $callArgs[0] 'ob_get_status' 1 'full_status' } else { $false }
                    $buildStatusEntry = {
                        param($ob, [long]$lvl)
                        $st = New-PhpArray
                        $hn = if ($ob.PSObject.Properties['Name']) { [string]$ob.Name } else { 'default output handler' }
                        $ht = if ($ob.PSObject.Properties['HandlerType']) { [long]$ob.HandlerType } else { [long]0 }
                        $hf = if ($ob.PSObject.Properties['Flags']) { [long]$ob.Flags } else { [long]112 }
                        $hcs = if ($ob.PSObject.Properties['ChunkSize']) { [long]$ob.ChunkSize } else { [long]0 }
                        $hbs = if ($ob.PSObject.Properties['BufferSize']) { [long]$ob.BufferSize } else { [long]16384 }
                        $hbu = [long]$ob.Builder.ToPhpBytes().Length
                        Set-PhpArrayItem $st 'name' (To-PhpBytes $hn) $false
                        Set-PhpArrayItem $st 'type' $ht $false
                        Set-PhpArrayItem $st 'flags' $hf $false
                        Set-PhpArrayItem $st 'level' $lvl $false
                        Set-PhpArrayItem $st 'chunk_size' $hcs $false
                        Set-PhpArrayItem $st 'buffer_size' $hbs $false
                        Set-PhpArrayItem $st 'buffer_used' $hbu $false
                        return $st
                    }
                    if ($full) {
                        $all = New-PhpArray
                        for ($oi = 0; $oi -lt $state.OutputBuffers.Count; $oi++) {
                            Set-PhpArrayItem $all $null (& $buildStatusEntry $state.OutputBuffers[$oi] ([long]$oi)) $true
                        }
                        return $all
                    }
                    if ($state.OutputBuffers.Count -eq 0) { return (New-PhpArray) }
                    $topIdx = $state.OutputBuffers.Count - 1
                    return (& $buildStatusEntry $state.OutputBuffers[$topIdx] ([long]$topIdx))
                }
                'flush' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('flush() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return $null
                }
                'ob_implicit_flush' {
                    if ($callArgs.Count -gt 1) { Throw-PhpError 'ArgumentCountError' ('ob_implicit_flush() expects at most 1 argument, ' + $callArgs.Count + ' given') }
                    $en = if ($callArgs.Count -ge 1) { ConvertTo-PhpBuiltinBoolean $callArgs[0] 'ob_implicit_flush' 1 'enable' } else { $true }
                    $state['ObImplicitFlush'] = $en
                    return $null
                }
                'output_add_rewrite_var' {
                    Assert-PhpStringBuiltinArity 'output_add_rewrite_var' $callArgs 2 2
                    $rvName = ConvertTo-PhpBuiltinBytes $callArgs[0] 'output_add_rewrite_var' 1 'name'
                    $rvVal = ConvertTo-PhpBuiltinBytes $callArgs[1] 'output_add_rewrite_var' 2 'value'
                    Add-PhpMemoryAllocation (($rvName.Length + $rvVal.Length) * 2)
                    return $true
                }
                'phpcredits' {
                    Write-PhpBytes (To-PhpBytes "PHP Credits`n")
                    return $true
                }
                'header_register_callback' {
                    if ($callArgs.Count -ne 1) { Throw-PhpError 'ArgumentCountError' ('header_register_callback() expects exactly 1 argument, ' + $callArgs.Count + ' given') }
                    [void](Assert-PhpValueCallable $callArgs[0] 'header_register_callback')
                    if ([bool]$state['HeadersSent']) { return $false }
                    $state['HeaderCallback'] = $callArgs[0]
                    $state['HeaderCallbackRan'] = $false
                    return $true
                }
                'sleep' {
                    Assert-PhpStringBuiltinArity 'sleep' $callArgs 1 1
                    $secs = ConvertTo-PhpBuiltinInteger $callArgs[0] 'sleep' 1 'seconds'
                    if ($secs -lt 0) { Throw-PhpError 'ValueError' 'sleep(): Argument #1 ($seconds) must be greater than or equal to 0' }
                    $sw = [System.Diagnostics.Stopwatch]::StartNew()
                    $targetMs = $secs * 1000.0
                    while ($sw.Elapsed.TotalMilliseconds -lt $targetMs) {
                        Check-PhpExecutionTimeout
                        $remMs = [int][Math]::Min(50, [Math]::Ceiling($targetMs - $sw.Elapsed.TotalMilliseconds))
                        if ($remMs -gt 0) { [System.Threading.Thread]::Sleep($remMs) }
                    }
                    Check-PhpExecutionTimeout
                    return [long]0
                }
                'usleep' {
                    Assert-PhpStringBuiltinArity 'usleep' $callArgs 1 1
                    $usecs = ConvertTo-PhpBuiltinInteger $callArgs[0] 'usleep' 1 'microseconds'
                    if ($usecs -lt 0) { Throw-PhpError 'ValueError' 'usleep(): Argument #1 ($microseconds) must be greater than or equal to 0' }
                    $sw = [System.Diagnostics.Stopwatch]::StartNew()
                    $targetMs = $usecs / 1000.0
                    while ($sw.Elapsed.TotalMilliseconds -lt $targetMs) {
                        Check-PhpExecutionTimeout
                        $remMs = [int][Math]::Min(50, [Math]::Ceiling($targetMs - $sw.Elapsed.TotalMilliseconds))
                        if ($remMs -gt 0) { [System.Threading.Thread]::Sleep($remMs) }
                    }
                    Check-PhpExecutionTimeout
                    return $null
                }
                'stream_context_create' {
                    $opts = if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) { $callArgs[0] } else { New-PhpArray }
                    $prms = if ($callArgs.Count -ge 2 -and $null -ne $callArgs[1]) { $callArgs[1] } else { New-PhpArray }
                    return [pscustomobject]@{
                        PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='stream-context'
                        Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        IsPhpResource=$true; StreamContextOptions=$opts; StreamContextParams=$prms
                    }
                }
                'stream_filter_append' {
                    if ($callArgs.Count -lt 2 -or $callArgs.Count -gt 4) { Throw-PhpError 'ArgumentCountError' ('stream_filter_append() expects between 2 and 4 arguments, ' + $callArgs.Count + ' given') }
                    $stream = $callArgs[0]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                    if ($null -eq $stream -or -not ($stream -is [pscustomobject] -and $stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource)) {
                        Throw-PhpError 'TypeError' 'stream_filter_append(): Argument #1 ($stream) must be of type resource'
                    }
                    $fName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'stream_filter_append' 2 'filter_name')
                    $fDir = if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'stream_filter_append' 3 'mode' } else { [long]0 }
                    $fParams = if ($callArgs.Count -ge 4) { $callArgs[3] } else { $null }
                    if (-not $stream.PSObject.Properties['Filters'] -or $null -eq $stream.Filters) {
                        $stream | Add-Member -NotePropertyName Filters -NotePropertyValue ([System.Collections.Generic.List[object]]::new()) -Force
                    }
                    $fltObj = $null
                    if ($state.ContainsKey('StreamFilters') -and $null -ne $state['StreamFilters'] -and $state['StreamFilters'].ContainsKey($fName)) {
                        $fltCls = [string]$state['StreamFilters'][$fName]
                        $fltObj = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name=$fltCls; Args=@() })
                        $fltObj.Props['filtername'] = To-PhpBytes $fName
                        $fltObj.Props['params'] = $fParams
                        if ($null -ne (Find-OptionalPhpMethod $fltCls 'onCreate')) {
                            $onCr = Invoke-PhpMethod $fltObj 'onCreate' @()
                            if (-not (Is-Truthy $onCr)) { return $false }
                        }
                    }
                    $fltRes = [pscustomobject]@{
                        PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='stream-filter'
                        Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        IsPhpResource=$true; FilterName=$fName; FilterObj=$fltObj; FilterDir=$fDir
                    }
                    [void]$stream.Filters.Add($fltRes)
                    return $fltRes
                }
                'dl' {
                    Write-PhpDiagnostic 2 'dl(): Dynamically loaded extensions are not supported in this runtime'
                    return $false
                }
                'shell_exec' {
                    Assert-PhpStringBuiltinArity 'shell_exec' $callArgs 1 1
                    $cmdStr = (Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'shell_exec' 1 'command')).Trim()
                    if ([string]::IsNullOrEmpty($cmdStr)) { return $null }
                    $mergeErr = $false
                    $cleanCmd = $cmdStr
                    if ($cleanCmd -match '\s*2>&1\s*$') {
                        $mergeErr = $true
                        $cleanCmd = [regex]::Replace($cleanCmd, '\s*2>&1\s*$', '')
                    }
                    $toks = [System.Collections.Generic.List[string]]::new()
                    $ti = 0; $cl = $cleanCmd.Length
                    while ($ti -lt $cl) {
                        while ($ti -lt $cl -and ($cleanCmd[$ti] -eq ' ' -or $cleanCmd[$ti] -eq "`t")) { $ti++ }
                        if ($ti -ge $cl) { break }
                        $sbArg = [System.Text.StringBuilder]::new()
                        $inDq = $false; $inSq = $false
                        while ($ti -lt $cl) {
                            $ch = $cleanCmd[$ti]
                            if ($inDq) {
                                if ($ch -ceq '\' -and $ti + 1 -lt $cl -and $cleanCmd[$ti + 1] -ceq '"') { [void]$sbArg.Append('"'); $ti += 2; continue }
                                if ($ch -ceq '"') { $inDq = $false; $ti++; continue }
                                [void]$sbArg.Append($ch); $ti++; continue
                            }
                            if ($inSq) {
                                if ($ch -ceq "'") { $inSq = $false; $ti++; continue }
                                [void]$sbArg.Append($ch); $ti++; continue
                            }
                            if ($ch -eq ' ' -or $ch -eq "`t") { break }
                            if ($ch -ceq '"') { $inDq = $true; $ti++; continue }
                            if ($ch -ceq "'") { $inSq = $true; $ti++; continue }
                            [void]$sbArg.Append($ch); $ti++
                        }
                        [void]$toks.Add($sbArg.ToString())
                    }
                    $allBinEnv = [Environment]::GetEnvironmentVariable('ALL_PHP_BINARY')
                    $psi = [System.Diagnostics.ProcessStartInfo]::new()
                    $psi.UseShellExecute = $false
                    $psi.RedirectStandardOutput = $true
                    $psi.RedirectStandardError = $true
                    $psi.CreateNoWindow = $true
                    $quoteWinArg = {
                        param([string]$a)
                        if ($a.Length -eq 0) { return '""' }
                        if ($a.IndexOfAny([char[]]@(' ',"`t",'"')) -lt 0) { return $a }
                        return ('"' + ($a.Replace('"', '\"')) + '"')
                    }
                    if ($toks.Count -gt 0 -and ($toks[0] -ceq '__ALL_PHP_SELF__' -or (-not [string]::IsNullOrEmpty($allBinEnv) -and $toks[0] -ieq $allBinEnv))) {
                        $psi.FileName = if (-not [string]::IsNullOrEmpty($allBinEnv)) { $allBinEnv } else { $toks[0] }
                        $restArgs = if ($toks.Count -gt 1) { ($toks[1..($toks.Count - 1)] | ForEach-Object { & $quoteWinArg $_ }) -join ' ' } else { '' }
                        $psi.Arguments = $restArgs
                    } elseif ([IO.Path]::PathSeparator -ceq ';') {
                        $psi.FileName = 'cmd.exe'
                        $psi.Arguments = '/c ' + $cmdStr
                    } else {
                        $psi.FileName = '/bin/sh'
                        $psi.Arguments = '-c ' + (& $quoteWinArg $cmdStr)
                    }
                    $proc = [System.Diagnostics.Process]::Start($psi)
                    $outTask = $proc.StandardOutput.BaseStream.CopyToAsync(($msOut = [IO.MemoryStream]::new()))
                    $errTask = $proc.StandardError.BaseStream.CopyToAsync(($msErr = [IO.MemoryStream]::new()))
                    $proc.WaitForExit()
                    [void]$outTask.Wait()
                    [void]$errTask.Wait()
                    $ob = $msOut.ToArray(); $eb = $msErr.ToArray()
                    $msOut.Dispose(); $msErr.Dispose(); $proc.Dispose()
                    if ($mergeErr -and $eb.Length -gt 0) {
                        $combinedB = [byte[]]::new($ob.Length + $eb.Length)
                        [Array]::Copy($ob, 0, $combinedB, 0, $ob.Length)
                        [Array]::Copy($eb, 0, $combinedB, $ob.Length, $eb.Length)
                        $ob = $combinedB
                    }
                    if ($ob.Length -eq 0) { return $null }
                    return ([AllPhp.ByteValues.PhpBytes]::FromBytes($ob))
                }
                'proc_open' {
                    if ($callArgs.Count -lt 3) { Throw-PhpError 'ArgumentCountError' 'proc_open() expects at least 3 arguments' }
                    $cmdArg = $callArgs[0]; if (Is-PhpRefCell $cmdArg) { $cmdArg = $cmdArg.Value }
                    $descArr = $callArgs[1]; if (Is-PhpRefCell $descArr) { $descArr = $descArr.Value }
                    $cwdArg = if ($callArgs.Count -ge 4 -and $null -ne $callArgs[3]) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[3] 'proc_open' 4 'cwd') } else { [string]$state['Cwd'] }
                    $quoteWinArg = {
                        param([string]$a)
                        if ($a.Length -eq 0) { return '""' }
                        if ($a.IndexOfAny([char[]]@(' ',"`t",'"')) -lt 0) { return $a }
                        return ('"' + ($a.Replace('"', '\"')) + '"')
                    }
                    $pFile = ''; $pArgs = ''
                    if (Is-PhpArray $cmdArg) {
                        $cParts = @($cmdArg.Items.Values | ForEach-Object { $sv = if (Is-PhpRefCell $_) { $_.Value } else { $_ }; Get-PhpHostText (To-PhpBytes $sv) })
                        $pFile = if ($cParts.Count -gt 0) { [string]$cParts[0] } else { '' }
                        $pArgs = if ($cParts.Count -gt 1) { ($cParts[1..($cParts.Count - 1)] | ForEach-Object { & $quoteWinArg $_ }) -join ' ' } else { '' }
                    } else {
                        $rawC = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $cmdArg 'proc_open' 1 'command')
                        if ([IO.Path]::PathSeparator -ceq ';') { $pFile = 'cmd.exe'; $pArgs = '/c ' + $rawC }
                        else { $pFile = '/bin/sh'; $pArgs = '-c ' + (& $quoteWinArg $rawC) }
                    }
                    $outLogPath = ''
                    if (Is-PhpArray $descArr) {
                        foreach ($dk in $descArr.Items.Keys) {
                            if ($dk.IsInteger -and ($dk.IntegerValue -eq 1 -or $dk.IntegerValue -eq 2)) {
                                $dv = $descArr.Items[$dk]; if (Is-PhpRefCell $dv) { $dv = $dv.Value }
                                if ($null -ne $dv -and $dv -is [pscustomobject] -and $dv.PSObject.Properties['StreamPath'] -and -not [string]::IsNullOrEmpty([string]$dv.StreamPath)) {
                                    $outLogPath = [string]$dv.StreamPath; break
                                }
                            }
                        }
                    }
                    $proc = [AllPhp.ProcessIo.ProcessPipeHelper]::StartWithFileLog($pFile, $pArgs, $cwdArg, $outLogPath)
                    if ($null -eq $proc) { return $false }
                    if (Is-PhpRefCell $callArgs[2]) { $callArgs[2].Value = New-PhpArray }
                    if (-not $state.ContainsKey('SpawnedProcesses')) { $state['SpawnedProcesses'] = [System.Collections.Generic.List[object]]::new() }
                    [void]$state['SpawnedProcesses'].Add($proc)
                    return [pscustomobject]@{
                        PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='process'
                        Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        IsPhpResource=$true; ProcessHandle=$proc
                    }
                }
                'proc_get_status' {
                    $pRes = $callArgs[0]; if (Is-PhpRefCell $pRes) { $pRes = $pRes.Value }
                    $ph = $pRes.ProcessHandle
                    $running = (-not $ph.HasExited)
                    $termByPhp = ($pRes.PSObject.Properties['TerminatedByProcTerminate'] -and [bool]$pRes.TerminatedByProcTerminate)
                    $ecOut = if ($running) { [long]-1 } elseif ($termByPhp -and [IO.Path]::PathSeparator -ceq ';') { [long]255 } else { [long]$ph.ExitCode }
                    $st = New-PhpArray
                    Set-PhpArrayItem $st 'command' (To-PhpBytes ($ph.StartInfo.FileName + ' ' + $ph.StartInfo.Arguments)) $false
                    Set-PhpArrayItem $st 'pid' ([long]$ph.Id) $false
                    Set-PhpArrayItem $st 'running' $running $false
                    Set-PhpArrayItem $st 'signaled' $false $false
                    Set-PhpArrayItem $st 'stopped' $false $false
                    Set-PhpArrayItem $st 'exitcode' $ecOut $false
                    return $st
                }
                { $_ -in @('proc_terminate','proc_close') } {
                    $pRes = $callArgs[0]; if (Is-PhpRefCell $pRes) { $pRes = $pRes.Value }
                    $ph = $pRes.ProcessHandle
                    if ($name -ieq 'proc_terminate') {
                        $pRes | Add-Member -NotePropertyName TerminatedByProcTerminate -NotePropertyValue $true -Force
                    }
                    [AllPhp.ProcessIo.ProcessPipeHelper]::KillProcessTree($ph)
                    try { [void]$ph.WaitForExit(1500) } catch {}
                    if ($name -ieq 'proc_close') {
                        return $(if ($ph.HasExited) { [long]$ph.ExitCode } else { [long]-1 })
                    }
                    return $true
                }
                'fsockopen' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 5) { Throw-PhpError 'ArgumentCountError' ('fsockopen() expects between 1 and 5 arguments, ' + $callArgs.Count + ' given') }
                    $sockHost = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'fsockopen' 1 'hostname')
                    $sockPort = if ($callArgs.Count -ge 2 -and $null -ne $callArgs[1]) { [int](ConvertTo-PhpBuiltinInteger $callArgs[1] 'fsockopen' 2 'port') } else { -1 }
                    if ($sockHost -cmatch '^tcp://([^:]+):(\d+)$') {
                        $sockHost = $Matches[1]; $sockPort = [int]$Matches[2]
                    } elseif ($sockPort -lt 0 -and $sockHost -cmatch '^([^:]+):(\d+)$') {
                        $sockHost = $Matches[1]; $sockPort = [int]$Matches[2]
                    }
                    if ($sockHost -ieq 'localhost') { $sockHost = '127.0.0.1' }
                    $tSec = if ($callArgs.Count -ge 5 -and $null -ne $callArgs[4]) { [double](To-Number $callArgs[4]) } else { 5.0 }
                    try {
                        $tc = [System.Net.Sockets.TcpClient]::new()
                        $ar = $tc.BeginConnect($sockHost, $sockPort, $null, $null)
                        if (-not $ar.AsyncWaitHandle.WaitOne([int][Math]::Max(100, $tSec * 1000))) {
                            $tc.Close()
                            if ($callArgs.Count -ge 3 -and (Is-PhpRefCell $callArgs[2])) { $callArgs[2].Value = [long]110 }
                            if ($callArgs.Count -ge 4 -and (Is-PhpRefCell $callArgs[3])) { $callArgs[3].Value = (To-PhpBytes 'Connection timed out') }
                            return $false
                        }
                        $tc.EndConnect($ar)
                        return [pscustomobject]@{
                            PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='stream'
                            Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            StreamPath="tcp://${sockHost}:${sockPort}"; StreamKind='socket'; TcpClient=$tc; IsPhpResource=$true; StreamPos=[long]0
                        }
                    } catch {
                        if ($callArgs.Count -ge 3 -and (Is-PhpRefCell $callArgs[2])) { $callArgs[2].Value = [long]111 }
                        if ($callArgs.Count -ge 4 -and (Is-PhpRefCell $callArgs[3])) { $callArgs[3].Value = (To-PhpBytes $_.Exception.Message) }
                        return $false
                    }
                }
                'version_compare' {
                    Assert-PhpStringBuiltinArity 'version_compare' $callArgs 2 3
                    $v1Text = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'version_compare' 1 'version1')
                    $v2Text = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'version_compare' 2 'version2')
                    $tokenizeVer = {
                        param([string]$v)
                        $s = $v -replace '[-_+]', '.'
                        $s = [regex]::Replace($s, '(?<=\d)(?=[^\d.])|(?<=[^\d.])(?=\d)', '.')
                        $parts = $s.Split('.', [StringSplitOptions]::None) | Where-Object { $_ -ne '' }
                        return ,@($parts)
                    }
                    $specialRank = {
                        param([string]$tok)
                        switch ($tok) {
                            'dev' { return 0 }
                            { $_ -ceq 'alpha' -or $_ -ceq 'a' } { return 1 }
                            { $_ -ceq 'beta' -or $_ -ceq 'b' } { return 2 }
                            { $_ -ceq 'RC' -or $_ -ceq 'rc' } { return 3 }
                            { $_ -ceq 'pl' -or $_ -ceq 'p' } { return 5 }
                            default { return 4 }
                        }
                    }
                    $p1 = & $tokenizeVer $v1Text
                    $p2 = & $tokenizeVer $v2Text
                    $maxLen = [Math]::Max($p1.Count, $p2.Count)
                    $cmp = [long]0
                    for ($vi = 0; $vi -lt $maxLen; $vi++) {
                        $t1 = if ($vi -lt $p1.Count) { [string]$p1[$vi] } else { $null }
                        $t2 = if ($vi -lt $p2.Count) { [string]$p2[$vi] } else { $null }
                        if ($null -eq $t1) {
                            if ($t2 -match '^\d+$') { $cmp = -1; break }
                            $r2 = & $specialRank $t2
                            $cmp = if ($r2 -eq 5) { -1 } else { 1 }; break
                        }
                        if ($null -eq $t2) {
                            if ($t1 -match '^\d+$') { $cmp = 1; break }
                            $r1 = & $specialRank $t1
                            $cmp = if ($r1 -eq 5) { 1 } else { -1 }; break
                        }
                        $d1 = ($t1 -match '^\d+$')
                        $d2 = ($t2 -match '^\d+$')
                        if ($d1 -and $d2) {
                            $n1 = [System.Numerics.BigInteger]::Parse($t1)
                            $n2 = [System.Numerics.BigInteger]::Parse($t2)
                            $c = $n1.CompareTo($n2)
                            if ($c -ne 0) { $cmp = [long]$c; break }
                        } elseif (-not $d1 -and -not $d2) {
                            $r1 = & $specialRank $t1
                            $r2 = & $specialRank $t2
                            if ($r1 -ne $r2) { $cmp = [long]($r1.CompareTo($r2)); break }
                            if ($r1 -eq 4 -and $t1 -cne $t2) {
                                $cmp = [long][Math]::Sign([string]::CompareOrdinal($t1, $t2)); break
                            }
                        } elseif ($d1) {
                            $r2 = & $specialRank $t2
                            $cmp = if ($r2 -eq 5) { -1 } else { 1 }; break
                        } else {
                            $r1 = & $specialRank $t1
                            $cmp = if ($r1 -eq 5) { 1 } else { -1 }; break
                        }
                    }
                    if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) {
                        $op = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[2] 'version_compare' 3 'operator')
                        switch ($op) {
                            { $_ -cin @('<', 'lt') } { return ($cmp -lt 0) }
                            { $_ -cin @('<=', 'le') } { return ($cmp -le 0) }
                            { $_ -cin @('>', 'gt') } { return ($cmp -gt 0) }
                            { $_ -cin @('>=', 'ge') } { return ($cmp -ge 0) }
                            { $_ -cin @('==', '=', 'eq') } { return ($cmp -eq 0) }
                            { $_ -cin @('!=', '<>', 'ne') } { return ($cmp -ne 0) }
                            default { return $null }
                        }
                    }
                    return $cmp
                }
                'get_declared_classes' {
                    Ensure-PhpPrelude
                    $out = New-PhpArray
                    if (-not $state.Classes.ContainsKey('stdClass')) {
                        Set-PhpArrayItem $out $null (To-PhpBytes 'stdClass') $true
                    }
                    $userDeclClasses = [System.Collections.Generic.List[string]]::new()
                    foreach ($ck in $state.Classes.Keys) {
                        $c = $state.Classes[$ck]
                        $isBuiltInCls = ($c.PSObject.Properties['IsInternalPrelude'] -and [bool]$c.IsInternalPrelude -and -not $state.ClassAliases.ContainsKey($ck))
                        $dispName = if ($state.ClassAliases.ContainsKey($ck)) { [string]$ck } else { [string]$c.Name }
                        if ($isBuiltInCls) {
                            Set-PhpArrayItem $out $null (To-PhpBytes $dispName) $true
                        } else {
                            [void]$userDeclClasses.Add($dispName)
                        }
                    }
                    foreach ($uc in $userDeclClasses) {
                        Set-PhpArrayItem $out $null (To-PhpBytes $uc) $true
                    }
                    return $out
                }
                'get_declared_interfaces' {
                    Ensure-PhpPrelude
                    $out = New-PhpArray
                    foreach ($iface in $state.Interfaces.Values) {
                        Set-PhpArrayItem $out $null (To-PhpBytes ([string]$iface.Name)) $true
                    }
                    return $out
                }
                'get_declared_traits' {
                    $out = New-PhpArray
                    foreach ($trKey in $state.Traits.Keys) {
                        $tr = $state.Traits[$trKey]
                        $trOut = if (Test-PhpNameEqual $trKey ([string]$tr.Name)) {
                            if ($trKey -ceq [string]$tr.Name) { [string]$tr.Name } else { $trKey }
                        } else { $trKey }
                        Set-PhpArrayItem $out $null (To-PhpBytes $trOut) $true
                    }
                    return $out
                }
                'get_defined_functions' {
                    if ($callArgs.Count -gt 1) { Throw-PhpError 'ArgumentCountError' ('get_defined_functions() expects at most 1 argument, ' + $callArgs.Count + ' given') }
                    if ($callArgs.Count -ge 1) {
                        [void](ConvertTo-PhpBuiltinBoolean $callArgs[0] 'get_defined_functions' 1 'exclude_disabled')
                        Write-PhpDiagnostic 8192 'get_defined_functions(): The $exclude_disabled parameter has no effect since PHP 8.0'
                    }
                    $out = New-PhpArray
                    $internal = New-PhpArray
                    $disabledSet = if ($state.ContainsKey('DisabledFunctions')) { $state['DisabledFunctions'] } else { $null }
                    foreach ($b in $phpBuiltinNames) {
                        if ($null -ne $disabledSet -and $disabledSet.Contains($b)) { continue }
                        Set-PhpArrayItem $internal $null (To-PhpBytes $b) $true
                    }
                    $user = New-PhpArray
                    foreach ($fn in $state.Functions.Values) {
                        Set-PhpArrayItem $user $null (To-PhpBytes (ConvertTo-PhpAsciiLower ([string]$fn.Name))) $true
                    }
                    Set-PhpArrayItem $out 'internal' $internal $false
                    Set-PhpArrayItem $out 'user' $user $false
                    return $out
                }
                'get_defined_constants' {
                    $categorize = ($callArgs.Count -ge 1 -and (Is-Truthy $callArgs[0]))
                    $out = New-PhpArray
                    if ($categorize) {
                        $core = New-PhpArray
                        foreach ($k in $phpConstants.Keys) { Set-PhpArrayItem $core $k (ConvertTo-PhpOwnedValue $phpConstants[$k]) $false }
                        $user = New-PhpArray
                        foreach ($k in $state.Constants.Keys) { Set-PhpArrayItem $user $k (ConvertTo-PhpOwnedValue $state.Constants[$k]) $false }
                        Set-PhpArrayItem $out 'Core' $core $false
                        Set-PhpArrayItem $out 'user' $user $false
                    } else {
                        foreach ($k in $phpConstants.Keys) { Set-PhpArrayItem $out $k (ConvertTo-PhpOwnedValue $phpConstants[$k]) $false }
                        foreach ($k in $state.Constants.Keys) { Set-PhpArrayItem $out $k (ConvertTo-PhpOwnedValue $state.Constants[$k]) $false }
                    }
                    return $out
                }
                'get_defined_vars' {
                    $out = New-PhpArray
                    if ($state.CallDepth -le 0) {
                        foreach ($k in @($state.Globals.Keys)) {
                            $v = $state.Globals[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                            Set-PhpArrayItem $out $k (Copy-PhpValue $v) $false
                        }
                    }
                    foreach ($k in @($state.Vars.Keys)) {
                        if ($state.CallDepth -gt 0 -and $k -ceq 'this') { continue }
                        $v = $state.Vars[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                        Set-PhpArrayItem $out $k (Copy-PhpValue $v) $false
                    }
                    foreach ($k in $state.GlobalBindings) {
                        if ($state.Globals.ContainsKey($k)) {
                            $v = $state.Globals[$k]; if (Is-PhpRefCell $v) { $v = $v.Value }
                            Set-PhpArrayItem $out $k (Copy-PhpValue $v) $false
                        }
                    }
                    $callableScope = Get-PhpStaticScopeKey
                    foreach ($k in $state.StaticBindings) {
                        $sKey = $callableScope + '|' + $k
                        if ($state.FunctionStatics.ContainsKey($sKey)) {
                            $v = $state.FunctionStatics[$sKey]; if (Is-PhpRefCell $v) { $v = $v.Value }
                            Set-PhpArrayItem $out $k (Copy-PhpValue $v) $false
                        }
                    }
                    return $out
                }
                'zend_version' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('zend_version() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return (To-PhpBytes '4.5.12')
                }
                'debug_backtrace' {
                    $opts = if ($callArgs.Count -ge 1) { ConvertTo-PhpBuiltinInteger $callArgs[0] 'debug_backtrace' 1 'options' } else { [long]1 }
                    $lim = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'debug_backtrace' 2 'limit' } else { [long]0 }
                    return (Build-PhpStackTraceArray $opts $lim)
                }
                'debug_print_backtrace' {
                    $opts = if ($callArgs.Count -ge 1) { ConvertTo-PhpBuiltinInteger $callArgs[0] 'debug_print_backtrace' 1 'options' } else { [long]0 }
                    $lim = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'debug_print_backtrace' 2 'limit' } else { [long]0 }
                    $sb = [System.Text.StringBuilder]::new()
                    $index = 0
                    $frames = Get-PhpExpandedTraceFrames
                    foreach ($frame in $frames) {
                        if ($lim -gt 0 -and $index -ge $lim) { break }
                        $frameDispName = [string]$frame.Name
                        $nulIdx = $frameDispName.IndexOf([char]0)
                        if ($nulIdx -ge 0) {
                            $sepIdx = $frameDispName.IndexOf('->', $nulIdx)
                            $colIdx = $frameDispName.IndexOf('::', $nulIdx)
                            if ($colIdx -ge 0 -and ($sepIdx -lt 0 -or $colIdx -lt $sepIdx)) { $sepIdx = $colIdx }
                            if ($sepIdx -ge 0) { $frameDispName = $frameDispName.Substring(0, $nulIdx) + $frameDispName.Substring($sepIdx) }
                            else { $frameDispName = $frameDispName.Substring(0, $nulIdx) }
                        }
                        $parts = [System.Collections.Generic.List[string]]::new()
                        if (($opts -band 2) -eq 0 -and $frameDispName -cnotin @('require','require_once','include','include_once')) {
                            $argIdx = 0
                            $pDefs = if ($frame.PSObject.Properties['ParamDefs'] -and $null -ne $frame.ParamDefs) { @($frame.ParamDefs) } else { @() }
                            foreach ($a in @($frame.Args)) {
                                if (Test-PhpFrameArgIsSensitive $pDefs $argIdx) {
                                    if ($null -ne $a -and $a.PSObject.Properties['PhpType'] -and $a.PhpType -ceq 'named_argument') {
                                        [void]$parts.Add(([string]$a.Name + ': Object(SensitiveParameterValue)'))
                                    } else {
                                        [void]$parts.Add('Object(SensitiveParameterValue)')
                                    }
                                } else {
                                    [void]$parts.Add((Format-PhpTraceArgument $a))
                                }
                                $argIdx++
                            }
                        }
                        $isInternalFrame = ($frame.PSObject.Properties['IsInternalCallback'] -and [bool]$frame.IsInternalCallback)
                        if ($isInternalFrame) {
                            [void]$sb.Append('#' + $index + ' [internal function]: ' +
                                $frameDispName + '(' + [string]::Join(', ', $parts.ToArray()) + ")`n")
                        } else {
                            $fPath = if ($frame.PSObject.Properties['SourcePath']) { [string]$frame.SourcePath } else { $state.ScriptName }
                            [void]$sb.Append('#' + $index + ' ' + $fPath + '(' + $frame.Line + '): ' +
                                $frameDispName + '(' + [string]::Join(', ', $parts.ToArray()) + ")`n")
                        }
                        $index++
                    }
                    if ($sb.Length -gt 0) { Write-PhpBytes (To-PhpBytes $sb.ToString()) }
                    return $null
                }
                'set_time_limit' {
                    if ($callArgs.Count -ne 1) { Throw-PhpError 'ArgumentCountError' ('set_time_limit() expects exactly 1 argument, ' + $callArgs.Count + ' given') }
                    $sec = ConvertTo-PhpBuiltinInteger $callArgs[0] 'set_time_limit' 1 'seconds'
                    $state.MaxExecSeconds = $sec
                    $state.Ini['max_execution_time'] = $sec.ToString([Globalization.CultureInfo]::InvariantCulture)
                    if ($null -ne $state.ExecStopwatch) { $state.ExecStopwatch.Restart() }
                    return $true
                }
                'memory_get_usage' {
                    if ($callArgs.Count -gt 1) { Throw-PhpError 'ArgumentCountError' ('memory_get_usage() expects at most 1 argument, ' + $callArgs.Count + ' given') }
                    $real = if ($callArgs.Count -eq 1) { ConvertTo-PhpBuiltinBoolean $callArgs[0] 'memory_get_usage' 1 'real_usage' } else { $false }
                    if ($real) {
                        $chunk = [long]2097152
                        return ([long]([Math]::Max(1, [long][Math]::Ceiling([double]$state.MemoryBytes / $chunk))) * $chunk)
                    }
                    return [long]$state.MemoryBytes
                }
                'memory_get_peak_usage' {
                    if ($callArgs.Count -gt 1) { Throw-PhpError 'ArgumentCountError' ('memory_get_peak_usage() expects at most 1 argument, ' + $callArgs.Count + ' given') }
                    $real = if ($callArgs.Count -eq 1) { ConvertTo-PhpBuiltinBoolean $callArgs[0] 'memory_get_peak_usage' 1 'real_usage' } else { $false }
                    if ($real) {
                        $chunk = [long]2097152
                        return ([long]([Math]::Max(1, [long][Math]::Ceiling([double]$state.PeakMemoryBytes / $chunk))) * $chunk)
                    }
                    return [long]$state.PeakMemoryBytes
                }
                'memory_reset_peak_usage' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('memory_reset_peak_usage() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    $state.PeakMemoryBytes = [long]$state.MemoryBytes
                    return $null
                }
                'gc_collect_cycles' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('gc_collect_cycles() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    if ([bool]$state.GcRunning) { return [long]0 }
                    if ($state.TrackedObjects.Count -eq 0 -and $state.TrackedArrays.Count -eq 0) { return [long]0 }
                    $hadPossibleRoots = ($state.GcPossibleRoots.Count -gt 0)
                    $state.GcRunning = $true
                    $savedGcBuiltinFrame = $state.ActiveBuiltinFrame
                    $state.ActiveBuiltinFrame = [pscustomobject]@{ Name='gc_collect_cycles'; Line=$state.Line; SourcePath=$state.ScriptName; Args=@() }
                    $sw = [System.Diagnostics.Stopwatch]::StartNew()
                    try {
                        $totalCollected = [long]0
                        $state['LastGcRanDestructors'] = $false
                        Reclaim-PhpUnreachableObjects $null $null $true $false $false
                        $totalCollected += [long]$state['LastGcCollected']
                        if ([bool]$state['LastGcRanDestructors'] -and ($state.TrackedObjects.Count -gt 0 -or $state.TrackedArrays.Count -gt 0)) {
                            Reclaim-PhpUnreachableObjects $null $null $true $false $false
                            $totalCollected += [long]$state['LastGcCollected']
                        }
                        if ($totalCollected -gt 0 -or $hadPossibleRoots) {
                            $state.GcCollected += $totalCollected
                            $state.GcRuns++
                        }
                        $state.GcCollectorTime += $sw.Elapsed.TotalSeconds
                        return [long]$totalCollected
                    } finally {
                        $state.ActiveBuiltinFrame = $savedGcBuiltinFrame
                        $state.GcRunning = $false
                    }
                }
                'header' {
                    Assert-PhpStringBuiltinArity 'header' $callArgs 1 3
                    [void](ConvertTo-PhpBuiltinBytes $callArgs[0] 'header' 1 'header')
                    if ($state.ContainsKey('OutputStarted') -and [bool]$state['OutputStarted']) {
                        Write-PhpDiagnostic 2 ('Cannot modify header information - headers already sent by (output started at ' + [string]$state['OutputStartFile'] + ':' + [long]$state['OutputStartLine'] + ')')
                    }
                    return $null
                }
                'headers_sent' {
                    if ($callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ('headers_sent() expects at most 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $fnCell = $null; $lnCell = $null; $hPos = 0
                    foreach ($ha in $callArgs) {
                        if ($null -ne $ha -and $ha.PSObject.Properties['PhpType'] -and $ha.PhpType -ceq 'named_argument') {
                            if ($ha.Name -ceq 'filename') { $fnCell = $ha.Value }
                            elseif ($ha.Name -ceq 'line') { $lnCell = $ha.Value }
                            else { Throw-PhpError 'Error' ('Unknown named parameter $' + $ha.Name) }
                        } else {
                            if ($hPos -eq 0) { $fnCell = $ha }
                            elseif ($hPos -eq 1) { $lnCell = $ha }
                            $hPos++
                        }
                    }
                    $strictCall = ([bool](Get-PhpDirectCallPolicy).ArgumentStrict)
                    $outStarted = ($state.ContainsKey('OutputStarted') -and [bool]$state['OutputStarted'])
                    $sentLine = if ($outStarted) { [long]$state['OutputStartLine'] } else { [long]0 }
                    $sentFile = if ($outStarted) { [string]$state['OutputStartFile'] } else { '' }
                    if (Is-PhpRefCell $lnCell) { Set-PhpRefCellValue $lnCell $sentLine $strictCall }
                    if (Is-PhpRefCell $fnCell) { Set-PhpRefCellValue $fnCell (To-PhpBytes $sentFile) $strictCall }
                    return $outStarted
                }
                'gc_enable' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('gc_enable() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    $state.GcEnabled = $true
                    $state.Ini['zend.enable_gc'] = '1'
                    return $null
                }
                'gc_disable' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('gc_disable() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    $state.GcEnabled = $false
                    $state.Ini['zend.enable_gc'] = '0'
                    return $null
                }
                'gc_enabled' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('gc_enabled() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return [bool]$state.GcEnabled
                }
                'gc_status' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('gc_status() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    $appTime = if ($null -ne $state.AppStopwatch) { [double]$state.AppStopwatch.Elapsed.TotalSeconds } else { [double]0.0 }
                    $st = New-PhpArray
                    Set-PhpArrayItem $st 'running' ([bool]$state.GcRunning) $false
                    Set-PhpArrayItem $st 'protected' ([bool]$state.GcProtected) $false
                    Set-PhpArrayItem $st 'full' ([bool]$state.GcFull) $false
                    Set-PhpArrayItem $st 'runs' ([long]$state.GcRuns) $false
                    Set-PhpArrayItem $st 'collected' ([long]$state.GcCollected) $false
                    Set-PhpArrayItem $st 'threshold' ([long]$state.GcThreshold) $false
                    Set-PhpArrayItem $st 'buffer_size' ([long]$state.GcBufferSize) $false
                    Set-PhpArrayItem $st 'roots' ([long]$state.GcPossibleRoots.Count) $false
                    Set-PhpArrayItem $st 'application_time' $appTime $false
                    Set-PhpArrayItem $st 'collector_time' ([double]$state.GcCollectorTime) $false
                    Set-PhpArrayItem $st 'destructor_time' ([double]$state.GcDestructorTime) $false
                    Set-PhpArrayItem $st 'free_time' ([double]$state.GcFreeTime) $false
                    return $st
                }
                'register_shutdown_function' {
                    if ($callArgs.Count -lt 1) {
                        Throw-PhpError 'ArgumentCountError' ('register_shutdown_function() expects at least 1 argument, 0 given')
                    }
                    $cb = Assert-PhpValueCallable $callArgs[0] 'register_shutdown_function'
                    $extraArgs = @(); if ($callArgs.Count -gt 1) { $extraArgs = @($callArgs[1..($callArgs.Count - 1)]) }
                    [void]$state.ShutdownFunctions.Add([pscustomobject]@{ Callback=$cb; Args=$extraArgs })
                    return $null
                }
                'time' {
                    if ($callArgs.Count -ne 0) { Throw-PhpError 'ArgumentCountError' ('time() expects exactly 0 arguments, ' + $callArgs.Count + ' given') }
                    return [long][DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
                }
                'microtime' {
                    if ($callArgs.Count -gt 1) { Throw-PhpError 'ArgumentCountError' ('microtime() expects at most 1 argument, ' + $callArgs.Count + ' given') }
                    $asFloat = if ($callArgs.Count -eq 1 -and $null -ne $callArgs[0]) { ConvertTo-PhpBuiltinBoolean $callArgs[0] 'microtime' 1 'as_float' } else { $false }
                    $nowTicks = [DateTimeOffset]::UtcNow.UtcTicks - 621355968000000000L
                    $sec = [long][Math]::Floor([double]$nowTicks / 10000000.0)
                    $sub = ([double]($nowTicks % 10000000L)) / 10000000.0
                    if ($asFloat) { return ([double]$sec + $sub) }
                    return (To-PhpBytes ($sub.ToString('0.00000000', [Globalization.CultureInfo]::InvariantCulture) + ' ' + $sec))
                }
                'hrtime' {
                    if ($callArgs.Count -gt 1) { Throw-PhpError 'ArgumentCountError' ('hrtime() expects at most 1 argument, ' + $callArgs.Count + ' given') }
                    $asNum = if ($callArgs.Count -eq 1 -and $null -ne $callArgs[0]) { ConvertTo-PhpBuiltinBoolean $callArgs[0] 'hrtime' 1 'as_number' } else { $false }
                    $ns = [long]([double][Diagnostics.Stopwatch]::GetTimestamp() * 1000000000.0 / [double][Diagnostics.Stopwatch]::Frequency)
                    if ($asNum) { return $ns }
                    $arr = New-PhpArray
                    Set-PhpArrayItem $arr $null ([long]($ns / 1000000000L)) $true
                    Set-PhpArrayItem $arr $null ([long]($ns % 1000000000L)) $true
                    return $arr
                }
                'checkdate' {
                    if ($callArgs.Count -ne 3) { Throw-PhpError 'ArgumentCountError' ('checkdate() expects exactly 3 arguments, ' + $callArgs.Count + ' given') }
                    $m = ConvertTo-PhpBuiltinInteger $callArgs[0] 'checkdate' 1 'month'
                    $d = ConvertTo-PhpBuiltinInteger $callArgs[1] 'checkdate' 2 'day'
                    $y = ConvertTo-PhpBuiltinInteger $callArgs[2] 'checkdate' 3 'year'
                    if ($y -lt 1 -or $y -gt 32767 -or $m -lt 1 -or $m -gt 12 -or $d -lt 1) { return $false }
                    return ($d -le [DateTime]::DaysInMonth([int]$y, [int]$m))
                }
                { $_ -in @('bcadd','bcsub','bcmul','bcdiv','bcmod','bcdivmod','bcpowmod','bcpow','bcsqrt','bccomp','bcscale','bcfloor','bcceil','bcround') } {
                    $bcFn = ConvertTo-PhpAsciiLower $name
                    $parseBcScaleOpt = {
                        param([int]$argIdx, [int]$argPos)
                        if ($callArgs.Count -gt $argIdx -and $null -ne $callArgs[$argIdx]) {
                            $scL = ConvertTo-PhpBuiltinInteger $callArgs[$argIdx] $bcFn $argPos 'scale'
                            if ($scL -lt 0 -or $scL -gt 2147483647) {
                                Throw-PhpError 'ValueError' ($bcFn + '(): Argument #' + $argPos + ' ($scale) must be between 0 and 2147483647')
                            }
                            if ($scL -gt 1048576) {
                                Add-PhpMemoryAllocation ([long]$scL + 64) $false
                            }
                            return [int]$scL
                        }
                        $defScL = [long](Get-PhpBcMathDefaultScaleInt)
                        if ($defScL -gt 1048576) {
                            Add-PhpMemoryAllocation ($defScL + 64) $false
                        }
                        return [int]$defScL
                    }
                    switch ($bcFn) {
                        'bcscale' {
                            Assert-PhpStringBuiltinArity 'bcscale' $callArgs 0 1
                            $prevSc = Get-PhpBcMathDefaultScaleInt
                            if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) {
                                $newScL = ConvertTo-PhpBuiltinInteger $callArgs[0] 'bcscale' 1 'scale'
                                if ($newScL -lt 0 -or $newScL -gt 2147483647) {
                                    Throw-PhpError 'ValueError' 'bcscale(): Argument #1 ($scale) must be between 0 and 2147483647'
                                }
                                $state.Ini['bcmath.scale'] = [string]$newScL
                            }
                            return [long]$prevSc
                        }
                        { $_ -in @('bcadd','bcsub','bcmul','bcdiv','bcmod') } {
                            Assert-PhpStringBuiltinArity $bcFn $callArgs 2 3
                            $s1 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] $bcFn 1 'num1')
                            $s2 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] $bcFn 2 'num2')
                            $sc = & $parseBcScaleOpt 2 3
                            $bcRes = switch ($bcFn) {
                                'bcadd' { [AllPhp.BcMathRuntime.PhpBcMathOps]::Add($s1, $s2, $true, $sc, 'bcadd', 'num1', 'num2', $null, $null) }
                                'bcsub' { [AllPhp.BcMathRuntime.PhpBcMathOps]::Sub($s1, $s2, $true, $sc, 'bcsub', 'num1', 'num2', $null, $null) }
                                'bcmul' { [AllPhp.BcMathRuntime.PhpBcMathOps]::Mul($s1, $s2, $true, $sc, 'bcmul', 'num1', 'num2', $null, $null) }
                                'bcdiv' { [AllPhp.BcMathRuntime.PhpBcMathOps]::Div($s1, $s2, $true, $sc, $false, 'bcdiv', 'num1', 'num2', $null, $null) }
                                'bcmod' { [AllPhp.BcMathRuntime.PhpBcMathOps]::Mod($s1, $s2, $true, $sc, $false, 'bcmod', 'num1', 'num2', $null, $null) }
                            }
                            return (Complete-PhpBcMathResult $bcRes $false)
                        }
                        'bcdivmod' {
                            Assert-PhpStringBuiltinArity 'bcdivmod' $callArgs 2 3
                            $s1 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'bcdivmod' 1 'num1')
                            $s2 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'bcdivmod' 2 'num2')
                            $sc = & $parseBcScaleOpt 2 3
                            $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::DivMod($s1, $s2, $true, $sc, $false, 'bcdivmod', 'num1', 'num2', $null)
                            if ($null -ne $bcRes.ErrorType) { Throw-PhpError $bcRes.ErrorType $bcRes.ErrorMessage }
                            $outArr = New-PhpArray
                            Set-PhpArrayItem $outArr $null (To-PhpBytes $bcRes.Quotient) $true
                            Set-PhpArrayItem $outArr $null (To-PhpBytes $bcRes.Remainder) $true
                            return $outArr
                        }
                        'bcpow' {
                            Assert-PhpStringBuiltinArity 'bcpow' $callArgs 2 3
                            $s1 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'bcpow' 1 'num')
                            $s2 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'bcpow' 2 'exponent')
                            $sc = & $parseBcScaleOpt 2 3
                            $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Pow($s1, $s2, $true, $sc, $false, $false, 'bcpow', 'num', 'exponent', $null, $null)
                            return (Complete-PhpBcMathResult $bcRes $false)
                        }
                        'bcpowmod' {
                            Assert-PhpStringBuiltinArity 'bcpowmod' $callArgs 3 4
                            $s1 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'bcpowmod' 1 'num')
                            $s2 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'bcpowmod' 2 'exponent')
                            $s3 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[2] 'bcpowmod' 3 'modulus')
                            $sc = & $parseBcScaleOpt 3 4
                            $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::PowMod($s1, $s2, $s3, $true, $sc, 'bcpowmod', 'num', 'exponent', 'modulus')
                            return (Complete-PhpBcMathResult $bcRes $false)
                        }
                        'bcsqrt' {
                            Assert-PhpStringBuiltinArity 'bcsqrt' $callArgs 1 2
                            $s1 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'bcsqrt' 1 'num')
                            $sc = & $parseBcScaleOpt 1 2
                            $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Sqrt($s1, $true, $sc, $false, 'bcsqrt', 'num')
                            return (Complete-PhpBcMathResult $bcRes $false)
                        }
                        'bccomp' {
                            Assert-PhpStringBuiltinArity 'bccomp' $callArgs 2 3
                            $s1 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'bccomp' 1 'num1')
                            $s2 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'bccomp' 2 'num2')
                            $sc = & $parseBcScaleOpt 2 3
                            $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Comp($s1, $s2, $true, $sc, 'bccomp', 'num1', 'num2', $null)
                            if ($null -ne $bcRes.ErrorType) { Throw-PhpError $bcRes.ErrorType $bcRes.ErrorMessage }
                            return [long]$bcRes.Compare
                        }
                        'bcfloor' {
                            Assert-PhpStringBuiltinArity 'bcfloor' $callArgs 1 1
                            $s1 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'bcfloor' 1 'num')
                            $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Floor($s1, 'bcfloor')
                            return (Complete-PhpBcMathResult $bcRes $false)
                        }
                        'bcceil' {
                            Assert-PhpStringBuiltinArity 'bcceil' $callArgs 1 1
                            $s1 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'bcceil' 1 'num')
                            $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Ceil($s1, 'bcceil')
                            return (Complete-PhpBcMathResult $bcRes $false)
                        }
                        'bcround' {
                            Assert-PhpStringBuiltinArity 'bcround' $callArgs 1 3
                            $s1 = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'bcround' 1 'num')
                            $prec = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'bcround' 2 'precision' } else { [long]0 }
                            $modeInt = 0
                            if ($callArgs.Count -ge 3) {
                                $mArg = $callArgs[2]
                                if (Is-PhpRefCell $mArg) { $mArg = $mArg.Value }
                                if (-not ((Is-PhpObject $mArg) -and $mArg.PSObject.Properties['EnumCase'] -and (Test-PhpNameEqual ([string]$mArg.Class) 'RoundingMode'))) {
                                    $tActual = Get-PhpStrictUnionActualType $mArg
                                    Throw-PhpError 'TypeError' ('bcround(): Argument #3 ($mode) must be of type RoundingMode, ' + $tActual + ' given')
                                }
                                $modeInt = Resolve-PhpBcMathRoundingModeInt $mArg
                            }
                            $bcRes = [AllPhp.BcMathRuntime.PhpBcMathOps]::Round($s1, $prec, $modeInt, 'bcround')
                            return (Complete-PhpBcMathResult $bcRes $false)
                        }
                    }
                }
                { $_ -in @('xmlwriter_open_uri','xmlwriter_open_memory','xmlwriter_set_indent','xmlwriter_set_indent_string','xmlwriter_start_comment','xmlwriter_end_comment','xmlwriter_start_attribute','xmlwriter_end_attribute','xmlwriter_write_attribute','xmlwriter_start_attribute_ns','xmlwriter_write_attribute_ns','xmlwriter_start_element','xmlwriter_end_element','xmlwriter_full_end_element','xmlwriter_start_element_ns','xmlwriter_write_element','xmlwriter_write_element_ns','xmlwriter_start_pi','xmlwriter_end_pi','xmlwriter_write_pi','xmlwriter_start_cdata','xmlwriter_end_cdata','xmlwriter_write_cdata','xmlwriter_text','xmlwriter_write_raw','xmlwriter_start_document','xmlwriter_end_document','xmlwriter_write_comment','xmlwriter_start_dtd','xmlwriter_end_dtd','xmlwriter_write_dtd','xmlwriter_start_dtd_element','xmlwriter_end_dtd_element','xmlwriter_write_dtd_element','xmlwriter_start_dtd_attlist','xmlwriter_end_dtd_attlist','xmlwriter_write_dtd_attlist','xmlwriter_start_dtd_entity','xmlwriter_end_dtd_entity','xmlwriter_write_dtd_entity','xmlwriter_output_memory','xmlwriter_flush') } {
                    if (-not $state.PreludeLoaded) { Ensure-PhpPrelude }
                    $xwFn = ConvertTo-PhpAsciiLower $name
                    if ($xwFn -ceq 'xmlwriter_open_memory') {
                        Assert-PhpStringBuiltinArity 'xmlwriter_open_memory' $callArgs 0 0
                        $inst = Invoke-PhpExpr ([pscustomobject]@{ Kind = 'new'; Name = 'XMLWriter'; Args = @() })
                        [void](Invoke-PhpXmlWriterOp 'XMLWriter::openMemory' $inst @())
                        return $inst
                    }
                    if ($xwFn -ceq 'xmlwriter_open_uri') {
                        Assert-PhpStringBuiltinArity 'xmlwriter_open_uri' $callArgs 1 1
                        $uBytes = ConvertTo-PhpBuiltinBytes $callArgs[0] 'xmlwriter_open_uri' 1 'uri'
                        $inst = Invoke-PhpExpr ([pscustomobject]@{ Kind = 'new'; Name = 'XMLWriter'; Args = @() })
                        $ok = Invoke-PhpXmlWriterOp 'XMLWriter::openUri' $inst @($uBytes, (To-PhpBytes 'xmlwriter_open_uri'), [long]1)
                        if (-not [bool]$ok) { return $false }
                        return $inst
                    }
                    if ($callArgs.Count -lt 1) { Throw-PhpError 'ArgumentCountError' ($xwFn + '() expects at least 1 argument, 0 given') }
                    $xwInst = $callArgs[0]; if (Is-PhpRefCell $xwInst) { $xwInst = $xwInst.Value }
                    if (-not ((Is-PhpObject $xwInst) -and (Test-PhpInstanceOf $xwInst.Class 'XMLWriter'))) {
                        Throw-PhpError 'TypeError' ($xwFn + '(): Argument #1 ($writer) must be of type XMLWriter, ' + (Get-PhpBuiltinTypeName $xwInst) + ' given')
                    }
                    $strOpt = {
                        param([int]$idx, [string]$pName)
                        if ($callArgs.Count -le $idx -or $null -eq $callArgs[$idx]) { return $null }
                        return (ConvertTo-PhpBuiltinBytes $callArgs[$idx] $xwFn ($idx + 1) $pName)
                    }
                    $strReq = {
                        param([int]$idx, [string]$pName)
                        return (ConvertTo-PhpBuiltinBytes $callArgs[$idx] $xwFn ($idx + 1) $pName)
                    }
                    $boolArg = {
                        param([int]$idx, [string]$pName, [bool]$defVal)
                        if ($callArgs.Count -le $idx) { return $defVal }
                        return (ConvertTo-PhpBuiltinBoolean $callArgs[$idx] $xwFn ($idx + 1) $pName)
                    }
                    switch ($xwFn) {
                        'xmlwriter_set_indent'        { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::setIndent' $xwInst @((& $boolArg 1 'enable' $false))) }
                        'xmlwriter_set_indent_string' { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::setIndentString' $xwInst @((& $strReq 1 'indentation'))) }
                        'xmlwriter_start_comment'     { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::startComment' $xwInst @()) }
                        'xmlwriter_end_comment'       { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::endComment' $xwInst @()) }
                        'xmlwriter_start_attribute'   { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::startAttribute' $xwInst @((& $strReq 1 'name'), (To-PhpBytes $xwFn), [long]2)) }
                        'xmlwriter_end_attribute'     { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::endAttribute' $xwInst @()) }
                        'xmlwriter_write_attribute'   { Assert-PhpStringBuiltinArity $xwFn $callArgs 3 3; return (Invoke-PhpXmlWriterOp 'XMLWriter::writeAttribute' $xwInst @((& $strReq 1 'name'), (& $strReq 2 'value'), (To-PhpBytes $xwFn), [long]2)) }
                        'xmlwriter_start_attribute_ns'{ Assert-PhpStringBuiltinArity $xwFn $callArgs 4 4; return (Invoke-PhpXmlWriterOp 'XMLWriter::startAttributeNs' $xwInst @((& $strOpt 1 'prefix'), (& $strReq 2 'name'), (& $strOpt 3 'namespace'), (To-PhpBytes $xwFn), [long]2)) }
                        'xmlwriter_write_attribute_ns'{ Assert-PhpStringBuiltinArity $xwFn $callArgs 5 5; return (Invoke-PhpXmlWriterOp 'XMLWriter::writeAttributeNs' $xwInst @((& $strOpt 1 'prefix'), (& $strReq 2 'name'), (& $strOpt 3 'namespace'), (& $strReq 4 'value'), (To-PhpBytes $xwFn), [long]2)) }
                        'xmlwriter_start_element'     { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::startElement' $xwInst @((& $strReq 1 'name'), (To-PhpBytes $xwFn))) }
                        'xmlwriter_end_element'       { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::endElement' $xwInst @($false)) }
                        'xmlwriter_full_end_element'  { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::endElement' $xwInst @($true)) }
                        'xmlwriter_start_element_ns'  { Assert-PhpStringBuiltinArity $xwFn $callArgs 4 4; return (Invoke-PhpXmlWriterOp 'XMLWriter::startElementNs' $xwInst @((& $strOpt 1 'prefix'), (& $strReq 2 'name'), (& $strOpt 3 'namespace'), (To-PhpBytes $xwFn))) }
                        'xmlwriter_write_element'     { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 3; return (Invoke-PhpXmlWriterOp 'XMLWriter::writeElement' $xwInst @((& $strReq 1 'name'), (& $strOpt 2 'content'), (To-PhpBytes $xwFn))) }
                        'xmlwriter_write_element_ns'  { Assert-PhpStringBuiltinArity $xwFn $callArgs 4 5; return (Invoke-PhpXmlWriterOp 'XMLWriter::writeElementNs' $xwInst @((& $strOpt 1 'prefix'), (& $strReq 2 'name'), (& $strOpt 3 'namespace'), (& $strOpt 4 'content'), (To-PhpBytes $xwFn))) }
                        'xmlwriter_start_pi'          { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::startPi' $xwInst @((& $strReq 1 'target'), (To-PhpBytes $xwFn), [long]2)) }
                        'xmlwriter_end_pi'            { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::endPi' $xwInst @()) }
                        'xmlwriter_write_pi'          { Assert-PhpStringBuiltinArity $xwFn $callArgs 3 3; return (Invoke-PhpXmlWriterOp 'XMLWriter::writePi' $xwInst @((& $strReq 1 'target'), (& $strReq 2 'content'), (To-PhpBytes $xwFn), [long]2)) }
                        'xmlwriter_start_cdata'       { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::startCdata' $xwInst @()) }
                        'xmlwriter_end_cdata'         { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::endCdata' $xwInst @()) }
                        'xmlwriter_write_cdata'       { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::writeCdata' $xwInst @((& $strReq 1 'content'))) }
                        'xmlwriter_text'              { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::text' $xwInst @((& $strReq 1 'content'))) }
                        'xmlwriter_write_raw'         { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::writeRaw' $xwInst @((& $strReq 1 'content'))) }
                        'xmlwriter_start_document'    { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 4; $vArg = if ($callArgs.Count -ge 2) { (& $strOpt 1 'version') } else { To-PhpBytes '1.0' }; return (Invoke-PhpXmlWriterOp 'XMLWriter::startDocument' $xwInst @($vArg, (& $strOpt 2 'encoding'), (& $strOpt 3 'standalone'))) }
                        'xmlwriter_end_document'      { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::endDocument' $xwInst @()) }
                        'xmlwriter_write_comment'     { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::writeComment' $xwInst @((& $strReq 1 'content'))) }
                        'xmlwriter_start_dtd'         { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 4; return (Invoke-PhpXmlWriterOp 'XMLWriter::startDtd' $xwInst @((& $strReq 1 'qualifiedName'), (& $strOpt 2 'publicId'), (& $strOpt 3 'systemId'))) }
                        'xmlwriter_end_dtd'           { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::endDtd' $xwInst @()) }
                        'xmlwriter_write_dtd'         { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 5; return (Invoke-PhpXmlWriterOp 'XMLWriter::writeDtd' $xwInst @((& $strReq 1 'name'), (& $strOpt 2 'publicId'), (& $strOpt 3 'systemId'), (& $strOpt 4 'content'))) }
                        'xmlwriter_start_dtd_element' { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::startDtdElement' $xwInst @((& $strReq 1 'qualifiedName'))) }
                        'xmlwriter_end_dtd_element'   { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::endDtdElement' $xwInst @()) }
                        'xmlwriter_write_dtd_element' { Assert-PhpStringBuiltinArity $xwFn $callArgs 3 3; return (Invoke-PhpXmlWriterOp 'XMLWriter::writeDtdElement' $xwInst @((& $strReq 1 'name'), (& $strReq 2 'content'))) }
                        'xmlwriter_start_dtd_attlist' { Assert-PhpStringBuiltinArity $xwFn $callArgs 2 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::startDtdAttlist' $xwInst @((& $strReq 1 'name'))) }
                        'xmlwriter_end_dtd_attlist'   { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::endDtdAttlist' $xwInst @()) }
                        'xmlwriter_write_dtd_attlist' { Assert-PhpStringBuiltinArity $xwFn $callArgs 3 3; return (Invoke-PhpXmlWriterOp 'XMLWriter::writeDtdAttlist' $xwInst @((& $strReq 1 'name'), (& $strReq 2 'content'))) }
                        'xmlwriter_start_dtd_entity'  { Assert-PhpStringBuiltinArity $xwFn $callArgs 3 3; return (Invoke-PhpXmlWriterOp 'XMLWriter::startDtdEntity' $xwInst @((& $strReq 1 'name'), (& $boolArg 2 'isParam' $false))) }
                        'xmlwriter_end_dtd_entity'    { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 1; return (Invoke-PhpXmlWriterOp 'XMLWriter::endDtdEntity' $xwInst @()) }
                        'xmlwriter_write_dtd_entity'  { Assert-PhpStringBuiltinArity $xwFn $callArgs 3 7; return (Invoke-PhpXmlWriterOp 'XMLWriter::writeDtdEntity' $xwInst @((& $strReq 1 'name'), (& $strReq 2 'content'), (& $boolArg 3 'isParam' $false), (& $strOpt 4 'publicId'), (& $strOpt 5 'systemId'), (& $strOpt 6 'notationData'))) }
                        'xmlwriter_output_memory'     { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::outputMemory' $xwInst @((& $boolArg 1 'flush' $true))) }
                        'xmlwriter_flush'             { Assert-PhpStringBuiltinArity $xwFn $callArgs 1 2; return (Invoke-PhpXmlWriterOp 'XMLWriter::flush' $xwInst @((& $boolArg 1 'empty' $true))) }
                    }
                }
                { $_ -in @('libxml_set_streams_context','libxml_use_internal_errors','libxml_get_last_error','libxml_get_errors','libxml_clear_errors','libxml_disable_entity_loader','libxml_set_external_entity_loader','libxml_get_external_entity_loader') } {
                    $lxFn = ConvertTo-PhpAsciiLower $name
                    switch ($lxFn) {
                        'libxml_use_internal_errors' {
                            Assert-PhpStringBuiltinArity 'libxml_use_internal_errors' $callArgs 0 1
                            $prev = ($state.ContainsKey('LibXmlUseInternalErrors') -and [bool]$state['LibXmlUseInternalErrors'])
                            if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) {
                                $state['LibXmlUseInternalErrors'] = ConvertTo-PhpBuiltinBoolean $callArgs[0] 'libxml_use_internal_errors' 1 'use_errors'
                            }
                            return [bool]$prev
                        }
                        'libxml_get_errors' {
                            Assert-PhpStringBuiltinArity 'libxml_get_errors' $callArgs 0 0
                            $arr = New-PhpArray
                            if ($state.ContainsKey('LibXmlErrors') -and $null -ne $state['LibXmlErrors']) {
                                foreach ($eo in $state['LibXmlErrors']) {
                                    Set-PhpArrayItem $arr $null $eo $true
                                }
                            }
                            return $arr
                        }
                        'libxml_get_last_error' {
                            Assert-PhpStringBuiltinArity 'libxml_get_last_error' $callArgs 0 0
                            if ($state.ContainsKey('LibXmlErrors') -and $null -ne $state['LibXmlErrors'] -and $state['LibXmlErrors'].Count -gt 0) {
                                return $state['LibXmlErrors'][$state['LibXmlErrors'].Count - 1]
                            }
                            return $false
                        }
                        'libxml_clear_errors' {
                            Assert-PhpStringBuiltinArity 'libxml_clear_errors' $callArgs 0 0
                            $state['LibXmlErrors'] = [System.Collections.Generic.List[object]]::new()
                            return $null
                        }
                        'libxml_set_streams_context' {
                            Assert-PhpStringBuiltinArity 'libxml_set_streams_context' $callArgs 1 1
                            $ctx = $callArgs[0]; if (Is-PhpRefCell $ctx) { $ctx = $ctx.Value }
                            if ($null -eq $ctx -or -not ($ctx -is [pscustomobject]) -or -not ($ctx.PSObject.Properties['IsPhpResource'] -and [bool]$ctx.IsPhpResource)) {
                                Throw-PhpError 'TypeError' ('libxml_set_streams_context(): Argument #1 ($context) must be of type resource, ' + (Get-PhpBuiltinTypeName $ctx) + ' given')
                            }
                            if ($ctx.Class -cne 'stream-context') {
                                Throw-PhpError 'TypeError' 'libxml_set_streams_context(): supplied resource is not a valid Stream-Context resource'
                            }
                            $state['LibXmlStreamsContext'] = $ctx
                            return $null
                        }
                        'libxml_disable_entity_loader' {
                            Assert-PhpStringBuiltinArity 'libxml_disable_entity_loader' $callArgs 0 1
                            Write-PhpDiagnostic 8192 'Function libxml_disable_entity_loader() is deprecated since 8.0, as external entity loading is disabled by default'
                            $prevDis = if ($state.ContainsKey('LibXmlEntityLoaderDisabled')) { [bool]$state['LibXmlEntityLoaderDisabled'] } else { $true }
                            if ($callArgs.Count -ge 1) {
                                $state['LibXmlEntityLoaderDisabled'] = ConvertTo-PhpBuiltinBoolean $callArgs[0] 'libxml_disable_entity_loader' 1 'disable'
                            }
                            return [bool]$prevDis
                        }
                        'libxml_set_external_entity_loader' {
                            Assert-PhpStringBuiltinArity 'libxml_set_external_entity_loader' $callArgs 1 1
                            $cb = $callArgs[0]; if (Is-PhpRefCell $cb) { $cb = $cb.Value }
                            if ($null -eq $cb) {
                                $state['LibXmlExternalEntityLoader'] = $null
                                return $true
                            }
                            [void](Assert-PhpValueCallable $cb 'libxml_set_external_entity_loader')
                            $state['LibXmlExternalEntityLoader'] = $cb
                            return $true
                        }
                        'libxml_get_external_entity_loader' {
                            Assert-PhpStringBuiltinArity 'libxml_get_external_entity_loader' $callArgs 0 0
                            if ($state.ContainsKey('LibXmlExternalEntityLoader')) { return $state['LibXmlExternalEntityLoader'] }
                            return $null
                        }
                    }
                }
                'phpinfo' {
                    Assert-PhpStringBuiltinArity 'phpinfo' $callArgs 0 1
                    $piFlags = if ($callArgs.Count -ge 1) { ConvertTo-PhpBuiltinInteger $callArgs[0] 'phpinfo' 1 'flags' } else { [long]-1 }
                    $sbInfo = [System.Text.StringBuilder]::new()
                    if (($piFlags -band 1) -ne 0) {
                        [void]$sbInfo.Append("phpinfo()`nPHP Version => 8.5.12`n`n")
                    }
                    if (($piFlags -band 8) -ne 0) {
                        [void]$sbInfo.Append("xml`n`nXML Support => active`nXML Namespace Support => active`nlibxml2 Version => 2.11.9`n")
                    }
                    Write-PhpBytes ([AllPhp.ByteValues.PhpBytes]::FromUtf8($sbInfo.ToString()))
                    return $true
                }
                { $_ -in @('xml_parser_create','xml_parser_create_ns','xml_set_object','xml_set_element_handler','xml_set_character_data_handler','xml_set_processing_instruction_handler','xml_set_default_handler','xml_set_unparsed_entity_decl_handler','xml_set_notation_decl_handler','xml_set_external_entity_ref_handler','xml_set_start_namespace_decl_handler','xml_set_end_namespace_decl_handler','xml_parse','xml_parse_into_struct','xml_get_error_code','xml_error_string','xml_get_current_line_number','xml_get_current_column_number','xml_get_current_byte_index','xml_parser_free','xml_parser_set_option','xml_parser_get_option') } {
                    $xmlFn = ConvertTo-PhpAsciiLower $name
                    $assertXmlParser = {
                        param($argVal, [string]$fnDisp)
                        $pv = $argVal; if (Is-PhpRefCell $pv) { $pv = $pv.Value }
                        if (-not (Is-PhpObject $pv) -or $pv.Class -cne 'XMLParser' -or -not $pv.PSObject.Properties['XmlParser']) {
                            Throw-PhpError 'TypeError' ($fnDisp + '(): Argument #1 ($parser) must be of type XMLParser, ' + (Get-PhpBuiltinTypeName $pv) + ' given')
                        }
                        return $pv
                    }
                    $resolveXmlHandlerArg = {
                        param([string]$fnDisp, [int]$argNum, [string]$paramName, $rawArg, $boundObj, [ref]$depEmittedRef)
                        $v = $rawArg; if (Is-PhpRefCell $v) { $v = $v.Value }
                        if ($null -eq $v) { return $null }
                        if ($v.PSObject.Properties['PhpType'] -and $v.PhpType -in @('closure','first_class_callable','forwarded_callable')) {
                            return @{ Kind='callable'; Target=$v; SetViaFn=$fnDisp }
                        }
                        if (Is-PhpObject $v) {
                            if ($null -ne (Find-OptionalPhpMethod $v.Class '__invoke')) {
                                return @{ Kind='callable'; Target=$v; SetViaFn=$fnDisp }
                            }
                            Throw-PhpError 'TypeError' ($fnDisp + '(): Argument #' + $argNum + ' ($' + $paramName + ') must be of type callable|string|null')
                        }
                        if (Is-PhpArray $v) {
                            try {
                                $cbArr = Assert-PhpValueCallable $v $fnDisp
                                return @{ Kind='callable'; Target=$cbArr; SetViaFn=$fnDisp }
                            } catch {
                                Remove-PhpCaughtThrown $_
                                $errNum = $argNum
                                $errPName = $paramName
                                if ($fnDisp -ceq 'xml_set_element_handler') {
                                    $errNum = 2
                                    $errPName = 'start_handler'
                                }
                                Throw-PhpError 'TypeError' ($fnDisp + '(): Argument #' + $errNum + ' ($' + $errPName + ') must be of type callable|string|null')
                            }
                        }
                        if (Is-PhpStringValue $v) {
                            $sText = Get-PhpHostText $v
                            if ($sText.Length -gt 0) {
                                $isDirectCallable = $false
                                $cbStrRes = $null
                                try {
                                    $cbStrRes = Assert-PhpValueCallable $sText $fnDisp
                                    $isDirectCallable = $true
                                } catch {
                                    Remove-PhpCaughtThrown $_
                                }
                                if ($isDirectCallable) {
                                    return @{ Kind='callable'; Target=$cbStrRes; SetViaFn=$fnDisp }
                                }
                            }
                            if (-not [bool]$depEmittedRef.Value) {
                                Write-PhpDiagnostic 8192 ($fnDisp + '(): Passing non-callable strings is deprecated since 8.4')
                                $depEmittedRef.Value = $true
                            }
                            if ($sText.Length -eq 0) { return $null }
                            if ($null -eq $boundObj) {
                                Throw-PhpError 'ValueError' ($fnDisp + '(): Argument #' + $argNum + ' ($' + $paramName + ') an object must be set via xml_set_object() to be able to lookup method')
                            }
                            $hasM = ($null -ne (Find-OptionalPhpMethod $boundObj.Class $sText)) -or ($null -ne (Find-OptionalPhpMethod $boundObj.Class '__call'))
                            if (-not $hasM) {
                                Throw-PhpError 'ValueError' ($fnDisp + '(): Argument #' + $argNum + ' ($' + $paramName + ') method ' + $boundObj.Class + '::' + $sText + '() does not exist')
                            }
                            return @{ Kind='object_method'; MethodName=$sText; SetViaFn=$fnDisp }
                        }
                        Throw-PhpError 'TypeError' ($fnDisp + '(): Argument #' + $argNum + ' ($' + $paramName + ') must be of type callable|string|null')
                    }
                    $invokeXmlHandler = {
                        param($pObj, $hSpec, [object[]]$evArgs)
                        if ($null -eq $hSpec) { return $null }
                        if ($hSpec.Kind -ceq 'object_method') {
                            $targetObj = $pObj.XmlBoundObject
                            if ($null -eq $targetObj) { return $null }
                            $mDef = Find-OptionalPhpMethod $targetObj.Class $hSpec.MethodName
                            if ($null -ne $mDef -and -not $mDef.Static) {
                                return (Invoke-PhpMethod $targetObj $hSpec.MethodName $evArgs)
                            }
                            $callMagic = Find-OptionalPhpMethod $targetObj.Class '__call'
                            if ($null -ne $callMagic) {
                                $cArr = New-PhpArray
                                foreach ($ea in $evArgs) { Set-PhpArrayItem $cArr $null $ea $true }
                                return (Invoke-PhpMethod $targetObj '__call' @((To-PhpBytes $hSpec.MethodName), $cArr))
                            }
                            return $null
                        }
                        return (Invoke-PhpValueCallable $hSpec.Target $evArgs '' $null $true)
                    }
                    $getRefArr = {
                        param($cell)
                        if ($null -eq $cell -or -not (Is-PhpRefCell $cell)) { return $null }
                        $tv = $cell.Value
                        if (Is-PhpArray $tv) { return $tv }
                        return $null
                    }
                    $peekNextSlotIdx = {
                        param($a)
                        if ($null -eq $a) { return [long]0 }
                        if ([long]$a.NextIndex -eq [long]::MinValue) { return [long]0 }
                        return [long]$a.NextIndex
                    }
                    $appendStructIdx = {
                        param($idxArr, [AllPhp.ByteValues.PhpBytes]$tagPhp, [long]$nodeNum)
                        if ($null -eq $idxArr) { return }
                        $idxKey = To-PhpKey $tagPhp
                        if ($idxArr.Items.Contains($idxKey) -and (Is-PhpArray $idxArr.Items[$idxKey])) {
                            Set-PhpArrayItem $idxArr.Items[$idxKey] $null ([long]$nodeNum) $true
                        } else {
                            $newArr = New-PhpArray
                            Set-PhpArrayItem $newArr $null ([long]$nodeNum) $true
                            Set-PhpArrayItem $idxArr $tagPhp $newArr $false
                        }
                    }
                    $runXmlParseLoop = {
                        param($pObj, [byte[]]$dataBytes, [bool]$isFinal, [bool]$buildStruct, $valsCell, $idxCell)
                        $xp = $pObj.XmlParser
                        if ($xp.IsParsing) {
                            if ($buildStruct) {
                                Write-PhpDiagnostic 2 'xml_parse_into_struct(): Parser must not be called recursively'
                                return @{ Ok=$false; ReturnFalse=$true }
                            }
                            Throw-PhpError 'Error' 'Parser must not be called recursively'
                        }
                        if ($buildStruct) {
                            if (Is-PhpRefCell $valsCell) { Set-PhpRefCellValue $valsCell (New-PhpArray) $false }
                            if (Is-PhpRefCell $idxCell) { Set-PhpRefCellValue $idxCell (New-PhpArray) $false }
                        }
                        $xp.IsParsing = $true
                        $xp.BuildStructMode = $buildStruct
                        $xp.MemoryBudgetBytes = if ($state.MemoryLimitBytes -ge 0) { [long][Math]::Max(1L, $state.MemoryLimitBytes - [long]$state.MemoryBytes) } else { [long]-1 }
                        $structTagStack = $null
                        $structLevel = 0
                        $lastNodeRef = $null
                        $lastNodeLvl = 0
                        $lastNodeType = ''
                        $depthExceeded = $false
                        if ($buildStruct) {
                            $structTagStack = [System.Collections.Generic.Stack[byte[]]]::new()
                        }
                        $checkOom = {
                            if ($xp.OomTriggered) {
                                Throw-PhpRuntimeFatalError ('Allowed memory size of ' + $state.MemoryLimitBytes + ' bytes exhausted (tried to allocate ' + $xp.OomNeededBytes + ' bytes)')
                            }
                        }
                        try {
                            $xp.Feed($dataBytes, $isFinal)
                            while ($true) {
                                $ev = $xp.StepNextEvent()
                                & $checkOom
                                if ($null -eq $ev) { break }
                                $handlers = $pObj.XmlHandlers
                                switch ([int]$ev.Kind) {
                                    1 { # StartElement
                                        $elBytesVal = [AllPhp.ByteValues.PhpBytes]::FromBytes($ev.NameBytes)
                                        $hasElHandler = ($handlers.ContainsKey('start_element') -and $null -ne $handlers['start_element'])
                                        $hasDefHandler = ($handlers.ContainsKey('default') -and $null -ne $handlers['default'])
                                        if ($hasElHandler -or $buildStruct) {
                                            $attrEst = [long]($ev.NameBytes.Length + $ev.Attributes.Count * 160)
                                            if ($state.MemoryLimitBytes -ge 0 -and $attrEst -gt 4096) {
                                                Add-PhpMemoryAllocation $attrEst
                                            }
                                            $attrsArr = New-PhpArray
                                            foreach ($at in $ev.Attributes) {
                                                $ak = [AllPhp.ByteValues.PhpBytes]::FromBytes($at.NameBytes)
                                                $av = [AllPhp.ByteValues.PhpBytes]::FromBytes($at.ValueBytes)
                                                if ($state.MemoryLimitBytes -ge 0 -and $at.NameBytes.Length -gt 256) {
                                                    Add-PhpMemoryAllocation ([long]($at.NameBytes.Length + $at.ValueBytes.Length + 64))
                                                }
                                                Set-PhpArrayItem $attrsArr $ak $av $false
                                            }
                                        }
                                        if ($hasElHandler) {
                                            [void](& $invokeXmlHandler $pObj $handlers['start_element'] @($pObj, $elBytesVal, $attrsArr))
                                        } elseif ($hasDefHandler -and $ev.DataBytes.Length -gt 0) {
                                            [void](& $invokeXmlHandler $pObj $handlers['default'] @($pObj, ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.DataBytes))))
                                        }
                                        if ($buildStruct) {
                                            if ($structLevel -ge 255) {
                                                if (-not $depthExceeded) {
                                                    $depthExceeded = $true
                                                    Write-PhpDiagnostic 2 'xml_parse_into_struct(): Maximum depth exceeded - Results truncated'
                                                }
                                                break
                                            }
                                            if ($state.MemoryLimitBytes -ge 0) {
                                                Add-PhpMemoryAllocation ([long](512 + $ev.NameBytes.Length))
                                            }
                                            $structLevel++
                                            $tagPhp = $elBytesVal
                                            $vArrCur = & $getRefArr $valsCell
                                            $iArrCur = & $getRefArr $idxCell
                                            $nextSlotIdx = & $peekNextSlotIdx $vArrCur
                                            if ($null -ne $iArrCur) {
                                                & $appendStructIdx $iArrCur $tagPhp $nextSlotIdx
                                            }
                                            if ($null -ne $vArrCur) {
                                                $nodeArr = New-PhpArray
                                                Set-PhpArrayItem $nodeArr (To-PhpBytes 'tag') $tagPhp $false
                                                Set-PhpArrayItem $nodeArr (To-PhpBytes 'type') (To-PhpBytes 'open') $false
                                                Set-PhpArrayItem $nodeArr (To-PhpBytes 'level') ([long]$structLevel) $false
                                                if ($ev.Attributes.Count -gt 0) {
                                                    Set-PhpArrayItem $nodeArr (To-PhpBytes 'attributes') $attrsArr $false
                                                }
                                                $appKey = Allocate-PhpAppendKey $vArrCur
                                                $nodeCopy = Copy-PhpValue $nodeArr
                                                $vArrCur.Items[$appKey] = $nodeCopy
                                                if ($appKey.IsInteger) { Update-PhpNextIndex $vArrCur ([long]$appKey.IntegerValue) }
                                                Add-PhpTraversalEntry $vArrCur $appKey
                                                $lastNodeRef = $nodeCopy
                                            } else {
                                                $lastNodeRef = $null
                                            }
                                            $lastNodeLvl = $structLevel
                                            $lastNodeType = 'open'
                                            $structTagStack.Push($ev.NameBytes)
                                        }
                                    }
                                    2 { # EndElement
                                        $elBytesVal = [AllPhp.ByteValues.PhpBytes]::FromBytes($ev.NameBytes)
                                        $hasEndHandler = ($handlers.ContainsKey('end_element') -and $null -ne $handlers['end_element'])
                                        $hasDefHandler = ($handlers.ContainsKey('default') -and $null -ne $handlers['default'])
                                        if ($hasEndHandler) {
                                            [void](& $invokeXmlHandler $pObj $handlers['end_element'] @($pObj, $elBytesVal))
                                        } elseif ($hasDefHandler -and $ev.DataBytes.Length -gt 0) {
                                            [void](& $invokeXmlHandler $pObj $handlers['default'] @($pObj, ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.DataBytes))))
                                        }
                                        if ($buildStruct -and -not $depthExceeded -and $structTagStack.Count -gt 0) {
                                            $popTagBytes = $structTagStack.Pop()
                                            if ($null -ne $lastNodeRef -and $lastNodeType -ceq 'open' -and $lastNodeLvl -eq $structLevel) {
                                                Set-PhpArrayItem $lastNodeRef (To-PhpBytes 'type') (To-PhpBytes 'complete') $false
                                                $lastNodeType = 'complete'
                                            } else {
                                                if ($state.MemoryLimitBytes -ge 0) { Add-PhpMemoryAllocation 192 }
                                                $vArrCur = & $getRefArr $valsCell
                                                $iArrCur = & $getRefArr $idxCell
                                                $tagPhpC = [AllPhp.ByteValues.PhpBytes]::FromBytes($popTagBytes)
                                                $nextSlotIdx = & $peekNextSlotIdx $vArrCur
                                                if ($null -ne $iArrCur) {
                                                    & $appendStructIdx $iArrCur $tagPhpC $nextSlotIdx
                                                }
                                                if ($null -ne $vArrCur) {
                                                    $cNode = New-PhpArray
                                                    Set-PhpArrayItem $cNode (To-PhpBytes 'tag') $tagPhpC $false
                                                    Set-PhpArrayItem $cNode (To-PhpBytes 'type') (To-PhpBytes 'close') $false
                                                    Set-PhpArrayItem $cNode (To-PhpBytes 'level') ([long]$structLevel) $false
                                                    $appKey = Allocate-PhpAppendKey $vArrCur
                                                    $cNodeCopy = Copy-PhpValue $cNode
                                                    $vArrCur.Items[$appKey] = $cNodeCopy
                                                    if ($appKey.IsInteger) { Update-PhpNextIndex $vArrCur ([long]$appKey.IntegerValue) }
                                                    Add-PhpTraversalEntry $vArrCur $appKey
                                                    $lastNodeRef = $cNodeCopy
                                                } else {
                                                    $lastNodeRef = $null
                                                }
                                                $lastNodeLvl = $structLevel
                                                $lastNodeType = 'close'
                                            }
                                            $structLevel--
                                        }
                                    }
                                    3 { # CharacterData
                                        $cdBytes = [AllPhp.ByteValues.PhpBytes]::FromBytes($ev.DataBytes)
                                        $hasCdHandler = ($handlers.ContainsKey('character_data') -and $null -ne $handlers['character_data'])
                                        $hasDefHandler = ($handlers.ContainsKey('default') -and $null -ne $handlers['default'])
                                        if ($hasCdHandler) {
                                            [void](& $invokeXmlHandler $pObj $handlers['character_data'] @($pObj, $cdBytes))
                                        } elseif ($hasDefHandler) {
                                            [void](& $invokeXmlHandler $pObj $handlers['default'] @($pObj, $cdBytes))
                                        }
                                        if ($buildStruct -and -not $depthExceeded -and $structTagStack.Count -gt 0) {
                                            $skipIt = $false
                                            if ($xp.SkipWhite) {
                                                $allW = $true
                                                foreach ($bb in $ev.DataBytes) {
                                                    if ($bb -ne 32 -and $bb -ne 9 -and $bb -ne 10 -and $bb -ne 13) { $allW = $false; break }
                                                }
                                                if ($allW) { $skipIt = $true }
                                            }
                                            if (-not $skipIt) {
                                                $topTagB = $structTagStack.Peek()
                                                if ($null -ne $lastNodeRef -and ($lastNodeType -ceq 'open' -or $lastNodeType -ceq 'cdata') -and $lastNodeLvl -eq $structLevel) {
                                                    $valPhpB = To-PhpBytes 'value'
                                                    $valPhpKey = To-PhpKey $valPhpB
                                                    if (-not $lastNodeRef.Items.Contains($valPhpKey)) {
                                                        Set-PhpArrayItem $lastNodeRef $valPhpB $cdBytes $false
                                                    } else {
                                                        $curV = $lastNodeRef.Items[$valPhpKey]
                                                        if (Is-PhpRefCell $curV) { $curV = $curV.Value }
                                                        $curB = (ConvertTo-PhpBuiltinBytes $curV 'xml_parse_into_struct' 0 'value').ToArray()
                                                        $merged = [byte[]]::new($curB.Length + $ev.DataBytes.Length)
                                                        [System.Buffer]::BlockCopy($curB, 0, $merged, 0, $curB.Length)
                                                        [System.Buffer]::BlockCopy($ev.DataBytes, 0, $merged, $curB.Length, $ev.DataBytes.Length)
                                                        Set-PhpArrayItem $lastNodeRef $valPhpB ([AllPhp.ByteValues.PhpBytes]::FromBytes($merged)) $false
                                                    }
                                                } else {
                                                    $vArrCur = & $getRefArr $valsCell
                                                    $iArrCur = & $getRefArr $idxCell
                                                    $tagPhpD = [AllPhp.ByteValues.PhpBytes]::FromBytes($topTagB)
                                                    $nextSlotIdx = & $peekNextSlotIdx $vArrCur
                                                    if ($null -ne $iArrCur) {
                                                        & $appendStructIdx $iArrCur $tagPhpD $nextSlotIdx
                                                    }
                                                    if ($null -ne $vArrCur) {
                                                        $cdNode = New-PhpArray
                                                        Set-PhpArrayItem $cdNode (To-PhpBytes 'tag') $tagPhpD $false
                                                        Set-PhpArrayItem $cdNode (To-PhpBytes 'value') $cdBytes $false
                                                        Set-PhpArrayItem $cdNode (To-PhpBytes 'type') (To-PhpBytes 'cdata') $false
                                                        Set-PhpArrayItem $cdNode (To-PhpBytes 'level') ([long]$structLevel) $false
                                                        $appKey = Allocate-PhpAppendKey $vArrCur
                                                        $cdNodeCopy = Copy-PhpValue $cdNode
                                                        $vArrCur.Items[$appKey] = $cdNodeCopy
                                                        if ($appKey.IsInteger) { Update-PhpNextIndex $vArrCur ([long]$appKey.IntegerValue) }
                                                        Add-PhpTraversalEntry $vArrCur $appKey
                                                        $lastNodeRef = $cdNodeCopy
                                                    } else {
                                                        $lastNodeRef = $null
                                                    }
                                                    $lastNodeLvl = $structLevel
                                                    $lastNodeType = 'cdata'
                                                }
                                            }
                                        }
                                    }
                                    4 { # ProcessingInstruction
                                        if ($handlers.ContainsKey('pi') -and $null -ne $handlers['pi']) {
                                            [void](& $invokeXmlHandler $pObj $handlers['pi'] @($pObj, ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.TargetBytes)), ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.DataBytes))))
                                        }
                                    }
                                    5 { # Default
                                        if ($handlers.ContainsKey('default') -and $null -ne $handlers['default']) {
                                            [void](& $invokeXmlHandler $pObj $handlers['default'] @($pObj, ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.DataBytes))))
                                        }
                                    }
                                    6 { # StartNamespaceDecl
                                        if ($handlers.ContainsKey('start_ns') -and $null -ne $handlers['start_ns']) {
                                            $pfxArg = if ($ev.PrefixIsFalse) { $false } else { [AllPhp.ByteValues.PhpBytes]::FromBytes($ev.PrefixBytes) }
                                            [void](& $invokeXmlHandler $pObj $handlers['start_ns'] @($pObj, $pfxArg, ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.UriBytes))))
                                        }
                                    }
                                    7 { # EndNamespaceDecl
                                    }
                                    8 { # NotationDecl
                                        if ($handlers.ContainsKey('notation_decl') -and $null -ne $handlers['notation_decl']) {
                                            [void](& $invokeXmlHandler $pObj $handlers['notation_decl'] @($pObj, ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.NameBytes)), ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.BaseBytes)), ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.SystemIdBytes)), ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.PublicIdBytes))))
                                        }
                                    }
                                    9 { # UnparsedEntityDecl
                                        if ($handlers.ContainsKey('unparsed_entity_decl') -and $null -ne $handlers['unparsed_entity_decl']) {
                                            [void](& $invokeXmlHandler $pObj $handlers['unparsed_entity_decl'] @($pObj, ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.NameBytes)), ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.BaseBytes)), ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.SystemIdBytes)), ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.PublicIdBytes)), ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.NotationNameBytes))))
                                        }
                                    }
                                    10 { # ExternalEntityRef
                                        if ($handlers.ContainsKey('external_entity_ref') -and $null -ne $handlers['external_entity_ref']) {
                                            $extRet = & $invokeXmlHandler $pObj $handlers['external_entity_ref'] @($pObj, ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.OpenEntityNamesBytes)), ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.BaseBytes)), ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.SystemIdBytes)), ([AllPhp.ByteValues.PhpBytes]::FromBytes($ev.PublicIdBytes)))
                                            if (-not (Is-Truthy $extRet)) {
                                                $xp.AbortExternalEntity()
                                                break
                                            }
                                        }
                                    }
                                }
                                if ($depthExceeded) { break }
                            }
                            & $checkOom
                            $ok = if ($xp.ErrorCode -eq 0) { [long]1 } else { [long]0 }
                            return @{ Ok=$ok; ReturnFalse=$false }
                        } finally {
                            $xp.IsParsing = $false
                        }
                    }

                    switch ($xmlFn) {
                        { $_ -in @('xml_parser_create','xml_parser_create_ns') } {
                            $isNs = ($xmlFn -ceq 'xml_parser_create_ns')
                            Assert-PhpStringBuiltinArity $xmlFn $callArgs 0 $(if ($isNs) { 2 } else { 1 })
                            $encArg = $null
                            if ($callArgs.Count -ge 1) {
                                $ea = $callArgs[0]; if (Is-PhpRefCell $ea) { $ea = $ea.Value }
                                if ($null -ne $ea) {
                                    $encArg = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $ea $xmlFn 1 'encoding')
                                    if ($encArg.Length -gt 0 -and -not [AllPhp.XmlParserRuntime.PhpXmlParser]::IsSupportedTargetEncoding($encArg)) {
                                        Throw-PhpError 'ValueError' ($xmlFn + '(): Argument #1 ($encoding) is not a supported source encoding')
                                    }
                                }
                            }
                            $sepArg = ':'
                            if ($isNs -and $callArgs.Count -ge 2) {
                                $sepArg = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] $xmlFn 2 'separator')
                            }
                            Ensure-PhpPrelude
                            $parserInst = [pscustomobject]@{
                                PhpType='object'; Id=(New-PhpObjectId); Class='XMLParser'
                                Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                PrivateProps=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                UnsetProps=[System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                                XmlParser=[AllPhp.XmlParserRuntime.PhpXmlParser]::new($isNs, $encArg, $sepArg)
                                XmlHandlers=@{}
                                XmlBoundObject=$null
                            }
                            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($parserInst) }
                            return $parserInst
                        }
                        'xml_set_object' {
                            Assert-PhpStringBuiltinArity 'xml_set_object' $callArgs 2 2
                            $pObj = & $assertXmlParser $callArgs[0] 'xml_set_object'
                            $objVal = $callArgs[1]; if (Is-PhpRefCell $objVal) { $objVal = $objVal.Value }
                            if (-not (Is-PhpObject $objVal)) {
                                Throw-PhpError 'TypeError' ('xml_set_object(): Argument #2 ($object) must be of type object, ' + (Get-PhpBuiltinTypeName $objVal) + ' given')
                            }
                            Write-PhpDiagnostic 8192 'Function xml_set_object() is deprecated since 8.4, provide a proper method callable to xml_set_*_handler() functions'
                            foreach ($hk in $pObj.XmlHandlers.Keys) {
                                $hv = $pObj.XmlHandlers[$hk]
                                if ($null -ne $hv -and $hv.Kind -ceq 'object_method') {
                                    $hasMNew = ($null -ne (Find-OptionalPhpMethod $objVal.Class $hv.MethodName)) -or ($null -ne (Find-OptionalPhpMethod $objVal.Class '__call'))
                                    if (-not $hasMNew) {
                                        Throw-PhpError 'ValueError' ('xml_set_object(): Argument #2 ($object) cannot safely swap to object of class ' + $objVal.Class + ' as method "' + $hv.MethodName + '" does not exist, which was set via ' + $hv.SetViaFn + '()')
                                    }
                                }
                            }
                            $pObj.XmlBoundObject = $objVal
                            return $true
                        }
                        'xml_set_element_handler' {
                            Assert-PhpStringBuiltinArity 'xml_set_element_handler' $callArgs 3 3
                            $pObj = & $assertXmlParser $callArgs[0] 'xml_set_element_handler'
                            $depSent = $false
                            $h1 = & $resolveXmlHandlerArg 'xml_set_element_handler' 2 'start_handler' $callArgs[1] $pObj.XmlBoundObject ([ref]$depSent)
                            $h2 = & $resolveXmlHandlerArg 'xml_set_element_handler' 3 'end_handler' $callArgs[2] $pObj.XmlBoundObject ([ref]$depSent)
                            if ($pObj.XmlParser.IsParsing) {
                                Throw-PhpError 'Error' 'Cannot change handlers while parsing'
                            }
                            $pObj.XmlHandlers['start_element'] = $h1
                            $pObj.XmlHandlers['end_element'] = $h2
                            return $true
                        }
                        { $_ -in @('xml_set_character_data_handler','xml_set_processing_instruction_handler','xml_set_default_handler','xml_set_unparsed_entity_decl_handler','xml_set_notation_decl_handler','xml_set_external_entity_ref_handler','xml_set_start_namespace_decl_handler','xml_set_end_namespace_decl_handler') } {
                            Assert-PhpStringBuiltinArity $xmlFn $callArgs 2 2
                            $pObj = & $assertXmlParser $callArgs[0] $xmlFn
                            $depSent = $false
                            $hVal = & $resolveXmlHandlerArg $xmlFn 2 'handler' $callArgs[1] $pObj.XmlBoundObject ([ref]$depSent)
                            if ($pObj.XmlParser.IsParsing) {
                                Throw-PhpError 'Error' 'Cannot change handlers while parsing'
                            }
                            $slotKey = switch ($xmlFn) {
                                'xml_set_character_data_handler'          { 'character_data' }
                                'xml_set_processing_instruction_handler'  { 'pi' }
                                'xml_set_default_handler'                 { 'default' }
                                'xml_set_unparsed_entity_decl_handler'    { 'unparsed_entity_decl' }
                                'xml_set_notation_decl_handler'           { 'notation_decl' }
                                'xml_set_external_entity_ref_handler'     { 'external_entity_ref' }
                                'xml_set_start_namespace_decl_handler'    { 'start_ns' }
                                'xml_set_end_namespace_decl_handler'      { 'end_ns' }
                            }
                            $pObj.XmlHandlers[$slotKey] = $hVal
                            return $true
                        }
                        'xml_parse' {
                            Assert-PhpStringBuiltinArity 'xml_parse' $callArgs 2 3
                            $pObj = & $assertXmlParser $callArgs[0] 'xml_parse'
                            [byte[]]$dataB = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'xml_parse' 2 'data').ToArray()
                            $isFin = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinBoolean $callArgs[2] 'xml_parse' 3 'is_final' } else { $false }
                            $resLoop = & $runXmlParseLoop $pObj $dataB $isFin $false $null $null
                            return [long]$resLoop.Ok
                        }
                        'xml_parse_into_struct' {
                            Assert-PhpStringBuiltinArity 'xml_parse_into_struct' $callArgs 3 4
                            $pObj = & $assertXmlParser $callArgs[0] 'xml_parse_into_struct'
                            [byte[]]$dataB = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'xml_parse_into_struct' 2 'data').ToArray()
                            $valsTarget = $callArgs[2]
                            $idxTarget = if ($callArgs.Count -ge 4) { $callArgs[3] } else { $null }
                            $resLoop = & $runXmlParseLoop $pObj $dataB $true $true $valsTarget $idxTarget
                            if ($resLoop.ReturnFalse) { return $false }
                            return [long]$resLoop.Ok
                        }
                        'xml_get_error_code' {
                            Assert-PhpStringBuiltinArity 'xml_get_error_code' $callArgs 1 1
                            $pObj = & $assertXmlParser $callArgs[0] 'xml_get_error_code'
                            return [long]$pObj.XmlParser.ErrorCode
                        }
                        'xml_error_string' {
                            Assert-PhpStringBuiltinArity 'xml_error_string' $callArgs 1 1
                            $eCode = ConvertTo-PhpBuiltinInteger $callArgs[0] 'xml_error_string' 1 'error_code'
                            $eStr = [AllPhp.XmlParserRuntime.XmlErrorCatalog]::GetErrorString([int]$eCode)
                            if ($null -eq $eStr) { return $null }
                            return (To-PhpBytes $eStr)
                        }
                        'xml_get_current_line_number' {
                            Assert-PhpStringBuiltinArity 'xml_get_current_line_number' $callArgs 1 1
                            $pObj = & $assertXmlParser $callArgs[0] 'xml_get_current_line_number'
                            return [long]$pObj.XmlParser.LineNumber
                        }
                        'xml_get_current_column_number' {
                            Assert-PhpStringBuiltinArity 'xml_get_current_column_number' $callArgs 1 1
                            $pObj = & $assertXmlParser $callArgs[0] 'xml_get_current_column_number'
                            return [long]$pObj.XmlParser.ColumnNumber
                        }
                        'xml_get_current_byte_index' {
                            Assert-PhpStringBuiltinArity 'xml_get_current_byte_index' $callArgs 1 1
                            $pObj = & $assertXmlParser $callArgs[0] 'xml_get_current_byte_index'
                            return [long]$pObj.XmlParser.ByteIndex
                        }
                        'xml_parser_free' {
                            Assert-PhpStringBuiltinArity 'xml_parser_free' $callArgs 1 1
                            $pObj = & $assertXmlParser $callArgs[0] 'xml_parser_free'
                            Write-PhpDiagnostic 8192 'Function xml_parser_free() is deprecated since 8.5, as it has no effect since PHP 8.0'
                            return $true
                        }
                        'xml_parser_set_option' {
                            Assert-PhpStringBuiltinArity 'xml_parser_set_option' $callArgs 3 3
                            $pObj = & $assertXmlParser $callArgs[0] 'xml_parser_set_option'
                            $optId = ConvertTo-PhpBuiltinInteger $callArgs[1] 'xml_parser_set_option' 2 'option'
                            $rawOptV = $callArgs[2]; if (Is-PhpRefCell $rawOptV) { $rawOptV = $rawOptV.Value }
                            $xp = $pObj.XmlParser
                            switch ($optId) {
                                1 { # XML_OPTION_CASE_FOLDING
                                    if (Is-PhpArray $rawOptV) {
                                        Write-PhpDiagnostic 2 'xml_parser_set_option(): Argument #3 ($value) must be of type string|int|bool, array given'
                                        $xp.CaseFolding = ($rawOptV.Items.Count -gt 0)
                                        return $true
                                    }
                                    if (Is-PhpObject $rawOptV) {
                                        Write-PhpDiagnostic 2 ('xml_parser_set_option(): Argument #3 ($value) must be of type string|int|bool, ' + $rawOptV.Class + ' given')
                                        $xp.CaseFolding = $true
                                        return $true
                                    }
                                    $xp.CaseFolding = ConvertTo-PhpBuiltinBoolean $rawOptV 'xml_parser_set_option' 3 'value'
                                    return $true
                                }
                                2 { # XML_OPTION_TARGET_ENCODING
                                    if (Is-PhpArray $rawOptV) {
                                        Write-PhpDiagnostic 2 'xml_parser_set_option(): Argument #3 ($value) must be of type string|int|bool, array given'
                                        Write-PhpDiagnostic 2 'Array to string conversion'
                                        Throw-PhpError 'ValueError' 'xml_parser_set_option(): Argument #3 ($value) is not a supported target encoding'
                                    }
                                    if (Is-PhpObject $rawOptV) {
                                        Write-PhpDiagnostic 2 ('xml_parser_set_option(): Argument #3 ($value) must be of type string|int|bool, ' + $rawOptV.Class + ' given')
                                        $encStr = Get-PhpHostText (To-PhpBytes $rawOptV)
                                    } else {
                                        $encStr = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $rawOptV 'xml_parser_set_option' 3 'value')
                                    }
                                    $normEnc = [AllPhp.XmlParserRuntime.PhpXmlParser]::NormalizeTargetEncoding($encStr, $false)
                                    if ($null -eq $normEnc) {
                                        Throw-PhpError 'ValueError' 'xml_parser_set_option(): Argument #3 ($value) is not a supported target encoding'
                                    }
                                    $xp.TargetEncoding = $normEnc
                                    return $true
                                }
                                3 { # XML_OPTION_SKIP_TAGSTART
                                    if (Is-PhpArray $rawOptV) {
                                        Write-PhpDiagnostic 2 'xml_parser_set_option(): Argument #3 ($value) must be of type string|int|bool, array given'
                                        $ival = [long]$rawOptV.Items.Count
                                    } elseif (Is-PhpObject $rawOptV) {
                                        Write-PhpDiagnostic 2 ('xml_parser_set_option(): Argument #3 ($value) must be of type string|int|bool, ' + $rawOptV.Class + ' given')
                                        Write-PhpDiagnostic 2 ('Object of class ' + $rawOptV.Class + ' could not be converted to int')
                                        $ival = [long]1
                                    } else {
                                        $ival = ConvertTo-PhpBuiltinInteger $rawOptV 'xml_parser_set_option' 3 'value'
                                    }
                                    if ($ival -lt 0 -or $ival -gt 2147483647) {
                                        Write-PhpDiagnostic 2 'xml_parser_set_option(): Argument #3 ($value) must be between 0 and 2147483647 for option XML_OPTION_SKIP_TAGSTART'
                                        return $false
                                    }
                                    $xp.SkipTagStart = [int]$ival
                                    return $true
                                }
                                4 { # XML_OPTION_SKIP_WHITE
                                    if (Is-PhpArray $rawOptV) {
                                        Write-PhpDiagnostic 2 'xml_parser_set_option(): Argument #3 ($value) must be of type string|int|bool, array given'
                                        $xp.SkipWhite = ($rawOptV.Items.Count -gt 0)
                                        return $true
                                    }
                                    if (Is-PhpObject $rawOptV) {
                                        Write-PhpDiagnostic 2 ('xml_parser_set_option(): Argument #3 ($value) must be of type string|int|bool, ' + $rawOptV.Class + ' given')
                                        $xp.SkipWhite = $true
                                        return $true
                                    }
                                    $xp.SkipWhite = ConvertTo-PhpBuiltinBoolean $rawOptV 'xml_parser_set_option' 3 'value'
                                    return $true
                                }
                                5 { # XML_OPTION_PARSE_HUGE
                                    if ($xp.IsParsing -or $xp.HasStartedParsing) {
                                        Throw-PhpError 'Error' 'Cannot change option XML_OPTION_PARSE_HUGE while parsing'
                                    }
                                    $xp.ParseHuge = ConvertTo-PhpBuiltinBoolean $rawOptV 'xml_parser_set_option' 3 'value'
                                    return $true
                                }
                                default {
                                    Throw-PhpError 'ValueError' 'xml_parser_set_option(): Argument #2 ($option) must be a XML_OPTION_* constant'
                                }
                            }
                        }
                        'xml_parser_get_option' {
                            Assert-PhpStringBuiltinArity 'xml_parser_get_option' $callArgs 2 2
                            $pObj = & $assertXmlParser $callArgs[0] 'xml_parser_get_option'
                            $optId = ConvertTo-PhpBuiltinInteger $callArgs[1] 'xml_parser_get_option' 2 'option'
                            $xp = $pObj.XmlParser
                            switch ($optId) {
                                1 { return [bool]$xp.CaseFolding }
                                2 { return (To-PhpBytes $xp.TargetEncoding) }
                                3 { return [long]$xp.SkipTagStart }
                                4 { return [bool]$xp.SkipWhite }
                                5 { return [bool]$xp.ParseHuge }
                                default { Throw-PhpError 'ValueError' 'xml_parser_get_option(): Argument #2 ($option) must be a XML_OPTION_* constant' }
                            }
                        }
                    }
                }
                { $_ -in @('iconv','iconv_strlen','iconv_substr','iconv_strpos','iconv_strrpos','iconv_mime_encode','iconv_mime_decode','iconv_mime_decode_headers','iconv_set_encoding','iconv_get_encoding','ob_iconv_handler') } {
                    $icFn = ConvertTo-PhpAsciiLower $name
                    $resolveIconvEffEnc = {
                        param([string]$kind)
                        $k1 = 'iconv.' + $kind + '_encoding'
                        if ($state.Ini.ContainsKey($k1) -and -not [string]::IsNullOrEmpty([string]$state.Ini[$k1])) { return [string]$state.Ini[$k1] }
                        $k2 = $kind + '_encoding'
                        if ($state.Ini.ContainsKey($k2) -and -not [string]::IsNullOrEmpty([string]$state.Ini[$k2])) { return [string]$state.Ini[$k2] }
                        if ($state.Ini.ContainsKey('default_charset') -and -not [string]::IsNullOrEmpty([string]$state.Ini['default_charset'])) { return [string]$state.Ini['default_charset'] }
                        return 'UTF-8'
                    }
                    $checkEncLen = {
                        param([string]$fnDisp, [string]$encTxt)
                        if ($encTxt.Length -gt 64) {
                            Write-PhpDiagnostic 2 ($fnDisp + '(): Encoding parameter exceeds the maximum allowed length of 64 characters')
                            return $false
                        }
                        return $true
                    }
                    $handleIconvErr = {
                        param($icRes)
                        if ($null -ne $icRes.ErrorMessage) {
                            $lvl = if ($icRes.ErrorKind -in @('illegal','incomplete')) { 8 } else { 2 }
                            Write-PhpDiagnostic $lvl $icRes.ErrorMessage
                        }
                        return $false
                    }
                    switch ($icFn) {
                        'iconv_get_encoding' {
                            Assert-PhpStringBuiltinArity 'iconv_get_encoding' $callArgs 0 1
                            $tStr = if ($callArgs.Count -ge 1) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'iconv_get_encoding' 1 'type') } else { 'all' }
                            if ($tStr -ceq 'all') {
                                $arr = New-PhpArray
                                Set-PhpArrayItem $arr 'input_encoding' (To-PhpBytes (& $resolveIconvEffEnc 'input')) $false
                                Set-PhpArrayItem $arr 'output_encoding' (To-PhpBytes (& $resolveIconvEffEnc 'output')) $false
                                Set-PhpArrayItem $arr 'internal_encoding' (To-PhpBytes (& $resolveIconvEffEnc 'internal')) $false
                                return $arr
                            }
                            if ($tStr -in @('input_encoding','output_encoding','internal_encoding')) {
                                $kind = $tStr.Substring(0, $tStr.IndexOf('_'))
                                return (To-PhpBytes (& $resolveIconvEffEnc $kind))
                            }
                            return $false
                        }
                        'iconv_set_encoding' {
                            Assert-PhpStringBuiltinArity 'iconv_set_encoding' $callArgs 2 2
                            $tStr = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'iconv_set_encoding' 1 'type')
                            $encStr = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'iconv_set_encoding' 2 'encoding')
                            if (-not (& $checkEncLen 'iconv_set_encoding' $encStr)) { return $false }
                            if (-not [AllPhp.IconvRuntime.PhpIconvOps]::IsValidEncoding($encStr)) { return $false }
                            switch ($tStr) {
                                'all' {
                                    $state.Ini['iconv.input_encoding'] = $encStr
                                    $state.Ini['iconv.output_encoding'] = $encStr
                                    $state.Ini['iconv.internal_encoding'] = $encStr
                                    return $true
                                }
                                'input_encoding' { $state.Ini['iconv.input_encoding'] = $encStr; return $true }
                                'output_encoding' { $state.Ini['iconv.output_encoding'] = $encStr; return $true }
                                'internal_encoding' { $state.Ini['iconv.internal_encoding'] = $encStr; return $true }
                                default { return $false }
                            }
                        }
                        'iconv' {
                            Assert-PhpStringBuiltinArity 'iconv' $callArgs 3 3
                            $fromEnc = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'iconv' 1 'from_encoding')
                            $toEnc = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'iconv' 2 'to_encoding')
                            $inBytes = (ConvertTo-PhpBuiltinBytes $callArgs[2] 'iconv' 3 'string').ToArray()
                            if (-not (& $checkEncLen 'iconv' $fromEnc)) { return $false }
                            if (-not (& $checkEncLen 'iconv' $toEnc)) { return $false }
                            if ($state.MemoryLimitBytes -ge 0 -and $inBytes.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$inBytes.Length * 4) }
                            $icRes = [AllPhp.IconvRuntime.PhpIconvOps]::Convert('iconv', $fromEnc, $toEnc, $inBytes)
                            if (-not $icRes.Ok) { return (& $handleIconvErr $icRes) }
                            return ([AllPhp.ByteValues.PhpBytes]::FromBytes($icRes.Bytes))
                        }
                        'iconv_strlen' {
                            Assert-PhpStringBuiltinArity 'iconv_strlen' $callArgs 1 2
                            $inBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'iconv_strlen' 1 'string').ToArray()
                            $hasExplicitEnc = ($callArgs.Count -ge 2 -and $null -ne $callArgs[1])
                            $enc = if ($hasExplicitEnc) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'iconv_strlen' 2 'encoding') } else { & $resolveIconvEffEnc 'internal' }
                            if ($hasExplicitEnc -and -not (& $checkEncLen 'iconv_strlen' $enc)) { return $false }
                            $icRes = [AllPhp.IconvRuntime.PhpIconvOps]::StrLen('iconv_strlen', $inBytes, $enc)
                            if (-not $icRes.Ok) { return (& $handleIconvErr $icRes) }
                            return [long]$icRes.IntValue
                        }
                        'iconv_substr' {
                            Assert-PhpStringBuiltinArity 'iconv_substr' $callArgs 2 4
                            $inBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'iconv_substr' 1 'string').ToArray()
                            $off = ConvertTo-PhpBuiltinInteger $callArgs[1] 'iconv_substr' 2 'offset'
                            $hasLen = ($callArgs.Count -ge 3 -and $null -ne $callArgs[2])
                            $len = if ($hasLen) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'iconv_substr' 3 'length' $true } else { [long]0 }
                            $hasExplicitEnc = ($callArgs.Count -ge 4 -and $null -ne $callArgs[3])
                            $enc = if ($hasExplicitEnc) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[3] 'iconv_substr' 4 'encoding') } else { & $resolveIconvEffEnc 'internal' }
                            if ($hasExplicitEnc -and -not (& $checkEncLen 'iconv_substr' $enc)) { return $false }
                            if ($state.MemoryLimitBytes -ge 0 -and $inBytes.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$inBytes.Length * 4) }
                            $icRes = [AllPhp.IconvRuntime.PhpIconvOps]::Substr('iconv_substr', $inBytes, $off, $hasLen, $len, $enc)
                            if (-not $icRes.Ok) { return (& $handleIconvErr $icRes) }
                            return ([AllPhp.ByteValues.PhpBytes]::FromBytes($icRes.Bytes))
                        }
                        'iconv_strpos' {
                            Assert-PhpStringBuiltinArity 'iconv_strpos' $callArgs 2 4
                            $hay = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'iconv_strpos' 1 'haystack').ToArray()
                            $ndl = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'iconv_strpos' 2 'needle').ToArray()
                            $off = if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'iconv_strpos' 3 'offset' } else { [long]0 }
                            $hasExplicitEnc = ($callArgs.Count -ge 4 -and $null -ne $callArgs[3])
                            $enc = if ($hasExplicitEnc) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[3] 'iconv_strpos' 4 'encoding') } else { & $resolveIconvEffEnc 'internal' }
                            if ($hasExplicitEnc -and -not (& $checkEncLen 'iconv_strpos' $enc)) { return $false }
                            $icRes = [AllPhp.IconvRuntime.PhpIconvOps]::StrPos('iconv_strpos', $hay, $ndl, $off, $false, $enc)
                            if (-not $icRes.Ok) {
                                if ($icRes.ErrorKind -ceq 'value_error') { Throw-PhpError 'ValueError' $icRes.ErrorMessage }
                                return (& $handleIconvErr $icRes)
                            }
                            if ([long]$icRes.IntValue -lt 0) { return $false }
                            return [long]$icRes.IntValue
                        }
                        'iconv_strrpos' {
                            Assert-PhpStringBuiltinArity 'iconv_strrpos' $callArgs 2 3
                            $hay = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'iconv_strrpos' 1 'haystack').ToArray()
                            $ndl = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'iconv_strrpos' 2 'needle').ToArray()
                            $hasExplicitEnc = ($callArgs.Count -ge 3 -and $null -ne $callArgs[2])
                            $enc = if ($hasExplicitEnc) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[2] 'iconv_strrpos' 3 'encoding') } else { & $resolveIconvEffEnc 'internal' }
                            if ($hasExplicitEnc -and -not (& $checkEncLen 'iconv_strrpos' $enc)) { return $false }
                            $icRes = [AllPhp.IconvRuntime.PhpIconvOps]::StrPos('iconv_strrpos', $hay, $ndl, [long]0, $true, $enc)
                            if (-not $icRes.Ok) { return (& $handleIconvErr $icRes) }
                            if ([long]$icRes.IntValue -lt 0) { return $false }
                            return [long]$icRes.IntValue
                        }
                        'iconv_mime_decode' {
                            Assert-PhpStringBuiltinArity 'iconv_mime_decode' $callArgs 1 3
                            $inBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'iconv_mime_decode' 1 'string').ToArray()
                            $mode = if ($callArgs.Count -ge 2 -and $null -ne $callArgs[1]) { [int](ConvertTo-PhpBuiltinInteger $callArgs[1] 'iconv_mime_decode' 2 'mode') } else { 0 }
                            $hasExplicitEnc = ($callArgs.Count -ge 3 -and $null -ne $callArgs[2])
                            $enc = if ($hasExplicitEnc) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[2] 'iconv_mime_decode' 3 'encoding') } else { & $resolveIconvEffEnc 'internal' }
                            if ($hasExplicitEnc -and -not (& $checkEncLen 'iconv_mime_decode' $enc)) { return $false }
                            if ($state.MemoryLimitBytes -ge 0 -and $inBytes.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$inBytes.Length * 4) }
                            $icRes = [AllPhp.IconvRuntime.PhpIconvOps]::MimeDecode('iconv_mime_decode', $inBytes, $mode, $enc)
                            if (-not $icRes.Ok) { return (& $handleIconvErr $icRes) }
                            return ([AllPhp.ByteValues.PhpBytes]::FromBytes($icRes.Bytes))
                        }
                        'iconv_mime_decode_headers' {
                            Assert-PhpStringBuiltinArity 'iconv_mime_decode_headers' $callArgs 1 3
                            $inBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'iconv_mime_decode_headers' 1 'headers').ToArray()
                            $mode = if ($callArgs.Count -ge 2 -and $null -ne $callArgs[1]) { [int](ConvertTo-PhpBuiltinInteger $callArgs[1] 'iconv_mime_decode_headers' 2 'mode') } else { 0 }
                            $hasExplicitEnc = ($callArgs.Count -ge 3 -and $null -ne $callArgs[2])
                            $enc = if ($hasExplicitEnc) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[2] 'iconv_mime_decode_headers' 3 'encoding') } else { & $resolveIconvEffEnc 'internal' }
                            if ($hasExplicitEnc -and -not (& $checkEncLen 'iconv_mime_decode_headers' $enc)) { return $false }
                            if ($state.MemoryLimitBytes -ge 0 -and $inBytes.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$inBytes.Length * 4) }
                            $icRes = [AllPhp.IconvRuntime.PhpIconvOps]::MimeDecodeHeaders('iconv_mime_decode_headers', $inBytes, $mode, $enc)
                            if (-not $icRes.Ok) { return (& $handleIconvErr $icRes) }
                            $outArr = New-PhpArray
                            foreach ($kv in $icRes.Headers) {
                                $valBytes = [AllPhp.ByteValues.PhpBytes]::FromBytes($kv.Value)
                                $kObj = To-PhpKey (To-PhpBytes $kv.Key) $false $kv.Key
                                if ($outArr.Items.Contains($kObj)) {
                                    $existing = $outArr.Items[$kObj]
                                    if (Is-PhpArray $existing) {
                                        Set-PhpArrayItem $existing $null $valBytes $true
                                    } else {
                                        $sub = New-PhpArray
                                        Set-PhpArrayItem $sub $null $existing $true
                                        Set-PhpArrayItem $sub $null $valBytes $true
                                        Set-PhpArrayItem $outArr $kv.Key $sub $false
                                    }
                                } else {
                                    Set-PhpArrayItem $outArr $kv.Key $valBytes $false
                                }
                            }
                            return $outArr
                        }
                        'iconv_mime_encode' {
                            Assert-PhpStringBuiltinArity 'iconv_mime_encode' $callArgs 2 3
                            $fName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'iconv_mime_encode' 1 'field_name')
                            $fVal = (ConvertTo-PhpBuiltinBytes $callArgs[1] 'iconv_mime_encode' 2 'field_value').ToArray()
                            $opts = if ($callArgs.Count -ge 3) { Assert-PhpBuiltinArrayArg $callArgs[2] 'iconv_mime_encode' 3 'options' } else { New-PhpArray }
                            $scheme = 'B'
                            $inCs = & $resolveIconvEffEnc 'internal'
                            $outCs = $inCs
                            $lineLen = [long]76
                            $lineBrk = "`r`n"
                            foreach ($ok in $opts.Items.Keys) {
                                if (-not $ok.IsInteger) {
                                    $ks = Get-PhpHostText $ok.BytesValue
                                    $ov = $opts.Items[$ok]
                                    switch ($ks) {
                                        'scheme'           { $scheme = Get-PhpHostText (To-PhpBytes $ov) }
                                        'input-charset'    { $inCs = Get-PhpHostText (To-PhpBytes $ov) }
                                        'output-charset'   { $outCs = Get-PhpHostText (To-PhpBytes $ov) }
                                        'line-length'      { $lineLen = To-PhpInt (To-Number $ov) }
                                        'line-break-chars' { $lineBrk = Get-PhpHostText (To-PhpBytes $ov) }
                                    }
                                }
                            }
                            if (-not (& $checkEncLen 'iconv_mime_encode' $inCs)) { return $false }
                            if (-not (& $checkEncLen 'iconv_mime_encode' $outCs)) { return $false }
                            if ($state.MemoryLimitBytes -ge 0) {
                                if ($fVal.Length -gt 65536) { Add-PhpMemoryAllocation ([long]$fVal.Length * 4) }
                                if ($lineLen -gt 65536) {
                                    $allocLine = if ($lineLen -gt 2147483647L) { [long]2147483647L } else { [long]$lineLen * 2L }
                                    Add-PhpMemoryAllocation $allocLine
                                }
                            }
                            $effLineLen = if ($lineLen -gt 2147483647) { 2147483647 } elseif ($lineLen -lt 0) { 0 } else { [int]$lineLen }
                            $icRes = [AllPhp.IconvRuntime.PhpIconvOps]::MimeEncode('iconv_mime_encode', $fName, $fVal, $scheme, $inCs, $outCs, $effLineLen, $lineBrk)
                            if (-not $icRes.Ok) { return (& $handleIconvErr $icRes) }
                            return ([AllPhp.ByteValues.PhpBytes]::FromBytes($icRes.Bytes))
                        }
                        'ob_iconv_handler' {
                            Assert-PhpStringBuiltinArity 'ob_iconv_handler' $callArgs 2 2
                            $inBytes = (ConvertTo-PhpBuiltinBytes $callArgs[0] 'ob_iconv_handler' 1 'contents').ToArray()
                            $fromCs = & $resolveIconvEffEnc 'internal'
                            $toCs = & $resolveIconvEffEnc 'output'
                            if (-not (& $checkEncLen 'ob_iconv_handler' $fromCs)) { return $false }
                            if (-not (& $checkEncLen 'ob_iconv_handler' $toCs)) { return $false }
                            $icRes = [AllPhp.IconvRuntime.PhpIconvOps]::Convert('ob_iconv_handler', $fromCs, $toCs, $inBytes)
                            if (-not $icRes.Ok) { return (& $handleIconvErr $icRes) }
                            return ([AllPhp.ByteValues.PhpBytes]::FromBytes($icRes.Bytes))
                        }
                    }
                }
                { $_ -in @('cal_days_in_month','cal_from_jd','cal_info','cal_to_jd','easter_date','easter_days','frenchtojd','gregoriantojd','jddayofweek','jdmonthname','jdtofrench','jdtogregorian','jdtojewish','jdtojulian','jdtounix','jewishtojd','juliantojd','unixtojd') } {
                    $calFn = ConvertTo-PhpAsciiLower $name

                    $resolveCalTzOffset = {
                        param([DateTime]$refUtcDt)
                        $tzStr = if ($state.Ini.ContainsKey('date.timezone') -and [string]$state.Ini['date.timezone'] -ne '') { [string]$state.Ini['date.timezone'] } elseif ($state.ContainsKey('Timezone') -and [string]$state.Timezone -ne '') { [string]$state.Timezone } else { 'UTC' }
                        if ($tzStr -eq 'Asia/Tokyo' -or $tzStr -eq 'Japan') { return [TimeSpan]::FromHours(9) }
                        if ($tzStr -in @('UTC','GMT','UCT','Universal','Zulu')) { return [TimeSpan]::Zero }
                        try {
                            $tzi = [TimeZoneInfo]::FindSystemTimeZoneById($tzStr)
                            return $tzi.GetUtcOffset($refUtcDt)
                        } catch {}
                        return [TimeSpan]::Zero
                    }

                    $buildSingleCalInfo = {
                        param([int]$calId)
                        $info = New-PhpArray
                        $monthsArr = New-PhpArray
                        $abbrArr = New-PhpArray
                        switch ($calId) {
                            0 {
                                $mNames = @('January','February','March','April','May','June','July','August','September','October','November','December')
                                $mAbbrs = @('Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec')
                                for ($mi = 0; $mi -lt 12; $mi++) {
                                    Set-PhpArrayItem $monthsArr ([long]($mi + 1)) (To-PhpBytes $mNames[$mi]) $false
                                    Set-PhpArrayItem $abbrArr ([long]($mi + 1)) (To-PhpBytes $mAbbrs[$mi]) $false
                                }
                                Set-PhpArrayItem $info 'months' $monthsArr $false
                                Set-PhpArrayItem $info 'abbrevmonths' $abbrArr $false
                                Set-PhpArrayItem $info 'maxdaysinmonth' ([long]31) $false
                                Set-PhpArrayItem $info 'calname' (To-PhpBytes 'Gregorian') $false
                                Set-PhpArrayItem $info 'calsymbol' (To-PhpBytes 'CAL_GREGORIAN') $false
                            }
                            1 {
                                $mNames = @('January','February','March','April','May','June','July','August','September','October','November','December')
                                $mAbbrs = @('Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec')
                                for ($mi = 0; $mi -lt 12; $mi++) {
                                    Set-PhpArrayItem $monthsArr ([long]($mi + 1)) (To-PhpBytes $mNames[$mi]) $false
                                    Set-PhpArrayItem $abbrArr ([long]($mi + 1)) (To-PhpBytes $mAbbrs[$mi]) $false
                                }
                                Set-PhpArrayItem $info 'months' $monthsArr $false
                                Set-PhpArrayItem $info 'abbrevmonths' $abbrArr $false
                                Set-PhpArrayItem $info 'maxdaysinmonth' ([long]31) $false
                                Set-PhpArrayItem $info 'calname' (To-PhpBytes 'Julian') $false
                                Set-PhpArrayItem $info 'calsymbol' (To-PhpBytes 'CAL_JULIAN') $false
                            }
                            2 {
                                $mNames = @('Tishri','Heshvan','Kislev','Tevet','Shevat','Adar I','Adar II','Nisan','Iyyar','Sivan','Tammuz','Av','Elul')
                                for ($mi = 0; $mi -lt 13; $mi++) {
                                    Set-PhpArrayItem $monthsArr ([long]($mi + 1)) (To-PhpBytes $mNames[$mi]) $false
                                    Set-PhpArrayItem $abbrArr ([long]($mi + 1)) (To-PhpBytes $mNames[$mi]) $false
                                }
                                Set-PhpArrayItem $info 'months' $monthsArr $false
                                Set-PhpArrayItem $info 'abbrevmonths' $abbrArr $false
                                Set-PhpArrayItem $info 'maxdaysinmonth' ([long]30) $false
                                Set-PhpArrayItem $info 'calname' (To-PhpBytes 'Jewish') $false
                                Set-PhpArrayItem $info 'calsymbol' (To-PhpBytes 'CAL_JEWISH') $false
                            }
                            3 {
                                $mNames = @('Vendemiaire','Brumaire','Frimaire','Nivose','Pluviose','Ventose','Germinal','Floreal','Prairial','Messidor','Thermidor','Fructidor','Extra')
                                for ($mi = 0; $mi -lt 13; $mi++) {
                                    Set-PhpArrayItem $monthsArr ([long]($mi + 1)) (To-PhpBytes $mNames[$mi]) $false
                                    Set-PhpArrayItem $abbrArr ([long]($mi + 1)) (To-PhpBytes $mNames[$mi]) $false
                                }
                                Set-PhpArrayItem $info 'months' $monthsArr $false
                                Set-PhpArrayItem $info 'abbrevmonths' $abbrArr $false
                                Set-PhpArrayItem $info 'maxdaysinmonth' ([long]30) $false
                                Set-PhpArrayItem $info 'calname' (To-PhpBytes 'French') $false
                                Set-PhpArrayItem $info 'calsymbol' (To-PhpBytes 'CAL_FRENCH') $false
                            }
                        }
                        return $info
                    }

                    switch ($calFn) {
                        'cal_info' {
                            Assert-PhpStringBuiltinArity 'cal_info' $callArgs 0 1
                            $calId = if ($callArgs.Count -ge 1) { ConvertTo-PhpBuiltinInteger $callArgs[0] 'cal_info' 1 'calendar' } else { [long]-1 }
                            if ($calId -eq -1) {
                                $all = New-PhpArray
                                for ($ci = 0; $ci -lt 4; $ci++) {
                                    Set-PhpArrayItem $all ([long]$ci) (& $buildSingleCalInfo $ci) $false
                                }
                                return $all
                            }
                            if ($calId -lt 0 -or $calId -ge 4) {
                                Throw-PhpError 'ValueError' 'cal_info(): Argument #1 ($calendar) must be a valid calendar ID'
                            }
                            return (& $buildSingleCalInfo ([int]$calId))
                        }
                        'cal_days_in_month' {
                            Assert-PhpStringBuiltinArity 'cal_days_in_month' $callArgs 3 3
                            $cal = ConvertTo-PhpBuiltinInteger $callArgs[0] 'cal_days_in_month' 1 'calendar'
                            $mo = ConvertTo-PhpBuiltinInteger $callArgs[1] 'cal_days_in_month' 2 'month'
                            $yr = ConvertTo-PhpBuiltinInteger $callArgs[2] 'cal_days_in_month' 3 'year'
                            $errMsg = $null
                            $days = [AllPhp.CalendarRuntime.PhpCalendarOps]::CalDaysInMonth($cal, $mo, $yr, [ref]$errMsg)
                            if ($null -ne $errMsg) { Throw-PhpError 'ValueError' $errMsg }
                            return [long]$days
                        }
                        'cal_to_jd' {
                            Assert-PhpStringBuiltinArity 'cal_to_jd' $callArgs 4 4
                            $cal = ConvertTo-PhpBuiltinInteger $callArgs[0] 'cal_to_jd' 1 'calendar'
                            $mo = ConvertTo-PhpBuiltinInteger $callArgs[1] 'cal_to_jd' 2 'month'
                            $da = ConvertTo-PhpBuiltinInteger $callArgs[2] 'cal_to_jd' 3 'day'
                            $yr = ConvertTo-PhpBuiltinInteger $callArgs[3] 'cal_to_jd' 4 'year'
                            $errMsg = $null
                            $jdVal = [AllPhp.CalendarRuntime.PhpCalendarOps]::CalToJd($cal, $mo, $da, $yr, [ref]$errMsg)
                            if ($null -ne $errMsg) { Throw-PhpError 'ValueError' $errMsg }
                            return [long]$jdVal
                        }
                        'cal_from_jd' {
                            Assert-PhpStringBuiltinArity 'cal_from_jd' $callArgs 2 2
                            $jd = ConvertTo-PhpBuiltinInteger $callArgs[0] 'cal_from_jd' 1 'julian_day'
                            $cal = ConvertTo-PhpBuiltinInteger $callArgs[1] 'cal_from_jd' 2 'calendar'
                            $res = [AllPhp.CalendarRuntime.PhpCalendarOps]::CalFromJd($jd, $cal)
                            if ($null -ne $res.ErrorMessage) { Throw-PhpError 'ValueError' $res.ErrorMessage }
                            $outArr = New-PhpArray
                            Set-PhpArrayItem $outArr 'date' (To-PhpBytes $res.DateText) $false
                            Set-PhpArrayItem $outArr 'month' ([long]$res.Month) $false
                            Set-PhpArrayItem $outArr 'day' ([long]$res.Day) $false
                            Set-PhpArrayItem $outArr 'year' ([long]$res.Year) $false
                            $dowVal = if ($res.HasDow) { [long]$res.Dow } else { $null }
                            Set-PhpArrayItem $outArr 'dow' $dowVal $false
                            Set-PhpArrayItem $outArr 'abbrevdayname' (To-PhpBytes $res.AbbrevDayName) $false
                            Set-PhpArrayItem $outArr 'dayname' (To-PhpBytes $res.DayName) $false
                            Set-PhpArrayItem $outArr 'abbrevmonth' (To-PhpBytes $res.AbbrevMonth) $false
                            Set-PhpArrayItem $outArr 'monthname' (To-PhpBytes $res.MonthName) $false
                            return $outArr
                        }
                        'gregoriantojd' {
                            Assert-PhpStringBuiltinArity 'gregoriantojd' $callArgs 3 3
                            $mo = ConvertTo-PhpBuiltinInteger $callArgs[0] 'gregoriantojd' 1 'month'
                            $da = ConvertTo-PhpBuiltinInteger $callArgs[1] 'gregoriantojd' 2 'day'
                            $yr = ConvertTo-PhpBuiltinInteger $callArgs[2] 'gregoriantojd' 3 'year'
                            return [long]([AllPhp.CalendarRuntime.PhpCalendarOps]::GregorianToJd($mo, $da, $yr))
                        }
                        'juliantojd' {
                            Assert-PhpStringBuiltinArity 'juliantojd' $callArgs 3 3
                            $mo = ConvertTo-PhpBuiltinInteger $callArgs[0] 'juliantojd' 1 'month'
                            $da = ConvertTo-PhpBuiltinInteger $callArgs[1] 'juliantojd' 2 'day'
                            $yr = ConvertTo-PhpBuiltinInteger $callArgs[2] 'juliantojd' 3 'year'
                            return [long]([AllPhp.CalendarRuntime.PhpCalendarOps]::JulianToJd($mo, $da, $yr))
                        }
                        'frenchtojd' {
                            Assert-PhpStringBuiltinArity 'frenchtojd' $callArgs 3 3
                            $mo = ConvertTo-PhpBuiltinInteger $callArgs[0] 'frenchtojd' 1 'month'
                            $da = ConvertTo-PhpBuiltinInteger $callArgs[1] 'frenchtojd' 2 'day'
                            $yr = ConvertTo-PhpBuiltinInteger $callArgs[2] 'frenchtojd' 3 'year'
                            return [long]([AllPhp.CalendarRuntime.PhpCalendarOps]::FrenchToJd($mo, $da, $yr))
                        }
                        'jewishtojd' {
                            Assert-PhpStringBuiltinArity 'jewishtojd' $callArgs 3 3
                            $mo = ConvertTo-PhpBuiltinInteger $callArgs[0] 'jewishtojd' 1 'month'
                            $da = ConvertTo-PhpBuiltinInteger $callArgs[1] 'jewishtojd' 2 'day'
                            $yr = ConvertTo-PhpBuiltinInteger $callArgs[2] 'jewishtojd' 3 'year'
                            $jd = [AllPhp.CalendarRuntime.PhpCalendarOps]::JewishToJd($mo, $da, $yr)
                            if ($jd -eq -1L) {
                                Throw-PhpError 'ValueError' 'jewishtojd(): Argument #3 ($year) must be between -2147483648 and 2147483647'
                            }
                            return [long]$jd
                        }
                        'jdtogregorian' {
                            Assert-PhpStringBuiltinArity 'jdtogregorian' $callArgs 1 1
                            $jd = ConvertTo-PhpBuiltinInteger $callArgs[0] 'jdtogregorian' 1 'julian_day'
                            [long]$y = 0; [long]$m = 0; [long]$d = 0
                            [AllPhp.CalendarRuntime.PhpCalendarOps]::JdToGregorian($jd, [ref]$y, [ref]$m, [ref]$d)
                            return (To-PhpBytes ("$m/$d/$y"))
                        }
                        'jdtojulian' {
                            Assert-PhpStringBuiltinArity 'jdtojulian' $callArgs 1 1
                            $jd = ConvertTo-PhpBuiltinInteger $callArgs[0] 'jdtojulian' 1 'julian_day'
                            [long]$y = 0; [long]$m = 0; [long]$d = 0
                            [AllPhp.CalendarRuntime.PhpCalendarOps]::JdToJulian($jd, [ref]$y, [ref]$m, [ref]$d)
                            return (To-PhpBytes ("$m/$d/$y"))
                        }
                        'jdtofrench' {
                            Assert-PhpStringBuiltinArity 'jdtofrench' $callArgs 1 1
                            $jd = ConvertTo-PhpBuiltinInteger $callArgs[0] 'jdtofrench' 1 'julian_day'
                            [long]$y = 0; [long]$m = 0; [long]$d = 0
                            [AllPhp.CalendarRuntime.PhpCalendarOps]::JdToFrench($jd, [ref]$y, [ref]$m, [ref]$d)
                            return (To-PhpBytes ("$m/$d/$y"))
                        }
                        'jdtojewish' {
                            Assert-PhpStringBuiltinArity 'jdtojewish' $callArgs 1 3
                            $jd = ConvertTo-PhpBuiltinInteger $callArgs[0] 'jdtojewish' 1 'julian_day'
                            $heb = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinBoolean $callArgs[1] 'jdtojewish' 2 'hebrew' } else { $false }
                            $fl = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'jdtojewish' 3 'flags' } else { [long]0 }
                            $res = [AllPhp.CalendarRuntime.PhpCalendarOps]::FormatJdToJewish($jd, $heb, $fl)
                            if ($null -ne $res.ErrorMessage) { Throw-PhpError 'ValueError' $res.ErrorMessage }
                            return [AllPhp.ByteValues.PhpBytes]::FromBytes($res.HebrewBytes)
                        }
                        'jddayofweek' {
                            Assert-PhpStringBuiltinArity 'jddayofweek' $callArgs 1 2
                            $jd = ConvertTo-PhpBuiltinInteger $callArgs[0] 'jddayofweek' 1 'julian_day'
                            $mode = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'jddayofweek' 2 'mode' } else { [long]0 }
                            if ($mode -eq 1 -or $mode -eq 2) {
                                return (To-PhpBytes ([AllPhp.CalendarRuntime.PhpCalendarOps]::JdDayOfWeekModeString($jd, $mode)))
                            }
                            return [long]([AllPhp.CalendarRuntime.PhpCalendarOps]::JdDayOfWeekNum($jd))
                        }
                        'jdmonthname' {
                            Assert-PhpStringBuiltinArity 'jdmonthname' $callArgs 2 2
                            $jd = ConvertTo-PhpBuiltinInteger $callArgs[0] 'jdmonthname' 1 'julian_day'
                            $mode = ConvertTo-PhpBuiltinInteger $callArgs[1] 'jdmonthname' 2 'mode'
                            return (To-PhpBytes ([AllPhp.CalendarRuntime.PhpCalendarOps]::JdMonthName($jd, $mode)))
                        }
                        'easter_days' {
                            Assert-PhpStringBuiltinArity 'easter_days' $callArgs 0 2
                            $yr = if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) {
                                ConvertTo-PhpBuiltinInteger $callArgs[0] 'easter_days' 1 'year'
                            } else {
                                $nowUtc = [DateTimeOffset]::UtcNow
                                $off = & $resolveCalTzOffset $nowUtc.UtcDateTime
                                [long]$nowUtc.ToOffset($off).Year
                            }
                            $mode = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'easter_days' 2 'mode' } else { [long]0 }
                            [int]$em = 3; [int]$ed = 22; $errMsg = $null
                            $d = [AllPhp.CalendarRuntime.PhpCalendarOps]::EasterDays($yr, $mode, [ref]$em, [ref]$ed, [ref]$errMsg)
                            if ($null -ne $errMsg) { Throw-PhpError 'ValueError' $errMsg }
                            return [long]$d
                        }
                        'easter_date' {
                            Assert-PhpStringBuiltinArity 'easter_date' $callArgs 0 2
                            $yr = if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) {
                                ConvertTo-PhpBuiltinInteger $callArgs[0] 'easter_date' 1 'year'
                            } else {
                                $nowUtc = [DateTimeOffset]::UtcNow
                                $off = & $resolveCalTzOffset $nowUtc.UtcDateTime
                                [long]$nowUtc.ToOffset($off).Year
                            }
                            if ($yr -lt 1L -or $yr -gt 7378697629483820644L) {
                                Throw-PhpError 'ValueError' 'easter_date(): Argument #1 ($year) must be between 1 and 7378697629483820644'
                            }
                            if ($yr -lt 1970L) {
                                Throw-PhpError 'ValueError' 'easter_date(): Argument #1 ($year) must be a year after 1970 (inclusive)'
                            }
                            if ($yr -gt 2000000000L) {
                                Throw-PhpError 'ValueError' 'easter_date(): Argument #1 ($year) must be a year before 2.000.000.000 (inclusive)'
                            }
                            $mode = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'easter_date' 2 'mode' } else { [long]0 }
                            [int]$em = 3; [int]$ed = 22; $errMsg = $null
                            [void][AllPhp.CalendarRuntime.PhpCalendarOps]::EasterDays($yr, $mode, [ref]$em, [ref]$ed, [ref]$errMsg)
                            if ($null -ne $errMsg) { Throw-PhpError 'ValueError' $errMsg }
                            if ($yr -le 9999L) {
                                $baseUtc = [DateTime]::new([int]$yr, $em, $ed, 0, 0, 0, [DateTimeKind]::Utc)
                                $off = & $resolveCalTzOffset $baseUtc
                                $dto = [DateTimeOffset]::new([DateTime]::SpecifyKind($baseUtc, [DateTimeKind]::Unspecified), $off)
                                return [long]$dto.ToUnixTimeSeconds()
                            } else {
                                $jd = [AllPhp.CalendarRuntime.PhpCalendarOps]::GregorianToJd([long]$em, [long]$ed, $yr)
                                $off = & $resolveCalTzOffset ([DateTime]::UtcNow)
                                return ([long](($jd - 2440588L) * 86400L) - [long]$off.TotalSeconds)
                            }
                        }
                        'jdtounix' {
                            Assert-PhpStringBuiltinArity 'jdtounix' $callArgs 1 1
                            $jd = ConvertTo-PhpBuiltinInteger $callArgs[0] 'jdtounix' 1 'julian_day'
                            $errMsg = $null
                            $ts = [AllPhp.CalendarRuntime.PhpCalendarOps]::JdToUnix($jd, [ref]$errMsg)
                            if ($null -ne $errMsg) { Throw-PhpError 'ValueError' $errMsg }
                            return [long]$ts
                        }
                        'unixtojd' {
                            Assert-PhpStringBuiltinArity 'unixtojd' $callArgs 0 1
                            $ts = if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) {
                                ConvertTo-PhpBuiltinInteger $callArgs[0] 'unixtojd' 1 'timestamp'
                            } else {
                                [long][DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
                            }
                            if ($ts -lt 0L) {
                                Throw-PhpError 'ValueError' 'unixtojd(): Argument #1 ($timestamp) must be greater than or equal to 0'
                            }
                            if ($ts -le 253402214400L) {
                                $dtoUtc = [DateTimeOffset]::FromUnixTimeSeconds($ts)
                                $off = & $resolveCalTzOffset $dtoUtc.UtcDateTime
                                $localDt = $dtoUtc.ToOffset($off).DateTime
                                return [long]([AllPhp.CalendarRuntime.PhpCalendarOps]::GregorianToJd([long]$localDt.Month, [long]$localDt.Day, [long]$localDt.Year))
                            } else {
                                $off = & $resolveCalTzOffset ([DateTime]::UtcNow)
                                $adj = $ts + [long]$off.TotalSeconds
                                $daysSinceEpoch = if ($adj -ge 0) { $adj / 86400L } else { ($adj - 86399L) / 86400L }
                                return (2440588L + $daysSinceEpoch)
                            }
                        }
                    }
                }
                { $_ -in @('mktime','gmmktime') } {
                    $isGm = ((ConvertTo-PhpAsciiLower $name) -ceq 'gmmktime')
                    $nowDto = [DateTimeOffset]::UtcNow
                    $h = if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) { ConvertTo-PhpBuiltinInteger $callArgs[0] $name 1 'hour' } else { [long]$nowDto.Hour }
                    $mi = if ($callArgs.Count -ge 2 -and $null -ne $callArgs[1]) { ConvertTo-PhpBuiltinInteger $callArgs[1] $name 2 'minute' } else { [long]$nowDto.Minute }
                    $s = if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) { ConvertTo-PhpBuiltinInteger $callArgs[2] $name 3 'second' } else { [long]$nowDto.Second }
                    $mo = if ($callArgs.Count -ge 4 -and $null -ne $callArgs[3]) { ConvertTo-PhpBuiltinInteger $callArgs[3] $name 4 'month' } else { [long]$nowDto.Month }
                    $da = if ($callArgs.Count -ge 5 -and $null -ne $callArgs[4]) { ConvertTo-PhpBuiltinInteger $callArgs[4] $name 5 'day' } else { [long]$nowDto.Day }
                    $yr = if ($callArgs.Count -ge 6 -and $null -ne $callArgs[5]) { ConvertTo-PhpBuiltinInteger $callArgs[5] $name 6 'year' } else { [long]$nowDto.Year }
                    if ($yr -ge 0 -and $yr -le 69) { $yr += 2000 } elseif ($yr -ge 70 -and $yr -le 100) { $yr += 1900 }
                    $baseDt = [DateTime]::new([int]$yr, 1, 1, 0, 0, 0, [DateTimeKind]::Utc).AddMonths([int]($mo - 1)).AddDays([double]($da - 1)).AddHours([double]$h).AddMinutes([double]$mi).AddSeconds([double]$s)
                    $offsetSpan = [TimeSpan]::Zero
                    if (-not $isGm) {
                        $tzStr = if ($state.Ini.ContainsKey('date.timezone') -and [string]$state.Ini['date.timezone'] -ne '') { [string]$state.Ini['date.timezone'] } elseif ($state.ContainsKey('Timezone')) { [string]$state.Timezone } else { 'UTC' }
                        if ($tzStr -eq 'Asia/Tokyo' -or $tzStr -eq 'Japan') { $offsetSpan = [TimeSpan]::FromHours(9) }
                        elseif ($tzStr -notin @('UTC','GMT','UCT','Universal','Zulu')) {
                            try { $tzi = [TimeZoneInfo]::FindSystemTimeZoneById($tzStr); $offsetSpan = $tzi.GetUtcOffset($baseDt) } catch {}
                        }
                    }
                    $dto = [DateTimeOffset]::new([DateTime]::SpecifyKind($baseDt, [DateTimeKind]::Unspecified), $offsetSpan)
                    return [long]$dto.ToUnixTimeSeconds()
                }
                { $_ -in @('date','gmdate') } {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ($name + '() expects at least 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $fmt = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] $name 1 'format')
                    $ts = if ($callArgs.Count -eq 2 -and $null -ne $callArgs[1]) { ConvertTo-PhpBuiltinInteger $callArgs[1] $name 2 'timestamp' } else { [long][DateTimeOffset]::UtcNow.ToUnixTimeSeconds() }
                    $isGmDate = ((ConvertTo-PhpAsciiLower $name) -ceq 'gmdate')
                    $tzOffset = [TimeSpan]::Zero
                    $tzId = 'UTC'
                    if (-not $isGmDate) {
                        $tzId = if ($state.Ini.ContainsKey('date.timezone') -and [string]$state.Ini['date.timezone'] -ne '') { [string]$state.Ini['date.timezone'] } elseif ($state.ContainsKey('Timezone') -and [string]$state.Timezone -ne '') { [string]$state.Timezone } else { 'UTC' }
                        if ($tzId -eq 'Asia/Tokyo' -or $tzId -eq 'Japan') { $tzOffset = [TimeSpan]::FromHours(9) }
                        elseif ($tzId -notin @('UTC','GMT','UCT','Universal','Zulu')) {
                            try { $tzi = [TimeZoneInfo]::FindSystemTimeZoneById($tzId); $tzOffset = $tzi.GetUtcOffset([DateTimeOffset]::FromUnixTimeSeconds($ts).UtcDateTime) } catch {}
                        }
                    }
                    $dto = [DateTimeOffset]::FromUnixTimeSeconds($ts).ToOffset($tzOffset)
                    $dt = $dto.DateTime
                    $inv = [Globalization.CultureInfo]::InvariantCulture
                    $sb = [Text.StringBuilder]::new()
                    for ($fi = 0; $fi -lt $fmt.Length; $fi++) {
                        $fc = $fmt[$fi]
                        if ($fc -ceq '\') {
                            $fi++
                            if ($fi -lt $fmt.Length) { [void]$sb.Append($fmt[$fi]) }
                            continue
                        }
                        switch -Exact -CaseSensitive ($fc) {
                            'Y' { [void]$sb.Append($dt.ToString('yyyy', $inv)) }
                            'y' { [void]$sb.Append($dt.ToString('yy', $inv)) }
                            'm' { [void]$sb.Append($dt.ToString('MM', $inv)) }
                            'n' { [void]$sb.Append($dt.Month.ToString($inv)) }
                            'd' { [void]$sb.Append($dt.ToString('dd', $inv)) }
                            'j' { [void]$sb.Append($dt.Day.ToString($inv)) }
                            'H' { [void]$sb.Append($dt.ToString('HH', $inv)) }
                            'G' { [void]$sb.Append($dt.Hour.ToString($inv)) }
                            'h' { [void]$sb.Append($dt.ToString('hh', $inv)) }
                            'g' { $h12 = $dt.Hour % 12; if ($h12 -eq 0) { $h12 = 12 }; [void]$sb.Append($h12.ToString($inv)) }
                            'i' { [void]$sb.Append($dt.ToString('mm', $inv)) }
                            's' { [void]$sb.Append($dt.ToString('ss', $inv)) }
                            'a' { [void]$sb.Append($(if ($dt.Hour -lt 12) { 'am' } else { 'pm' })) }
                            'A' { [void]$sb.Append($(if ($dt.Hour -lt 12) { 'AM' } else { 'PM' })) }
                            'l' { [void]$sb.Append($dt.ToString('dddd', $inv)) }
                            'D' { [void]$sb.Append($dt.ToString('ddd', $inv)) }
                            'F' { [void]$sb.Append($dt.ToString('MMMM', $inv)) }
                            'M' { [void]$sb.Append($dt.ToString('MMM', $inv)) }
                            'S' {
                                $dayNum = $dt.Day
                                $suf = if ($dayNum -in @(11,12,13)) { 'th' } elseif (($dayNum % 10) -eq 1) { 'st' } elseif (($dayNum % 10) -eq 2) { 'nd' } elseif (($dayNum % 10) -eq 3) { 'rd' } else { 'th' }
                                [void]$sb.Append($suf)
                            }
                            'w' { [void]$sb.Append(([int]$dt.DayOfWeek).ToString($inv)) }
                            'N' { $dow = [int]$dt.DayOfWeek; if ($dow -eq 0) { $dow = 7 }; [void]$sb.Append($dow.ToString($inv)) }
                            'z' { [void]$sb.Append(($dt.DayOfYear - 1).ToString($inv)) }
                            't' { [void]$sb.Append([DateTime]::DaysInMonth($dt.Year, $dt.Month).ToString($inv)) }
                            'L' { [void]$sb.Append($(if ([DateTime]::IsLeapYear($dt.Year)) { '1' } else { '0' })) }
                            'U' { [void]$sb.Append($ts.ToString($inv)) }
                            'Z' { [void]$sb.Append(([long]$tzOffset.TotalSeconds).ToString($inv)) }
                            'e' { [void]$sb.Append($tzId) }
                            'T' { [void]$sb.Append($(if ($tzOffset -eq [TimeSpan]::Zero) { 'UTC' } else { $tzId })) }
                            'O' {
                                $sgn = if ($tzOffset.TotalMinutes -lt 0) { '-' } else { '+' }
                                $absSpan = $tzOffset.Duration()
                                [void]$sb.Append($sgn + $absSpan.Hours.ToString('00') + $absSpan.Minutes.ToString('00'))
                            }
                            'P' {
                                $sgn = if ($tzOffset.TotalMinutes -lt 0) { '-' } else { '+' }
                                $absSpan = $tzOffset.Duration()
                                [void]$sb.Append($sgn + $absSpan.Hours.ToString('00') + ':' + $absSpan.Minutes.ToString('00'))
                            }
                            'c' {
                                $sgn = if ($tzOffset.TotalMinutes -lt 0) { '-' } else { '+' }
                                $absSpan = $tzOffset.Duration()
                                [void]$sb.Append($dt.ToString('yyyy-MM-ddTHH:mm:ss', $inv) + $sgn + $absSpan.Hours.ToString('00') + ':' + $absSpan.Minutes.ToString('00'))
                            }
                            'r' {
                                $sgn = if ($tzOffset.TotalMinutes -lt 0) { '-' } else { '+' }
                                $absSpan = $tzOffset.Duration()
                                [void]$sb.Append($dt.ToString('ddd, dd MMM yyyy HH:mm:ss ', $inv) + $sgn + $absSpan.Hours.ToString('00') + $absSpan.Minutes.ToString('00'))
                            }
                            default { [void]$sb.Append($fc) }
                        }
                    }
                    return (To-PhpBytes $sb.ToString())
                }
                'strtotime' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ('strtotime() expects at least 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $dtStr = (Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'strtotime' 1 'datetime')).Trim()
                    if ($dtStr.Length -eq 0) { return $false }
                    $parsedDto = [DateTimeOffset]::MinValue
                    if ([DateTimeOffset]::TryParse($dtStr, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::AssumeUniversal, [ref]$parsedDto)) {
                        return [long]$parsedDto.ToUnixTimeSeconds()
                    }
                    return $false
                }
                'date_diff' {
                    Ensure-PhpPrelude
                    if ($callArgs.Count -lt 2 -or $callArgs.Count -gt 3) {
                        Throw-PhpError 'ArgumentCountError' ('date_diff() expects between 2 and 3 arguments, ' + $callArgs.Count + ' given')
                    }
                    $baseObj = $callArgs[0]
                    $targetObj = $callArgs[1]
                    $absFlag = if ($callArgs.Count -ge 3) { Is-Truthy $callArgs[2] } else { $false }
                    if (-not (Is-PhpObject $baseObj) -or -not (Test-PhpInstanceOf $baseObj.Class 'DateTimeInterface')) {
                        Throw-PhpError 'TypeError' ('date_diff(): Argument #1 ($baseObject) must be of type DateTimeInterface, ' + (Get-PhpBuiltinTypeName $baseObj) + ' given')
                    }
                    if (-not (Is-PhpObject $targetObj) -or -not (Test-PhpInstanceOf $targetObj.Class 'DateTimeInterface')) {
                        Throw-PhpError 'TypeError' ('date_diff(): Argument #2 ($targetObject) must be of type DateTimeInterface, ' + (Get-PhpBuiltinTypeName $targetObj) + ' given')
                    }
                    return (Invoke-PhpMethod $baseObj 'diff' @($targetObj, $absFlag))
                }
                'date_default_timezone_get' {
                    if ($callArgs.Count -ne 0) {
                        Throw-PhpError 'ArgumentCountError' ('date_default_timezone_get() expects exactly 0 arguments, ' + $callArgs.Count + ' given')
                    }
                    $tz = if ($state.ContainsKey('Timezone') -and -not [string]::IsNullOrEmpty([string]$state.Timezone)) { [string]$state.Timezone } else { 'UTC' }
                    return (To-PhpBytes $tz)
                }
                'date_default_timezone_set' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('date_default_timezone_set() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $tz = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'date_default_timezone_set' 1 'timezoneId')
                    $valid = $false
                    if ($tz -in @('UTC','GMT','UCT','Universal','Zulu','CET','CST6CDT','EET','EST','EST5EDT','HST','MET','MST','MST7MDT','PST8PDT','WET','Factory','Japan','Hongkong','Singapore','PRC','ROC','ROK')) {
                        $valid = $true
                    } elseif ($tz -cmatch '^(Africa|America|Antarctica|Arctic|Asia|Atlantic|Australia|Europe|Indian|Pacific|Etc)/[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)?$') {
                        $valid = $true
                    } else {
                        try { [void][System.TimeZoneInfo]::FindSystemTimeZoneById($tz); $valid = $true } catch {}
                    }
                    if (-not $valid) {
                        Write-PhpDiagnostic 8 ("date_default_timezone_set(): Timezone ID '" + $tz + "' is invalid")
                        return $false
                    }
                    $state.Timezone = $tz
                    $state.Ini['date.timezone'] = $tz
                    return $true
                }
                'setlocale' {
                    if ($callArgs.Count -lt 2) {
                        Throw-PhpError 'ArgumentCountError' ('setlocale() expects at least 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $cat = ConvertTo-PhpBuiltinInteger $callArgs[0] 'setlocale' 1 'category'
                    $curLoc = if ($state.ContainsKey('Locale') -and -not [string]::IsNullOrEmpty([string]$state.Locale)) { [string]$state.Locale } else { 'C' }
                    $candidates = [System.Collections.Generic.List[string]]::new()
                    if (Is-PhpArray $callArgs[1]) {
                        foreach ($v in $callArgs[1].Items.Values) {
                            $sv = if (Is-PhpRefCell $v) { $v.Value } else { $v }
                            [void]$candidates.Add((To-PhpText $sv))
                        }
                    } else {
                        for ($li = 1; $li -lt $callArgs.Count; $li++) {
                            if ($null -eq $callArgs[$li]) { continue }
                            [void]$candidates.Add((To-PhpText $callArgs[$li]))
                        }
                    }
                    if ($candidates.Count -eq 1 -and ($candidates[0] -ceq '0' -or $candidates[0] -ceq '')) {
                        return (To-PhpBytes $curLoc)
                    }
                    foreach ($cand in $candidates) {
                        if ($cand -ceq '0') { return (To-PhpBytes $curLoc) }
                        if ($cand -ieq 'invalid') { continue }
                        if ($cand -in @('C','POSIX','C.UTF-8','C.utf8','german','ge') -or $cand -cmatch '^[A-Za-z]{2,3}(_[A-Za-z]{2})?(\.[A-Za-z0-9-]+)?(@[A-Za-z0-9]+)?$' -or $cand -cmatch '^[A-Za-z]+_[A-Za-z ]+\.[0-9]+$') {
                            if ($cand -ceq '') { $cand = 'C' }
                            $state.Locale = $cand
                            if ($cat -eq 0 -or $cat -eq 4) { $state.LocaleNumeric = $cand }
                            return (To-PhpBytes $cand)
                        }
                    }
                    return $false
                }
                'localeconv' {
                    if ($callArgs.Count -ne 0) {
                        Throw-PhpError 'ArgumentCountError' ('localeconv() expects exactly 0 arguments, ' + $callArgs.Count + ' given')
                    }
                    $loc = if ($state.ContainsKey('LocaleNumeric') -and -not [string]::IsNullOrEmpty([string]$state.LocaleNumeric)) { [string]$state.LocaleNumeric } elseif ($state.ContainsKey('Locale')) { [string]$state.Locale } else { 'C' }
                    $isCommaDec = ($loc -imatch '^(de|fr|es|it|pt|nl|ru|pl|sv|da|fi|no|cs|hu|tr|el|german|ge)')
                    $res = New-PhpArray
                    Set-PhpArrayItem $res 'decimal_point' (To-PhpBytes $(if ($isCommaDec) { ',' } else { '.' })) $false
                    Set-PhpArrayItem $res 'thousands_sep' (To-PhpBytes $(if ($isCommaDec) { '.' } else { '' })) $false
                    Set-PhpArrayItem $res 'int_curr_symbol' (To-PhpBytes '') $false
                    Set-PhpArrayItem $res 'currency_symbol' (To-PhpBytes '') $false
                    Set-PhpArrayItem $res 'mon_decimal_point' (To-PhpBytes '') $false
                    Set-PhpArrayItem $res 'mon_thousands_sep' (To-PhpBytes '') $false
                    Set-PhpArrayItem $res 'positive_sign' (To-PhpBytes '') $false
                    Set-PhpArrayItem $res 'negative_sign' (To-PhpBytes '') $false
                    Set-PhpArrayItem $res 'int_frac_digits' ([long]127) $false
                    Set-PhpArrayItem $res 'frac_digits' ([long]127) $false
                    Set-PhpArrayItem $res 'p_cs_precedes' ([long]127) $false
                    Set-PhpArrayItem $res 'p_sep_by_space' ([long]127) $false
                    Set-PhpArrayItem $res 'n_cs_precedes' ([long]127) $false
                    Set-PhpArrayItem $res 'n_sep_by_space' ([long]127) $false
                    Set-PhpArrayItem $res 'p_sign_posn' ([long]127) $false
                    Set-PhpArrayItem $res 'n_sign_posn' ([long]127) $false
                    Set-PhpArrayItem $res 'grouping' (New-PhpArray) $false
                    Set-PhpArrayItem $res 'mon_grouping' (New-PhpArray) $false
                    return $res
                }
                'fopen' {
                    Assert-PhpStringBuiltinArity 'fopen' $callArgs 2 4
                    $fileText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'fopen' 1 'filename')
                    $modeText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'fopen' 2 'mode')
                    if ($fileText -cmatch '^data:([^,]*),(.*)$') {
                        return [pscustomobject]@{
                            PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='stream'
                            Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            StreamPath=$fileText; IsPhpResource=$true; StreamPos=[long]0
                        }
                    }
                    if ($fileText -ieq 'php://stdin' -or $fileText -ieq 'php://fd/0') {
                        return [pscustomobject]@{
                            PhpType='object'; Id=[long]0; ResourceId=[long]1; Class='stream'
                            Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            StreamPath=$fileText; StreamKind='stdio'; IsPhpResource=$true; StreamPos=[long]0
                        }
                    }
                    if ($fileText -ieq 'php://stdout' -or $fileText -ieq 'php://output' -or $fileText -ieq 'php://fd/1') {
                        $sKind = if ($fileText -ieq 'php://output') { 'output' } else { 'stdio' }
                        return [pscustomobject]@{
                            PhpType='object'; Id=[long]0; ResourceId=[long]2; Class='stream'
                            Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            StreamPath=$fileText; StreamKind=$sKind; IsPhpResource=$true; StreamPos=[long]0
                        }
                    }
                    if ($fileText -ieq 'php://stderr' -or $fileText -ieq 'php://fd/2') {
                        return [pscustomobject]@{
                            PhpType='object'; Id=[long]0; ResourceId=[long]3; Class='stream'
                            Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            StreamPath=$fileText; StreamKind='stdio'; IsPhpResource=$true; StreamPos=[long]0
                        }
                    }
                    if ($fileText -ieq 'php://temp' -or $fileText -ieq 'php://memory' -or $fileText -ieq 'php://input') {
                        $memBytes = if ($fileText -ieq 'php://input' -and $isCli -and ($CliContext.Keys -contains 'PhpInputBytes') -and $null -ne $CliContext['PhpInputBytes']) {
                            [byte[]]$CliContext['PhpInputBytes']
                        } else { [byte[]]@() }
                        return [pscustomobject]@{
                            PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='stream'
                            Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            StreamPath=$fileText; StreamKind='memory'; StreamDataBytes=$memBytes; IsPhpResource=$true; StreamPos=[long]0
                        }
                    }
                    if ($fileText -cmatch '^([A-Za-z][A-Za-z0-9+.-]*)://' -and $state.ContainsKey('StreamWrappers') -and $state['StreamWrappers'].ContainsKey($Matches[1])) {
                        $swCls = [string]$state['StreamWrappers'][$Matches[1]]
                        $wObj = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name=$swCls; Args=@() })
                        if ($null -ne (Find-OptionalPhpMethod $swCls 'stream_open')) {
                            $openedRef = [pscustomobject]@{ PhpType='refargument'; Cell=[pscustomobject]@{ PhpType='refcell'; Value=$null } }
                            $okOpen = Invoke-PhpMethod $wObj 'stream_open' @((To-PhpBytes $fileText), (To-PhpBytes $modeText), [long]0, $openedRef)
                            if (-not (Is-Truthy $okOpen)) {
                                Write-PhpDiagnostic 2 ('fopen(' + $fileText + '): Failed to open stream: "' + $swCls + '::stream_open" call failed')
                                return $false
                            }
                        }
                        $uStreamObj = [pscustomobject]@{
                            PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='stream'
                            Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            StreamPath=$fileText; StreamKind='user'; WrapperObject=$wObj; IsPhpResource=$true; StreamPos=[long]0
                        }
                        if (-not $state.ContainsKey('UserOpenStreams') -or $null -eq $state['UserOpenStreams']) {
                            $state['UserOpenStreams'] = [System.Collections.Generic.List[object]]::new()
                        }
                        [void]$state['UserOpenStreams'].Add($uStreamObj)
                        return $uStreamObj
                    }
                    if ([string]::IsNullOrEmpty($fileText) -or $fileText.IndexOf([char]0) -ge 0 -or $fileText -match '^[A-Za-z][A-Za-z0-9+.-]*://') {
                        Write-PhpDiagnostic 2 ('fopen(' + $fileText + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    if (-not (Test-PhpOpenBasedir $fileText 'fopen' $true)) {
                        Write-PhpDiagnostic 2 ('fopen(' + $fileText + '): Failed to open stream: Operation not permitted')
                        return $false
                    }
                    $isWriteMode = ($modeText -cmatch '^[waxc]')
                    $resolved = Resolve-PhpFilesystemPath $fileText $isWriteMode
                    $parentDir = [IO.Path]::GetDirectoryName($resolved)
                    if ([string]::IsNullOrEmpty($modeText)) {
                        Write-PhpDiagnostic 2 ('fopen(' + $fileText + '): Failed to open stream: Invalid argument')
                        return $false
                    }
                    if ($modeText -cmatch '^r') {
                        if (-not [IO.File]::Exists($resolved)) {
                            Write-PhpDiagnostic 2 ('fopen(' + $fileText + '): Failed to open stream: No such file or directory')
                            return $false
                        }
                    } elseif ($modeText -cmatch '^x') {
                        if ([IO.File]::Exists($resolved)) {
                            Write-PhpDiagnostic 2 ('fopen(' + $fileText + '): Failed to open stream: File exists')
                            return $false
                        }
                        if (-not [string]::IsNullOrEmpty($parentDir) -and -not [IO.Directory]::Exists($parentDir)) {
                            Write-PhpDiagnostic 2 ('fopen(' + $fileText + '): Failed to open stream: No such file or directory')
                            return $false
                        }
                        [IO.File]::WriteAllBytes($resolved, [byte[]]@())
                    } elseif ($modeText -cmatch '^w') {
                        if (-not [string]::IsNullOrEmpty($parentDir) -and -not [IO.Directory]::Exists($parentDir)) {
                            Write-PhpDiagnostic 2 ('fopen(' + $fileText + '): Failed to open stream: No such file or directory')
                            return $false
                        }
                        [IO.File]::WriteAllBytes($resolved, [byte[]]@())
                    } elseif ($modeText -cmatch '^[ac]') {
                        if (-not [string]::IsNullOrEmpty($parentDir) -and -not [IO.Directory]::Exists($parentDir)) {
                            Write-PhpDiagnostic 2 ('fopen(' + $fileText + '): Failed to open stream: No such file or directory')
                            return $false
                        }
                        if (-not [IO.File]::Exists($resolved)) {
                            [IO.File]::WriteAllBytes($resolved, [byte[]]@())
                        }
                    }
                    $initPos = if ($modeText -cmatch '^a' -and [IO.File]::Exists($resolved)) { [long][IO.FileInfo]::new($resolved).Length } else { [long]0 }
                    return (Register-PhpOpenResource ([pscustomobject]@{
                        PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='stream'
                        Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        StreamPath=$resolved; IsPhpResource=$true; StreamPos=$initPos
                    }))
                }
                'fclose' {
                    Assert-PhpStringBuiltinArity 'fclose' $callArgs 1 1
                    $stRes = $callArgs[0]; if (Is-PhpRefCell $stRes) { $stRes = $stRes.Value }
                    if ($stRes -is [pscustomobject] -and ($stRes.PSObject.Properties['IsPhpResource'] -and [bool]$stRes.IsPhpResource)) {
                        if ($stRes.PSObject.Properties['IsClosed'] -and [bool]$stRes.IsClosed) {
                            Throw-PhpError 'TypeError' 'fclose(): supplied resource is not a valid stream resource'
                        }
                        if ($stRes.PSObject.Properties['LockedByXml'] -and [bool]$stRes.LockedByXml) {
                            Write-PhpDiagnostic 2 'fclose(): cannot close the provided stream, as it must not be manually closed'
                            return $false
                        }
                        if ($stRes.PSObject.Properties['Filters'] -and $null -ne $stRes.Filters -and $stRes.Filters.Count -gt 0) {
                            $closeBytes = [byte[]]@()
                            $hasUserFlt = $false
                            foreach ($flt in $stRes.Filters) {
                                if ($null -ne $flt -and ($flt -is [pscustomobject]) -and $flt.PSObject.Properties['FilterObj'] -and $null -ne $flt.FilterObj) {
                                    $hasUserFlt = $true
                                    $inB = [pscustomobject]@{ PhpType='object'; Class='stream_bucket_brigade'; IsPhpResource=$true; Buckets=[System.Collections.Generic.Queue[object]]::new() }
                                    if ($closeBytes.Length -gt 0) {
                                        $bProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                        $bProps['bucket'] = $null; $bProps['data'] = [AllPhp.ByteValues.PhpBytes]::FromBytes($closeBytes); $bProps['datalen'] = [long]$closeBytes.Length
                                        $inB.Buckets.Enqueue([pscustomobject]@{ PhpType='object'; Id=(New-PhpObjectId); Class='stdClass'; Props=$bProps })
                                    }
                                    $outB = [pscustomobject]@{ PhpType='object'; Class='stream_bucket_brigade'; IsPhpResource=$true; Buckets=[System.Collections.Generic.Queue[object]]::new() }
                                    $consumedArg = [pscustomobject]@{ PhpType='refargument'; Cell=[pscustomobject]@{ PhpType='refcell'; Value=[long]0 } }
                                    [void](Invoke-PhpMethod $flt.FilterObj 'filter' @($inB, $outB, $consumedArg, $true))
                                    $ms = [System.IO.MemoryStream]::new()
                                    while ($outB.Buckets.Count -gt 0) {
                                        $ob = $outB.Buckets.Dequeue()
                                        if ($null -ne $ob -and (Is-PhpObject $ob) -and $ob.Props.ContainsKey('data')) {
                                            $obBytes = (To-PhpBytes $ob.Props['data']).ToArray()
                                            if ($obBytes.Length -gt 0) { $ms.Write($obBytes, 0, $obBytes.Length) }
                                        }
                                    }
                                    $closeBytes = $ms.ToArray(); $ms.Dispose()
                                    if ($null -ne (Find-OptionalPhpMethod $flt.FilterObj.Class 'onClose')) {
                                        [void](Invoke-PhpMethod $flt.FilterObj 'onClose' @())
                                    }
                                }
                            }
                            if ($hasUserFlt -and $closeBytes.Length -gt 0) {
                                $cResId = if ($stRes.PSObject.Properties['ResourceId']) { [long]$stRes.ResourceId } else { [long]0 }
                                if ($cResId -eq 2) { Write-PhpBytesDirect ([AllPhp.ByteValues.PhpBytes]::FromBytes($closeBytes)) $false }
                                elseif ($cResId -eq 3) { Write-PhpBytesDirect ([AllPhp.ByteValues.PhpBytes]::FromBytes($closeBytes)) $true }
                                else {
                                    $csPath = if ($stRes.PSObject.Properties['StreamPath']) { [string]$stRes.StreamPath } else { '' }
                                    if (-not [string]::IsNullOrEmpty($csPath) -and -not ($csPath -cmatch '^data:')) {
                                        $cPos = if ($stRes.PSObject.Properties['StreamPos']) { [long]$stRes.StreamPos } else { [long]0 }
                                        $cfs = [IO.File]::Open($csPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
                                        try { [void]$cfs.Seek($cPos, [IO.SeekOrigin]::Begin); $cfs.Write($closeBytes, 0, $closeBytes.Length) } finally { $cfs.Dispose() }
                                    }
                                }
                            }
                        }
                        if ($stRes.PSObject.Properties['StreamKind'] -and $stRes.StreamKind -ceq 'user' -and $stRes.PSObject.Properties['WrapperObject'] -and $null -ne $stRes.WrapperObject) {
                            if ($null -ne (Find-OptionalPhpMethod $stRes.WrapperObject.Class 'stream_close')) {
                                [void](Invoke-PhpMethod $stRes.WrapperObject 'stream_close' @())
                            }
                            if ($state.ContainsKey('UserOpenStreams') -and $null -ne $state['UserOpenStreams']) {
                                [void]$state['UserOpenStreams'].Remove($stRes)
                            }
                        }
                        $stRes | Add-Member -NotePropertyName IsClosed -NotePropertyValue $true -Force
                    }
                    return $true
                }
                'dirname' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ('dirname() expects between 1 and 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $curPath = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'dirname' 1 'path')
                    $levels = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'dirname' 2 'levels' } else { [long]1 }
                    if ($levels -lt 1) {
                        Throw-PhpError 'ValueError' 'dirname(): Argument #2 ($levels) must be greater than or equal to 1'
                    }
                    $osSep = [string][IO.Path]::DirectorySeparatorChar
                    $isWinOs = ([IO.Path]::PathSeparator -ceq ';')
                    for ($li = [long]0; $li -lt $levels; $li++) {
                        if ($curPath.Length -eq 0) { break }
                        if ($isWinOs -and $curPath -cmatch '^([A-Za-z]:)([\\/]*)$') {
                            $curPath = if ($Matches[2].Length -gt 0) { $Matches[1] + $osSep } else { $Matches[1] }
                            continue
                        }
                        if ($curPath -cmatch '^[\\/]+$') {
                            $curPath = if ($isWinOs) { $osSep } else { '/' }
                            continue
                        }
                        $trimmed = $curPath.TrimEnd([char[]]@('\','/'))
                        if ($trimmed.Length -eq 0) {
                            $curPath = if ($isWinOs) { $osSep } else { '/' }
                            continue
                        }
                        $lastSep = $trimmed.LastIndexOfAny([char[]]@('\','/'))
                        if ($lastSep -lt 0) {
                            if ($isWinOs -and $trimmed -cmatch '^[A-Za-z]:') { $curPath = $trimmed.Substring(0, 2) }
                            else { $curPath = '.' }
                        } elseif ($lastSep -eq 0) {
                            $curPath = if ($isWinOs) { $osSep } else { '/' }
                        } elseif ($isWinOs -and $lastSep -eq 2 -and $trimmed[1] -eq ':') {
                            $curPath = $trimmed.Substring(0, 2) + $osSep
                        } else {
                            $curPath = $trimmed.Substring(0, $lastSep).TrimEnd([char[]]@('\','/'))
                            if ($curPath.Length -eq 0) { $curPath = if ($isWinOs) { $osSep } else { '/' } }
                            elseif ($isWinOs -and $curPath.Length -eq 2 -and $curPath[1] -eq ':') { $curPath += $osSep }
                        }
                    }
                    return (To-PhpBytes $curPath)
                }
                'basename' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ('basename() expects between 1 and 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $bPath = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'basename' 1 'path')
                    $bSuffix = if ($callArgs.Count -ge 2) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'basename' 2 'suffix') } else { '' }
                    if ($bPath.Length -eq 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    if ($bPath -cmatch '^[A-Za-z]:[\\/]*$') { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    $trimmedB = $bPath.TrimEnd([char[]]@('\','/'))
                    if ($trimmedB.Length -eq 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    $lastSepB = $trimmedB.LastIndexOfAny([char[]]@('\','/'))
                    $basePart = if ($lastSepB -ge 0) { $trimmedB.Substring($lastSepB + 1) } elseif ($trimmedB -cmatch '^[A-Za-z]:') { $trimmedB.Substring(2) } else { $trimmedB }
                    if ($bSuffix.Length -gt 0 -and $basePart.EndsWith($bSuffix, [System.StringComparison]::Ordinal)) {
                        $basePart = $basePart.Substring(0, $basePart.Length - $bSuffix.Length)
                    }
                    return (To-PhpBytes $basePart)
                }
                'fseek' {
                    if ($callArgs.Count -lt 2 -or $callArgs.Count -gt 3) {
                        Throw-PhpError 'ArgumentCountError' ('fseek() expects between 2 and 3 arguments, ' + $callArgs.Count + ' given')
                    }
                    $stream = $callArgs[0]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                    if ($null -eq $stream -or -not ($stream -is [pscustomobject] -and $stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource)) {
                        Throw-PhpError 'TypeError' ('fseek(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $stream) + ' given')
                    }
                    $offset = ConvertTo-PhpBuiltinInteger $callArgs[1] 'fseek' 2 'offset'
                    $whence = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'fseek' 3 'whence' } else { [long]0 }
                    $sPath = if ($stream.PSObject.Properties['StreamPath']) { [string]$stream.StreamPath } else { '' }
                    $sLen = [long]0
                    if ($stream.PSObject.Properties['StreamKind'] -and $stream.StreamKind -ceq 'memory') {
                        $sLen = if ($stream.PSObject.Properties['StreamDataBytes'] -and $null -ne $stream.StreamDataBytes) { [long]$stream.StreamDataBytes.Length } else { [long]0 }
                    } elseif ($sPath -cmatch '^data:([^,]*),(.*)$') {
                        $dMeta = $Matches[1]; $dBody = $Matches[2]
                        if ($dMeta -match ';base64') { $sLen = [long][Convert]::FromBase64String($dBody).Length }
                        else { $sLen = [long][Text.Encoding]::UTF8.GetByteCount([Uri]::UnescapeDataString($dBody)) }
                    } elseif (-not [string]::IsNullOrEmpty($sPath) -and [IO.File]::Exists($sPath)) {
                        $sLen = [IO.FileInfo]::new($sPath).Length
                    }
                    $curPos = if ($stream.PSObject.Properties['StreamPos']) { [long]$stream.StreamPos } else { [long]0 }
                    $newPos = switch ($whence) {
                        0 { $offset }
                        1 { $curPos + $offset }
                        2 { $sLen + $offset }
                        default { [long]-1 }
                    }
                    if ($newPos -lt 0) { return [long]-1 }
                    if ($stream.PSObject.Properties['StreamPos']) { $stream.StreamPos = $newPos }
                    else { $stream | Add-Member -NotePropertyName StreamPos -NotePropertyValue $newPos -Force }
                    return [long]0
                }
                'ftell' {
                    Assert-PhpStringBuiltinArity 'ftell' $callArgs 1 1
                    $stream = $callArgs[0]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                    if ($null -eq $stream -or -not ($stream -is [pscustomobject] -and $stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource)) {
                        Throw-PhpError 'TypeError' ('ftell(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $stream) + ' given')
                    }
                    if ($stream.PSObject.Properties['IsClosed'] -and [bool]$stream.IsClosed) {
                        Throw-PhpError 'TypeError' 'ftell(): supplied resource is not a valid stream resource'
                    }
                    $resId = if ($stream.PSObject.Properties['ResourceId']) { [long]$stream.ResourceId } else { [long]0 }
                    if ($resId -eq 1) { return [long]$state['StdinPos'] }
                    if ($stream.PSObject.Properties['StreamPos']) { return [long]$stream.StreamPos }
                    return [long]0
                }
                'fread' {
                    if ($callArgs.Count -ne 2) {
                        Throw-PhpError 'ArgumentCountError' ('fread() expects exactly 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $stream = $callArgs[0]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                    if ($null -eq $stream -or -not ($stream -is [pscustomobject] -and $stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource)) {
                        Throw-PhpError 'TypeError' ('fread(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $stream) + ' given')
                    }
                    $readLen = ConvertTo-PhpBuiltinInteger $callArgs[1] 'fread' 2 'length'
                    if ($readLen -le 0) {
                        Throw-PhpError 'ValueError' 'fread(): Argument #2 ($length) must be greater than 0'
                    }
                    $sPath = if ($stream.PSObject.Properties['StreamPath']) { [string]$stream.StreamPath } else { '' }
                    $curPos = if ($stream.PSObject.Properties['StreamPos']) { [long]$stream.StreamPos } else { [long]0 }
                    $slice = [byte[]]@()
                    if ($stream.PSObject.Properties['StreamDataBytes'] -and $null -ne $stream.StreamDataBytes) {
                        $rawSB = [byte[]]$stream.StreamDataBytes
                        $avail = [Math]::Max([long]0, [long]$rawSB.Length - $curPos)
                        $take = [int][Math]::Min($readLen, $avail)
                        if ($take -gt 0) {
                            $slice = [byte[]]::new($take)
                            [Array]::Copy($rawSB, [int]$curPos, $slice, 0, $take)
                        }
                    } elseif ($sPath -cmatch '^data:([^,]*),(.*)$') {
                        $dMeta = $Matches[1]; $dBody = $Matches[2]
                        $rawSB = if ($dMeta -match ';base64') { [Convert]::FromBase64String($dBody) } else { [Text.Encoding]::UTF8.GetBytes([Uri]::UnescapeDataString($dBody)) }
                        $avail = [Math]::Max([long]0, [long]$rawSB.Length - $curPos)
                        $take = [int][Math]::Min($readLen, $avail)
                        if ($take -gt 0) {
                            $slice = [byte[]]::new($take)
                            [Array]::Copy($rawSB, [int]$curPos, $slice, 0, $take)
                        }
                    } elseif (-not [string]::IsNullOrEmpty($sPath) -and [IO.File]::Exists($sPath)) {
                        $fsR = [IO.File]::Open($sPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
                        try {
                            $avail = [Math]::Max([long]0, $fsR.Length - $curPos)
                            $take = [int][Math]::Min($readLen, $avail)
                            if ($take -gt 0) {
                                [void]$fsR.Seek($curPos, [IO.SeekOrigin]::Begin)
                                $slice = [byte[]]::new($take)
                                $gotTotal = 0
                                while ($gotTotal -lt $take) {
                                    $got = $fsR.Read($slice, $gotTotal, $take - $gotTotal)
                                    if ($got -le 0) { break }
                                    $gotTotal += $got
                                }
                                if ($gotTotal -lt $take) { [Array]::Resize([ref]$slice, $gotTotal) }
                            }
                        } finally {
                            $fsR.Dispose()
                        }
                    }
                    if ($slice.Length -eq 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    if ($stream.PSObject.Properties['StreamPos']) { $stream.StreamPos = $curPos + $slice.Length }
                    else { $stream | Add-Member -NotePropertyName StreamPos -NotePropertyValue ($curPos + $slice.Length) -Force }
                    if ($stream.PSObject.Properties['Filters'] -and $null -ne $stream.Filters -and $stream.Filters.Count -gt 0) {
                        foreach ($fltName in $stream.Filters) {
                            if ($fltName -ieq 'string.rot13') {
                                for ($fi = 0; $fi -lt $slice.Length; $fi++) {
                                    $fb = $slice[$fi]
                                    if ($fb -ge 65 -and $fb -le 90) { $slice[$fi] = [byte]((($fb - 65 + 13) % 26) + 65) }
                                    elseif ($fb -ge 97 -and $fb -le 122) { $slice[$fi] = [byte]((($fb - 97 + 13) % 26) + 97) }
                                }
                            }
                        }
                    }
                    return ([AllPhp.ByteValues.PhpBytes]::FromBytes($slice))
                }
                'feof' {
                    if ($callArgs.Count -ne 1) {
                        Throw-PhpError 'ArgumentCountError' ('feof() expects exactly 1 argument, ' + $callArgs.Count + ' given')
                    }
                    $stream = $callArgs[0]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                    if ($null -eq $stream -or -not ($stream -is [pscustomobject] -and (($stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource) -or ($stream.PSObject.Properties['PhpType'] -and $stream.PhpType -ceq 'resource')))) {
                        Throw-PhpError 'TypeError' ('feof(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $stream) + ' given')
                    }
                    if ($stream.PSObject.Properties['StreamKind'] -and $stream.StreamKind -ceq 'user' -and $stream.PSObject.Properties['WrapperObject'] -and $null -ne $stream.WrapperObject) {
                        $wObjEof = $stream.WrapperObject
                        if ($null -ne (Find-OptionalPhpMethod $wObjEof.Class 'stream_eof') -or $null -ne (Find-OptionalPhpMethod $wObjEof.Class '__call')) {
                            return (Is-Truthy (Invoke-PhpMethod $wObjEof 'stream_eof' @()))
                        }
                        return $true
                    }
                    $curPos = if ($stream.PSObject.Properties['StreamPos']) { [long]$stream.StreamPos } else { [long]0 }
                    $resId = if ($stream.PSObject.Properties['ResourceId']) { [long]$stream.ResourceId } else { [long]0 }
                    if ($resId -eq 1) {
                        $inArr = $state['StdinBytes']
                        $inPos = [long]$state['StdinPos']
                        return ($null -eq $inArr -or $inPos -ge $inArr.Length)
                    }
                    $sLen = [long]0
                    $sPath = if ($stream.PSObject.Properties['StreamPath']) { [string]$stream.StreamPath } else { '' }
                    if ($stream.PSObject.Properties['StreamDataBytes'] -and $null -ne $stream.StreamDataBytes) {
                        $sLen = [long]([byte[]]$stream.StreamDataBytes).Length
                    } elseif ($sPath -cmatch '^data:([^,]*),(.*)$') {
                        $dMeta = $Matches[1]; $dBody = $Matches[2]
                        $sLen = if ($dMeta -match ';base64') { [long][Convert]::FromBase64String($dBody).Length } else { [long][Text.Encoding]::UTF8.GetByteCount([Uri]::UnescapeDataString($dBody)) }
                    } elseif (-not [string]::IsNullOrEmpty($sPath) -and [IO.File]::Exists($sPath)) {
                        $sLen = [IO.FileInfo]::new($sPath).Length
                    }
                    return ($curPos -ge $sLen)
                }
                'fgets' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ('fgets() expects between 1 and 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $stream = $callArgs[0]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                    if ($null -eq $stream -or -not ($stream -is [pscustomobject] -and (($stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource) -or ($stream.PSObject.Properties['PhpType'] -and $stream.PhpType -ceq 'resource')))) {
                        Throw-PhpError 'TypeError' ('fgets(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $stream) + ' given')
                    }
                    $maxRead = [long]::MaxValue
                    if ($callArgs.Count -ge 2 -and $null -ne $callArgs[1]) {
                        $reqLen = ConvertTo-PhpBuiltinInteger $callArgs[1] 'fgets' 2 'length'
                        if ($reqLen -le 0) { Throw-PhpError 'ValueError' 'fgets(): Argument #2 ($length) must be greater than 0' }
                        if ($reqLen -eq 1) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                        $maxRead = $reqLen - 1
                    }
                    $resId = if ($stream.PSObject.Properties['ResourceId']) { [long]$stream.ResourceId } else { [long]0 }
                    $sPath = if ($stream.PSObject.Properties['StreamPath']) { [string]$stream.StreamPath } else { '' }
                    $rawSB = $null
                    $curPos = [long]0
                    $isStdin = ($resId -eq 1)
                    if ($isStdin) {
                        $rawSB = if ($null -ne $state['StdinBytes']) { [byte[]]$state['StdinBytes'] } else { [byte[]]@() }
                        $curPos = [long]$state['StdinPos']
                    } elseif ($stream.PSObject.Properties['StreamDataBytes'] -and $null -ne $stream.StreamDataBytes) {
                        $rawSB = [byte[]]$stream.StreamDataBytes
                        $curPos = if ($stream.PSObject.Properties['StreamPos']) { [long]$stream.StreamPos } else { [long]0 }
                    } elseif ($sPath -cmatch '^data:([^,]*),(.*)$') {
                        $dMeta = $Matches[1]; $dBody = $Matches[2]
                        $rawSB = if ($dMeta -match ';base64') { [Convert]::FromBase64String($dBody) } else { [Text.Encoding]::UTF8.GetBytes([Uri]::UnescapeDataString($dBody)) }
                        $curPos = if ($stream.PSObject.Properties['StreamPos']) { [long]$stream.StreamPos } else { [long]0 }
                    } elseif (-not [string]::IsNullOrEmpty($sPath) -and [IO.File]::Exists($sPath)) {
                        $rawSB = [IO.File]::ReadAllBytes($sPath)
                        $curPos = if ($stream.PSObject.Properties['StreamPos']) { [long]$stream.StreamPos } else { [long]0 }
                    }
                    if ($null -eq $rawSB -or $curPos -ge $rawSB.Length) { return $false }
                    $avail = [long]$rawSB.Length - $curPos
                    $limit = [int][Math]::Min($maxRead, $avail)
                    $take = 0
                    while ($take -lt $limit) {
                        $b = $rawSB[[int]$curPos + $take]
                        $take++
                        if ($b -eq 10) { break }
                    }
                    $slice = [byte[]]::new($take)
                    [Array]::Copy($rawSB, [int]$curPos, $slice, 0, $take)
                    if ($isStdin) { $state['StdinPos'] = [long]($curPos + $take) }
                    elseif ($stream.PSObject.Properties['StreamPos']) { $stream.StreamPos = $curPos + $take }
                    else { $stream | Add-Member -NotePropertyName StreamPos -NotePropertyValue ($curPos + $take) -Force }
                    return ([AllPhp.ByteValues.PhpBytes]::FromBytes($slice))
                }
                'fwrite' {
                    if ($callArgs.Count -lt 2 -or $callArgs.Count -gt 3) {
                        Throw-PhpError 'ArgumentCountError' ('fwrite() expects between 2 and 3 arguments, ' + $callArgs.Count + ' given')
                    }
                    $stream = $callArgs[0]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                    if ($null -eq $stream -or -not ($stream -is [pscustomobject] -and (($stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource) -or ($stream.PSObject.Properties['PhpType'] -and $stream.PhpType -ceq 'resource')))) {
                        Throw-PhpError 'TypeError' ('fwrite(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $stream) + ' given')
                    }
                    $wBytes = ConvertTo-PhpBuiltinBytes $callArgs[1] 'fwrite' 2 'data'
                    if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) {
                        $maxLen = ConvertTo-PhpBuiltinInteger $callArgs[2] 'fwrite' 3 'length' $true
                        if ($maxLen -le 0) { $wBytes = [AllPhp.ByteValues.PhpBytes]::Empty }
                        elseif ($maxLen -lt $wBytes.Length) { $wBytes = $wBytes.Slice([long]0, [long]$maxLen) }
                    }
                    $rawWInput = $wBytes.ToArray()
                    $filteredW = $rawWInput
                    if ($stream.PSObject.Properties['Filters'] -and $null -ne $stream.Filters -and $stream.Filters.Count -gt 0) {
                        foreach ($flt in $stream.Filters) {
                            if ($null -ne $flt -and ($flt -is [pscustomobject]) -and $flt.PSObject.Properties['FilterObj'] -and $null -ne $flt.FilterObj) {
                                $inB = [pscustomobject]@{ PhpType='object'; Class='stream_bucket_brigade'; IsPhpResource=$true; Buckets=[System.Collections.Generic.Queue[object]]::new() }
                                $bProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                $bProps['bucket'] = $null; $bProps['data'] = [AllPhp.ByteValues.PhpBytes]::FromBytes($filteredW); $bProps['datalen'] = [long]$filteredW.Length
                                $inB.Buckets.Enqueue([pscustomobject]@{ PhpType='object'; Id=(New-PhpObjectId); Class='stdClass'; Props=$bProps })
                                $outB = [pscustomobject]@{ PhpType='object'; Class='stream_bucket_brigade'; IsPhpResource=$true; Buckets=[System.Collections.Generic.Queue[object]]::new() }
                                $consumedArg = [pscustomobject]@{ PhpType='refargument'; Cell=[pscustomobject]@{ PhpType='refcell'; Value=[long]0 } }
                                [void](Invoke-PhpMethod $flt.FilterObj 'filter' @($inB, $outB, $consumedArg, $false))
                                $ms = [System.IO.MemoryStream]::new()
                                while ($outB.Buckets.Count -gt 0) {
                                    $ob = $outB.Buckets.Dequeue()
                                    if ($null -ne $ob -and (Is-PhpObject $ob) -and $ob.Props.ContainsKey('data')) {
                                        $obBytes = (To-PhpBytes $ob.Props['data']).ToArray()
                                        if ($obBytes.Length -gt 0) { $ms.Write($obBytes, 0, $obBytes.Length) }
                                    }
                                }
                                $filteredW = $ms.ToArray(); $ms.Dispose()
                            }
                        }
                    }
                    $resId = if ($stream.PSObject.Properties['ResourceId']) { [long]$stream.ResourceId } else { [long]0 }
                    if ($resId -eq 2) {
                        Write-PhpBytesDirect ([AllPhp.ByteValues.PhpBytes]::FromBytes($filteredW)) $false
                        return [long]$rawWInput.Length
                    }
                    if ($resId -eq 3) {
                        Write-PhpBytesDirect ([AllPhp.ByteValues.PhpBytes]::FromBytes($filteredW)) $true
                        return [long]$rawWInput.Length
                    }
                    if ($stream.PSObject.Properties['StreamKind'] -and $stream.StreamKind -ceq 'memory') {
                        $curPos = if ($stream.PSObject.Properties['StreamPos']) { [long]$stream.StreamPos } else { [long]0 }
                        $oldBuf = if ($stream.PSObject.Properties['StreamDataBytes'] -and $null -ne $stream.StreamDataBytes) { [byte[]]$stream.StreamDataBytes } else { [byte[]]@() }
                        $needLen = [int]($curPos + $filteredW.Length)
                        $newBuf = if ($oldBuf.Length -ge $needLen) { $oldBuf } else { $b = [byte[]]::new($needLen); if ($oldBuf.Length -gt 0) { [Array]::Copy($oldBuf, 0, $b, 0, $oldBuf.Length) }; $b }
                        if ($filteredW.Length -gt 0) {
                            [Array]::Copy($filteredW, 0, $newBuf, [int]$curPos, $filteredW.Length)
                        }
                        if ($stream.PSObject.Properties['StreamDataBytes']) { $stream.StreamDataBytes = $newBuf }
                        else { $stream | Add-Member -NotePropertyName StreamDataBytes -NotePropertyValue $newBuf -Force }
                        $newWPos = $curPos + $filteredW.Length
                        if ($stream.PSObject.Properties['StreamPos']) { $stream.StreamPos = $newWPos }
                        else { $stream | Add-Member -NotePropertyName StreamPos -NotePropertyValue $newWPos -Force }
                        return [long]$rawWInput.Length
                    }
                    $sPath = if ($stream.PSObject.Properties['StreamPath']) { [string]$stream.StreamPath } else { '' }
                    if (-not [string]::IsNullOrEmpty($sPath) -and -not ($sPath -cmatch '^data:')) {
                        $curPos = if ($stream.PSObject.Properties['StreamPos']) { [long]$stream.StreamPos } else { [long]0 }
                        $fs = [IO.File]::Open($sPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
                        try {
                            [void]$fs.Seek($curPos, [IO.SeekOrigin]::Begin)
                            $fs.Write($filteredW, 0, $filteredW.Length)
                            $newWPos = $curPos + $filteredW.Length
                            if ($stream.PSObject.Properties['StreamPos']) { $stream.StreamPos = $newWPos }
                            else { $stream | Add-Member -NotePropertyName StreamPos -NotePropertyValue $newWPos -Force }
                            return [long]$rawWInput.Length
                        } finally {
                            $fs.Dispose()
                        }
                    }
                    return $false
                }
                'file_put_contents' {
                    Assert-PhpStringBuiltinArity 'file_put_contents' $callArgs 2 4
                    $fileText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'file_put_contents' 1 'filename')
                    if ([string]::IsNullOrEmpty($fileText) -or $fileText.IndexOf([char]0) -ge 0) {
                        Write-PhpDiagnostic 2 ('file_put_contents(' + $fileText + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    if (-not (Test-PhpOpenBasedir $fileText 'file_put_contents' $true)) {
                        Write-PhpDiagnostic 2 ('file_put_contents(' + $fileText + '): Failed to open stream: Operation not permitted')
                        return $false
                    }
                    $resolved = Resolve-PhpFilesystemPath $fileText $true
                    $bytes = ConvertTo-PhpBuiltinBytes $callArgs[1] 'file_put_contents' 2 'data'
                    $raw = $bytes.ToArray()
                    try {
                        [IO.File]::WriteAllBytes($resolved, $raw)
                        return [long]$raw.Length
                    } catch {
                        Write-PhpDiagnostic 2 ('file_put_contents(' + $fileText + '): Failed to open stream: ' + $_.Exception.Message)
                        return $false
                    }
                }
                'getimagesize' {
                    Assert-PhpStringBuiltinArity 'getimagesize' $callArgs 1 2
                    $fileText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'getimagesize' 1 'filename')
                    if ($callArgs.Count -ge 2) {
                        $imgInfoCell = if (Is-PhpRefCell $callArgs[1]) {
                            $callArgs[1]
                        } elseif ($null -ne $callArgs[1] -and $callArgs[1].PSObject.Properties['PhpType'] -and $callArgs[1].PhpType -ceq 'refargument') {
                            $callArgs[1].Cell
                        } else { $null }
                        if ($null -ne $imgInfoCell) {
                            $oldImgInfo = $imgInfoCell.Value
                            $imgInfoCell.Value = $null
                            Try-PhpDestructUnsetValue $oldImgInfo
                            $imgInfoCell.Value = New-PhpArray
                        }
                    }
                    if ([string]::IsNullOrEmpty($fileText) -or $fileText.IndexOf([char]0) -ge 0) {
                        Write-PhpDiagnostic 2 ('getimagesize(' + $fileText + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    if (-not (Test-PhpOpenBasedir $fileText 'getimagesize' $true)) {
                        Write-PhpDiagnostic 2 ('getimagesize(' + $fileText + '): Failed to open stream: Operation not permitted')
                        return $false
                    }
                    $resolved = Resolve-PhpFilesystemPath $fileText $false
                    if (-not [IO.File]::Exists($resolved)) {
                        Write-PhpDiagnostic 2 ('getimagesize(' + $fileText + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    return $false
                }
                'readfile' {
                    Assert-PhpStringBuiltinArity 'readfile' $callArgs 1 3
                    $fileText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'readfile' 1 'filename')
                    if ([string]::IsNullOrEmpty($fileText) -or $fileText.IndexOf([char]0) -ge 0) {
                        Write-PhpDiagnostic 2 ('readfile(' + $fileText + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    if (-not (Test-PhpOpenBasedir $fileText 'readfile' $true)) {
                        Write-PhpDiagnostic 2 ('readfile(' + $fileText + '): Failed to open stream: Operation not permitted')
                        return $false
                    }
                    $resolved = Resolve-PhpFilesystemPath $fileText $false
                    if (-not [IO.File]::Exists($resolved)) {
                        Write-PhpDiagnostic 2 ('readfile(' + $fileText + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    try {
                        $raw = [IO.File]::ReadAllBytes($resolved)
                        Write-PhpBytes ([AllPhp.ByteValues.PhpBytes]::FromBytes($raw))
                        return [long]$raw.Length
                    } catch {
                        Write-PhpDiagnostic 2 ('readfile(' + $fileText + '): Failed to open stream: ' + $_.Exception.Message)
                        return $false
                    }
                }
                'file_get_contents' {
                    Assert-PhpStringBuiltinArity 'file_get_contents' $callArgs 1 5
                    $fileText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'file_get_contents' 1 'filename')
                    if ([string]::IsNullOrEmpty($fileText) -or $fileText.IndexOf([char]0) -ge 0) {
                        Write-PhpDiagnostic 2 ('file_get_contents(' + $fileText + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    if ($fileText -ieq 'php://input') {
                        if ($isCli -and ($CliContext.Keys -contains 'PhpInputBytes') -and $null -ne $CliContext['PhpInputBytes']) {
                            return ([AllPhp.ByteValues.PhpBytes]::FromBytes([byte[]]$CliContext['PhpInputBytes']))
                        }
                        return [AllPhp.ByteValues.PhpBytes]::Empty
                    }
                    if ($fileText -imatch '^https?://') {
                        try {
                            $httpMethod = 'GET'
                            $httpBody = [byte[]]@()
                            $httpHeaders = @{}
                            if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) {
                                $ctxObj = $callArgs[2]; if (Is-PhpRefCell $ctxObj) { $ctxObj = $ctxObj.Value }
                                if ($ctxObj -is [pscustomobject] -and $ctxObj.PSObject.Properties['StreamContextOptions'] -and (Is-PhpArray $ctxObj.StreamContextOptions)) {
                                    $httpKey = To-PhpKey (To-PhpBytes 'http') $false 'http'
                                    if ($ctxObj.StreamContextOptions.Items.Contains($httpKey)) {
                                        $hOpt = $ctxObj.StreamContextOptions.Items[$httpKey]
                                        if (Is-PhpRefCell $hOpt) { $hOpt = $hOpt.Value }
                                        if (Is-PhpArray $hOpt) {
                                            $mK = To-PhpKey (To-PhpBytes 'method') $false 'http'
                                            if ($hOpt.Items.Contains($mK)) { $httpMethod = (To-PhpText $hOpt.Items[$mK]).ToUpperInvariant() }
                                            $cK = To-PhpKey (To-PhpBytes 'content') $false 'http'
                                            if ($hOpt.Items.Contains($cK)) { $httpBody = (To-PhpBytes $hOpt.Items[$cK]).ToArray() }
                                            $hrK = To-PhpKey (To-PhpBytes 'header') $false 'http'
                                            if ($hOpt.Items.Contains($hrK)) {
                                                $hRawText = To-PhpText $hOpt.Items[$hrK]
                                                foreach ($hl in ($hRawText -split "`r?`n")) {
                                                    $ci = $hl.IndexOf(':')
                                                    if ($ci -gt 0) { $httpHeaders[$hl.Substring(0, $ci).Trim()] = $hl.Substring($ci + 1).Trim() }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            $targetHttpUrl = $fileText
                            $origHostHeader = ''
                            if ($targetHttpUrl -cmatch '^(https?://)localhost(:\d+.*)?$') {
                                $origHostHeader = 'localhost' + $(if ($Matches[2]) { ($Matches[2] -split '/', 2)[0] } else { '' })
                                $targetHttpUrl = $Matches[1] + '127.0.0.1' + $Matches[2]
                            }
                            $req = [System.Net.HttpWebRequest]::Create($targetHttpUrl)
                            if ($origHostHeader.Length -gt 0) { $req.Host = $origHostHeader }
                            $req.ServicePoint.Expect100Continue = $false
                            $req.KeepAlive = $false
                            $req.Method = $httpMethod
                            $req.Timeout = 15000
                            foreach ($hk in $httpHeaders.Keys) {
                                if ($hk -ieq 'content-type') { $req.ContentType = $httpHeaders[$hk] }
                                else { [void]$req.Headers.Add($hk, $httpHeaders[$hk]) }
                            }
                            if ($httpMethod -in @('POST','PUT','PATCH') -or $httpBody.Length -gt 0) {
                                $req.ContentLength = $httpBody.Length
                                $rqs = $req.GetRequestStream()
                                try { if ($httpBody.Length -gt 0) { $rqs.Write($httpBody, 0, $httpBody.Length) } }
                                finally { $rqs.Dispose() }
                            }
                            $resp = $req.GetResponse()
                            try {
                                $rps = $resp.GetResponseStream()
                                $rms = [IO.MemoryStream]::new()
                                $rps.CopyTo($rms)
                                $rBytes = $rms.ToArray()
                                $rms.Dispose()
                                return ([AllPhp.ByteValues.PhpBytes]::FromBytes($rBytes))
                            } finally {
                                $resp.Dispose()
                            }
                        } catch {
                            Write-PhpDiagnostic 2 ('file_get_contents(' + $fileText + '): Failed to open stream: ' + $_.Exception.Message)
                            return $false
                        }
                    }
                    if ($fileText -ieq 'php://stdin') {
                        $inArr = $state['StdinBytes']
                        $inPos = [int]$state['StdinPos']
                        if ($null -eq $inArr -or $inPos -ge $inArr.Length) {
                            return [AllPhp.ByteValues.PhpBytes]::Empty
                        }
                        $rem = $inArr.Length - $inPos
                        $buf = [byte[]]::new($rem)
                        [Array]::Copy($inArr, $inPos, $buf, 0, $rem)
                        $state['StdinPos'] = [long]$inArr.Length
                        return ([AllPhp.ByteValues.PhpBytes]::FromBytes($buf))
                    }
                    if ($fileText -cmatch '^data:([^,]*),(.*)$') {
                        $dataMeta = $Matches[1]
                        $dataPayload = $Matches[2]
                        $decodedPayload = [System.Uri]::UnescapeDataString($dataPayload)
                        if ($dataMeta -imatch '(?:^|;)base64(?:;|$)') {
                            try {
                                return ([AllPhp.ByteValues.PhpBytes]::FromBytes([System.Convert]::FromBase64String($decodedPayload)))
                            } catch {
                                Write-PhpDiagnostic 2 ('file_get_contents(' + $fileText + '): Failed to open stream: invalid data URI')
                                return $false
                            }
                        }
                        return ([AllPhp.ByteValues.PhpBytes]::FromBytes([System.Text.Encoding]::UTF8.GetBytes($decodedPayload)))
                    }
                    if (-not (Test-PhpOpenBasedir $fileText 'file_get_contents' $true)) {
                        Write-PhpDiagnostic 2 ('file_get_contents(' + $fileText + '): Failed to open stream: Operation not permitted')
                        return $false
                    }
                    $resolved = Resolve-PhpFilesystemPath $fileText $false
                    if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) {
                        Write-PhpDiagnostic 2 ('file_get_contents(' + $fileText + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    $fsRead = [IO.File]::Open($resolved, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
                    try {
                        $msRead = [IO.MemoryStream]::new()
                        $fsRead.CopyTo($msRead)
                        $bytesRead = $msRead.ToArray()
                        $msRead.Dispose()
                        return ([AllPhp.ByteValues.PhpBytes]::FromBytes($bytesRead))
                    } finally {
                        $fsRead.Dispose()
                    }
                }
                'file' {
                    Assert-PhpStringBuiltinArity 'file' $callArgs 1 3
                    $fileText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'file' 1 'filename')
                    if ([string]::IsNullOrEmpty($fileText) -or $fileText.IndexOf([char]0) -ge 0) {
                        Write-PhpDiagnostic 2 ('file(' + $fileText + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    if (-not (Test-PhpOpenBasedir $fileText 'file' $true)) {
                        Write-PhpDiagnostic 2 ('file(' + $fileText + '): Failed to open stream: Operation not permitted')
                        return $false
                    }
                    $resolved = Resolve-PhpFilesystemPath $fileText $false
                    if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) {
                        Write-PhpDiagnostic 2 ('file(' + $fileText + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    $flags = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'file' 2 'flags' } else { [long]0 }
                    $ignoreNl = (($flags -band 2) -ne 0)
                    $skipEmpty = (($flags -band 4) -ne 0)
                    $rawBytes = [IO.File]::ReadAllBytes($resolved)
                    $outArr = New-PhpArray
                    $pos = 0
                    while ($pos -lt $rawBytes.Length) {
                        $nl = [Array]::IndexOf($rawBytes, [byte]10, $pos)
                        $endPos = if ($nl -ge 0) { $nl + 1 } else { $rawBytes.Length }
                        $lineLen = $endPos - $pos
                        if ($ignoreNl) {
                            if ($lineLen -gt 0 -and $rawBytes[$pos + $lineLen - 1] -eq 10) {
                                $lineLen--
                                if ($lineLen -gt 0 -and $rawBytes[$pos + $lineLen - 1] -eq 13) { $lineLen-- }
                            }
                        }
                        if (-not ($skipEmpty -and $lineLen -eq 0)) {
                            $seg = [byte[]]::new($lineLen)
                            if ($lineLen -gt 0) { [Array]::Copy($rawBytes, $pos, $seg, 0, $lineLen) }
                            Set-PhpArrayItem $outArr $null ([AllPhp.ByteValues.PhpBytes]::FromBytes($seg)) $true
                        }
                        $pos = $endPos
                    }
                    return $outArr
                }
                'php_strip_whitespace' {
                    Assert-PhpStringBuiltinArity 'php_strip_whitespace' $callArgs 1 1
                    $fileText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'php_strip_whitespace' 1 'filename')
                    $resolved = Resolve-PhpFilesystemPath $fileText $false
                    if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) {
                        return [AllPhp.ByteValues.PhpBytes]::Empty
                    }
                    $srcText = [IO.File]::ReadAllText($resolved)
                    $stripped = [regex]::Replace($srcText, '("(?:\\.|[^"\\])*"|''(?:\\.|[^''\\])*''|/\*[\s\S]*?\*/|//[^\r\n]*|#(?!\[)[^\r\n]*)', {
                        param($m)
                        $v = $m.Value
                        if ($v.StartsWith('"') -or $v.StartsWith("'")) { return $v }
                        return ' '
                    })
                    $stripped = [regex]::Replace($stripped, '[ \t\r\n]+', ' ').Trim()
                    return (To-PhpBytes $stripped)
                }
                'unlink' {
                    Assert-PhpStringBuiltinArity 'unlink' $callArgs 1 2
                    $fileText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'unlink' 1 'filename')
                    if (-not (Test-PhpOpenBasedir $fileText 'unlink' $true)) { return $false }
                    $resolved = Resolve-PhpFilesystemPath $fileText $false
                    if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) {
                        Write-PhpDiagnostic 2 ('unlink(' + $fileText + '): No such file or directory')
                        return $false
                    }
                    [IO.File]::Delete($resolved)
                    return $true
                }
                'getenv' {
                    Assert-PhpStringBuiltinArity 'getenv' $callArgs 0 2
                    if ($callArgs.Count -eq 0) {
                        $arr = New-PhpArray
                        foreach ($de in [Environment]::GetEnvironmentVariables().GetEnumerator()) {
                            Set-PhpArrayItem $arr ([string]$de.Key) (To-PhpBytes ([string]$de.Value)) $false
                        }
                        return $arr
                    }
                    $varName = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'getenv' 1 'name')
                    $envVal = [Environment]::GetEnvironmentVariable($varName)
                    if ($null -eq $envVal -and $varName -cin @('TEST_PHP_EXECUTABLE_ESCAPED','TEST_PHP_EXECUTABLE')) {
                        return (To-PhpBytes '__ALL_PHP_SELF__')
                    }
                    if ($null -eq $envVal) { return $false }
                    return (To-PhpBytes $envVal)
                }
                'putenv' {
                    Assert-PhpStringBuiltinArity 'putenv' $callArgs 1 1
                    $assignStr = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'putenv' 1 'assignment')
                    if ($assignStr.Length -eq 0) {
                        Throw-PhpError 'ValueError' 'putenv(): Argument #1 ($assignment) must not be empty'
                    }
                    $eqIdx = $assignStr.IndexOf('=')
                    if ($eqIdx -eq 0) {
                        Write-PhpDiagnostic 2 'putenv(): Invalid parameter syntax'
                        return $false
                    }
                    if ($eqIdx -gt 0) {
                        [Environment]::SetEnvironmentVariable($assignStr.Substring(0, $eqIdx), $assignStr.Substring($eqIdx + 1))
                    } else {
                        [Environment]::SetEnvironmentVariable($assignStr, $null)
                    }
                    return $true
                }
                'escapeshellarg' {
                    Assert-PhpStringBuiltinArity 'escapeshellarg' $callArgs 1 1
                    $argStr = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'escapeshellarg' 1 'arg')
                    $esc = $argStr.Replace('"', ' ').Replace('%', ' ').Replace('!', ' ')
                    $trailSlashes = 0
                    for ($ei = $esc.Length - 1; $ei -ge 0 -and $esc[$ei] -ceq '\'; $ei--) { $trailSlashes++ }
                    if ($trailSlashes -gt 0) { $esc += ('\' * $trailSlashes) }
                    return (To-PhpBytes ('"' + $esc + '"'))
                }
                'exec' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 3) {
                        Throw-PhpError 'ArgumentCountError' ('exec() expects between 1 and 3 arguments, ' + $callArgs.Count + ' given')
                    }
                    $cmdStr = (Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'exec' 1 'command')).Trim()
                    if ([string]::IsNullOrEmpty($cmdStr)) {
                        Throw-PhpError 'ValueError' 'exec(): Argument #1 ($command) must not be empty'
                    }
                    $toks = [System.Collections.Generic.List[string]]::new()
                    $ti = 0
                    $cl = $cmdStr.Length
                    while ($ti -lt $cl) {
                        while ($ti -lt $cl -and ($cmdStr[$ti] -eq ' ' -or $cmdStr[$ti] -eq "`t")) { $ti++ }
                        if ($ti -ge $cl) { break }
                        $sbArg = [System.Text.StringBuilder]::new()
                        $inDq = $false; $inSq = $false
                        while ($ti -lt $cl) {
                            $ch = $cmdStr[$ti]
                            if ($inDq) {
                                if ($ch -ceq '\' -and $ti + 1 -lt $cl -and $cmdStr[$ti + 1] -ceq '"') {
                                    [void]$sbArg.Append('"'); $ti += 2; continue
                                }
                                if ($ch -ceq '"') { $inDq = $false; $ti++; continue }
                                [void]$sbArg.Append($ch); $ti++; continue
                            }
                            if ($inSq) {
                                if ($ch -ceq "'") { $inSq = $false; $ti++; continue }
                                [void]$sbArg.Append($ch); $ti++; continue
                            }
                            if ($ch -eq ' ' -or $ch -eq "`t") { break }
                            if ($ch -ceq '"') { $inDq = $true; $ti++; continue }
                            if ($ch -ceq "'") { $inSq = $true; $ti++; continue }
                            [void]$sbArg.Append($ch); $ti++
                        }
                        [void]$toks.Add($sbArg.ToString())
                    }
                    $allBinExec = [Environment]::GetEnvironmentVariable('ALL_PHP_BINARY')
                    $isSelfExec = ($toks.Count -gt 0 -and ($toks[0] -ceq '__ALL_PHP_SELF__' -or (-not [string]::IsNullOrEmpty($allBinExec) -and $toks[0] -ieq $allBinExec)))
                    $rawOutStr = ''
                    $exitCodeVal = [long]0
                    if ($isSelfExec) {
                        $childCode = $null
                        $childMode = 'file'
                        $childPath = ''
                        $childScriptArgs = [System.Collections.Generic.List[string]]::new()
                        for ($ai = 1; $ai -lt $toks.Count; $ai++) {
                            $tk = $toks[$ai]
                            if ($tk -in @('-n','--no-php-ini')) { continue }
                            if ($tk -ceq '-r' -and $ai + 1 -lt $toks.Count) {
                                $childCode = $toks[$ai + 1]
                                $childMode = 'body'
                                $childPath = 'Command line code'
                                $ai++
                                for ($ri = $ai + 1; $ri -lt $toks.Count; $ri++) { [void]$childScriptArgs.Add($toks[$ri]) }
                                break
                            }
                            if ($tk.StartsWith('-')) { continue }
                            $childPath = Resolve-PhpFilesystemPath $tk $false
                            $childCode = [IO.File]::ReadAllText($childPath, [Text.Encoding]::UTF8)
                            [void]$childScriptArgs.Add($childPath)
                            for ($ri = $ai + 1; $ri -lt $toks.Count; $ri++) { [void]$childScriptArgs.Add($toks[$ri]) }
                            break
                        }
                        $childMem = [System.IO.MemoryStream]::new()
                        $childCtx = @{
                            SourceMode = $childMode
                            SourcePath = $childPath
                            OutputByteStream = $childMem
                            ErrorByteStream = $childMem
                            InitialIni = @{}
                            ScriptArguments = @($childScriptArgs)
                        }
                        $savedFwdCls = $script:LastCallableForwardClass
                        $savedSubMissing = $script:LastSubtypeMissingClass
                        try {
                            [void](& $allPhpSelfRunBlock -Code $childCode -PhpDiagnostics -CliContext $childCtx)
                        } finally {
                            $script:LastCallableForwardClass = $savedFwdCls
                            $script:LastSubtypeMissingClass = $savedSubMissing
                        }
                        $rawOutBytes = $childMem.ToArray()
                        $childMem.Dispose()
                        $rawOutStr = [Text.Encoding]::UTF8.GetString($rawOutBytes)
                        $exitCodeVal = if ($childCtx.ContainsKey('ExitCode')) { [long]$childCtx['ExitCode'] } else { [long]0 }
                    } else {
                        $psi = [System.Diagnostics.ProcessStartInfo]::new()
                        $psi.UseShellExecute = $false
                        $psi.RedirectStandardOutput = $true
                        $psi.CreateNoWindow = $true
                        if ($state.ContainsKey('Cwd') -and [IO.Directory]::Exists([string]$state['Cwd'])) { $psi.WorkingDirectory = [string]$state['Cwd'] }
                        if ([IO.Path]::PathSeparator -ceq ';') { $psi.FileName = 'cmd.exe'; $psi.Arguments = '/c ' + $cmdStr }
                        else { $psi.FileName = '/bin/sh'; $psi.Arguments = '-c "' + $cmdStr.Replace('"', '\"') + '"' }
                        $proc = [System.Diagnostics.Process]::Start($psi)
                        $msOut = [IO.MemoryStream]::new()
                        $tOut = $proc.StandardOutput.BaseStream.CopyToAsync($msOut)
                        $proc.WaitForExit()
                        [void]$tOut.Wait()
                        $exitCodeVal = [long]$proc.ExitCode
                        $rawOutStr = [Text.Encoding]::UTF8.GetString($msOut.ToArray())
                        $msOut.Dispose(); $proc.Dispose()
                    }
                    $outLines = [System.Collections.Generic.List[string]]::new()
                    if ($rawOutStr.Length -gt 0) {
                        if ($rawOutStr.EndsWith("`r`n")) { $rawOutStr = $rawOutStr.Substring(0, $rawOutStr.Length - 2) }
                        elseif ($rawOutStr.EndsWith("`n")) { $rawOutStr = $rawOutStr.Substring(0, $rawOutStr.Length - 1) }
                        foreach ($rl in ($rawOutStr -split "`r?`n", -1)) {
                            [void]$outLines.Add($rl.TrimEnd([char[]]@(' ',"`t","`r")))
                        }
                    }
                    if ($callArgs.Count -ge 2 -and $null -ne $callArgs[1] -and (Is-PhpRefCell $callArgs[1])) {
                        $outArr = $callArgs[1].Value
                        if (-not (Is-PhpArray $outArr)) {
                            $outArr = New-PhpArray
                            $callArgs[1].Value = $outArr
                        }
                        foreach ($ol in $outLines) {
                            Set-PhpArrayItem $outArr $null (To-PhpBytes $ol) $true
                        }
                    }
                    if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2] -and (Is-PhpRefCell $callArgs[2])) {
                        $callArgs[2].Value = $exitCodeVal
                    }
                    $lastLine = if ($outLines.Count -gt 0) { $outLines[$outLines.Count - 1] } else { '' }
                    return (To-PhpBytes $lastLine)
                }
                { $_ -in @('highlight_string', 'show_source', 'highlight_file') } {
                    $fnLower = ConvertTo-PhpAsciiLower $name
                    Assert-PhpStringBuiltinArity $fnLower $callArgs 1 2
                    $srcText = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] $fnLower 1 $(if ($fnLower -ceq 'highlight_string') { 'string' } else { 'filename' }))
                    if ($fnLower -ne 'highlight_string') {
                        $srcPathRes = Resolve-PhpFilesystemPath $srcText $false
                        if (-not (Test-Path -LiteralPath $srcPathRes -PathType Leaf)) {
                            Write-PhpDiagnostic 2 ($fnLower + '(' + $srcText + '): Failed to open stream: No such file or directory')
                            return $false
                        }
                        $srcText = [IO.File]::ReadAllText($srcPathRes)
                    }
                    $cHtml = if ($state.Ini.ContainsKey('highlight.html') -and -not [string]::IsNullOrEmpty([string]$state.Ini['highlight.html'])) { [string]$state.Ini['highlight.html'] } else { '#000000' }
                    $cDef = if ($state.Ini.ContainsKey('highlight.default') -and -not [string]::IsNullOrEmpty([string]$state.Ini['highlight.default'])) { [string]$state.Ini['highlight.default'] } else { '#0000BB' }
                    $cKw = if ($state.Ini.ContainsKey('highlight.keyword') -and -not [string]::IsNullOrEmpty([string]$state.Ini['highlight.keyword'])) { [string]$state.Ini['highlight.keyword'] } else { '#007700' }
                    $cStr = if ($state.Ini.ContainsKey('highlight.string') -and -not [string]::IsNullOrEmpty([string]$state.Ini['highlight.string'])) { [string]$state.Ini['highlight.string'] } else { '#DD0000' }
                    $cCom = if ($state.Ini.ContainsKey('highlight.comment') -and -not [string]::IsNullOrEmpty([string]$state.Ini['highlight.comment'])) { [string]$state.Ini['highlight.comment'] } else { '#FF8000' }
                    $hlNorm = $srcText.Replace("`r`n", "`n").Replace("`r", "`n")
                    $hlSb = [System.Text.StringBuilder]::new('<pre><code style="color: ' + $cHtml + '">')
                    $hlState = @{ Color = '' }
                    $emitHl = {
                        param([string]$txt, [string]$col)
                        if ($txt.Length -eq 0) { return }
                        if ($col -cne $hlState.Color) {
                            if ($hlState.Color.Length -gt 0 -and $hlState.Color -cne $cHtml) { [void]$hlSb.Append('</span>') }
                            if ($col -cne $cHtml) { [void]$hlSb.Append('<span style="color: ' + $col + '">') }
                            $hlState.Color = $col
                        }
                        [void]$hlSb.Append($txt.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;'))
                    }
                    $hlKwSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                    foreach ($kwItem in @('__halt_compiler','abstract','and','array','as','break','callable','case','catch','class','clone','const','continue','declare','default','die','do','echo','else','elseif','empty','enddeclare','endfor','endforeach','endif','endswitch','endwhile','enum','eval','exit','extends','final','finally','fn','for','foreach','function','global','goto','if','implements','include','include_once','instanceof','insteadof','interface','isset','list','match','namespace','new','or','print','private','protected','public','readonly','require','require_once','return','static','switch','throw','trait','try','unset','use','var','while','xor','yield')) {
                        [void]$hlKwSet.Add($kwItem)
                    }
                    $openHlPattern = '<\?(?:php(?=[ \t\n]|$)|=)'
                    if ($isCli -and $state.Ini.ContainsKey('short_open_tag') -and ([string]$state.Ini['short_open_tag']).Trim().ToLowerInvariant() -in @('1','on','true','yes')) {
                        $openHlPattern = '<\?(?:php(?=[ \t\n]|$)|=)?'
                    }
                    $openHlRx = [regex]::new($openHlPattern, [Text.RegularExpressions.RegexOptions]::IgnoreCase)
                    $hdrHlRx = [regex]::new('\G<<<[ \t]*(?:''(?<nowdoc>[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*)''|"(?<quoted>[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*)"|(?<bare>[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*))\n')
                    $hlTokenRx = if ($null -ne $script:ALLPhpFileTokenRxV9) { $script:ALLPhpFileTokenRxV9 } else { $script:ALLPhpTokenRxV9 }
                    $hlInPhp = $false
                    for ($hi = 0; $hi -lt $hlNorm.Length;) {
                        if (-not $hlInPhp) {
                            $om = $openHlRx.Match($hlNorm, $hi)
                            $hStop = if ($om.Success) { $om.Index } else { $hlNorm.Length }
                            if ($hStop -gt $hi) {
                                & $emitHl $hlNorm.Substring($hi, $hStop - $hi) $cHtml
                            }
                            $hi = $hStop
                            if (-not $om.Success) { break }
                            $openTokText = $om.Value
                            $hi += $om.Length
                            if ($openTokText -ieq '<?php' -and $hi -lt $hlNorm.Length -and $hlNorm[$hi] -in @([char]' ', [char]"`t", [char]"`n")) {
                                $openTokText += $hlNorm[$hi]
                                $hi++
                            }
                            & $emitHl $openTokText $cDef
                            $hlInPhp = $true
                            continue
                        }
                        if ($hi + 1 -lt $hlNorm.Length -and $hlNorm[$hi] -ceq '?' -and $hlNorm[$hi + 1] -ceq '>') {
                            & $emitHl '?>' $cDef
                            $hi += 2
                            if ($hi -lt $hlNorm.Length -and $hlNorm[$hi] -ceq [char]10) {
                                & $emitHl "`n" $cDef
                                $hi++
                            }
                            $hlInPhp = $false
                            continue
                        }
                        $hm = $hdrHlRx.Match($hlNorm, $hi)
                        if ($hm.Success -and $hm.Index -eq $hi) {
                            $hIsNow = $hm.Groups['nowdoc'].Success
                            $hLbl = if ($hIsNow) { $hm.Groups['nowdoc'].Value } elseif ($hm.Groups['quoted'].Success) { $hm.Groups['quoted'].Value } else { $hm.Groups['bare'].Value }
                            $hCloseRx = [regex]::new('^(?<indent>[ \t]*)' + [regex]::Escape($hLbl) + '(?![A-Za-z_0-9\x80-\uffff])')
                            $hBodyStart = $hi + $hm.Length
                            $hPos = $hBodyStart
                            $hCloseMatch = $null
                            while ($hPos -le $hlNorm.Length) {
                                $hLineEnd = $hlNorm.IndexOf([char]10, $hPos)
                                if ($hLineEnd -lt 0) { $hLineEnd = $hlNorm.Length }
                                $hCloseMatch = $hCloseRx.Match($hlNorm.Substring($hPos, $hLineEnd - $hPos))
                                if ($hCloseMatch.Success) { break }
                                if ($hLineEnd -eq $hlNorm.Length) { $hCloseMatch = $null; break }
                                $hPos = $hLineEnd + 1
                            }
                            if ($null -ne $hCloseMatch) {
                                & $emitHl $hm.Value $cKw
                                $hBodyText = $hlNorm.Substring($hBodyStart, $hPos - $hBodyStart)
                                if ($hBodyText.Length -gt 0) {
                                    & $emitHl $hBodyText $cStr
                                }
                                & $emitHl $hCloseMatch.Value $cKw
                                $hi = $hPos + $hCloseMatch.Length
                                continue
                            }
                        }
                        if ($hi + 1 -lt $hlNorm.Length -and $hlNorm[$hi] -ceq '/' -and $hlNorm[$hi + 1] -ceq '*') {
                            $endComHl = $hlNorm.IndexOf('*/', $hi + 2, [StringComparison]::Ordinal)
                            $comSlice = if ($endComHl -ge 0) { $hlNorm.Substring($hi, ($endComHl + 2) - $hi) } else { $hlNorm.Substring($hi) }
                            & $emitHl $comSlice $cCom
                            $hi += $comSlice.Length
                            continue
                        }
                        $tm = $hlTokenRx.Match($hlNorm, $hi)
                        if (-not $tm.Success -or $tm.Index -ne $hi) {
                            $unkCh = [string]$hlNorm[$hi]
                            & $emitHl $unkCh $cKw
                            $hi++
                            continue
                        }
                        $tv = $tm.Value
                        $hi += $tv.Length
                        if ($tv -cmatch '^[ \t\n]+$') {
                            if ($hlState.Color.Length -eq 0) { $hlState.Color = $cHtml }
                            & $emitHl $tv $hlState.Color
                        } elseif ($tv.StartsWith('//') -or $tv.StartsWith('/*') -or ($tv.StartsWith('#') -and $tv -cne '#[')) {
                            & $emitHl $tv $cCom
                        } elseif ($tv.StartsWith('"') -or $tv.StartsWith('`')) {
                            $sIdx = 1
                            $sLim = $tv.Length - 1
                            $segStart = 0
                            while ($sIdx -lt $sLim) {
                                $sCh = $tv[$sIdx]
                                if ($sCh -ceq [char]'\' -and ($sIdx + 1) -lt $sLim) {
                                    $sIdx += 2
                                    continue
                                }
                                if ($sCh -ceq [char]'$' -and ($sIdx + 1) -lt $sLim) {
                                    $nCh = $tv[$sIdx + 1]
                                    if ($nCh -cmatch '[A-Za-z_\x80-\uffff]') {
                                        if ($sIdx -gt $segStart) {
                                            & $emitHl ($tv.Substring($segStart, $sIdx - $segStart)) $cStr
                                        }
                                        $vEnd = $sIdx + 2
                                        while ($vEnd -lt $sLim -and $tv[$vEnd] -cmatch '[A-Za-z_0-9\x80-\uffff]') { $vEnd++ }
                                        & $emitHl ($tv.Substring($sIdx, $vEnd - $sIdx)) $cDef
                                        $segStart = $vEnd
                                        $sIdx = $vEnd
                                        continue
                                    }
                                }
                                if ($sCh -ceq [char]'{' -and ($sIdx + 1) -lt $sLim -and $tv[$sIdx + 1] -ceq [char]'$') {
                                    $cEnd = $tv.IndexOf([char]'}', $sIdx + 2)
                                    if ($cEnd -gt 0 -and $cEnd -lt $sLim) {
                                        if ($sIdx -gt $segStart) {
                                            & $emitHl ($tv.Substring($segStart, $sIdx - $segStart)) $cStr
                                        }
                                        & $emitHl ($tv.Substring($sIdx, $cEnd - $sIdx + 1)) $cDef
                                        $segStart = $cEnd + 1
                                        $sIdx = $cEnd + 1
                                        continue
                                    }
                                }
                                $sIdx++
                            }
                            if ($segStart -lt $tv.Length) {
                                & $emitHl ($tv.Substring($segStart)) $cStr
                            }
                        } elseif ($tv.StartsWith('''')) {
                            & $emitHl $tv $cStr
                        } elseif ($tv.StartsWith('$')) {
                            & $emitHl $tv $cDef
                        } elseif ($tv -cmatch '^[0-9]|^\.[0-9]') {
                            & $emitHl $tv $cDef
                        } elseif ($hlKwSet.Contains($tv)) {
                            & $emitHl $tv $cKw
                        } elseif ($tv -cmatch '^[\\A-Za-z_\x80-\uffff]') {
                            & $emitHl $tv $cDef
                        } else {
                            & $emitHl $tv $cKw
                        }
                    }
                    if ($hlState.Color.Length -gt 0 -and $hlState.Color -cne $cHtml) { [void]$hlSb.Append('</span>') }
                    [void]$hlSb.Append('</code></pre>')
                    $htmlBytes = To-PhpBytes ($hlSb.ToString())
                    if ($callArgs.Count -ge 2 -and (Is-Truthy $callArgs[1])) { return $htmlBytes }
                    Write-PhpBytes $htmlBytes
                    return $true
                }
                'assert' {
                    $zendAssertions = if ($state.Ini.ContainsKey('zend.assertions')) { [long]$state.Ini['zend.assertions'] } else { [long]1 }
                    if ($zendAssertions -le 0) { return $true }
                    if ($callArgs.Count -lt 1) {
                        Throw-PhpError 'ArgumentCountError' 'assert() expects at least 1 argument, 0 given'
                    }
                    $cond = $callArgs[0]
                    $desc = if ($callArgs.Count -ge 2) { $callArgs[1] } else { $null }
                    return (Invoke-PhpAssert $cond ($callArgs.Count -ge 2) $desc)
                }
                'assert_options' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ('assert_options() expects between 1 and 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    Write-PhpDiagnostic 8192 'Function assert_options() is deprecated since 8.3'
                    $opt = To-PhpInt (To-Number $callArgs[0])
                    $hasNew = ($callArgs.Count -ge 2)
                    $newVal = if ($hasNew) { $callArgs[1] } else { $null }
                    switch ($opt) {
                        1 {
                            $prev = if ($state.Ini.ContainsKey('assert.active') -and [string]$state.Ini['assert.active'] -ceq '0') { [long]0 } else { [long]1 }
                            if ($hasNew) { $state.Ini['assert.active'] = if (Is-Truthy $newVal) { '1' } else { '0' } }
                            return $prev
                        }
                        2 {
                            $prev = if ($state.ContainsKey('AssertCallback')) { $state['AssertCallback'] } elseif ($state.Ini.ContainsKey('assert.callback') -and -not [string]::IsNullOrEmpty([string]$state.Ini['assert.callback'])) { To-PhpBytes ([string]$state.Ini['assert.callback']) } else { $null }
                            if ($hasNew) {
                                $state['AssertCallback'] = $newVal
                                if (Is-PhpStringValue $newVal) { $state.Ini['assert.callback'] = Get-PhpHostText $newVal }
                            }
                            return $prev
                        }
                        3 {
                            $prev = if ($state.Ini.ContainsKey('assert.bail') -and [string]$state.Ini['assert.bail'] -ceq '1') { [long]1 } else { [long]0 }
                            if ($hasNew) { $state.Ini['assert.bail'] = if (Is-Truthy $newVal) { '1' } else { '0' } }
                            return $prev
                        }
                        4 {
                            $prev = if ($state.Ini.ContainsKey('assert.warning') -and [string]$state.Ini['assert.warning'] -ceq '0') { [long]0 } else { [long]1 }
                            if ($hasNew) { $state.Ini['assert.warning'] = if (Is-Truthy $newVal) { '1' } else { '0' } }
                            return $prev
                        }
                        5 {
                            return [long]0
                        }
                        6 {
                            $prev = if ($state.Ini.ContainsKey('assert.exception') -and [string]$state.Ini['assert.exception'] -ceq '0') { [long]0 } else { [long]1 }
                            if ($hasNew) { $state.Ini['assert.exception'] = if (Is-Truthy $newVal) { '1' } else { '0' } }
                            return $prev
                        }
                        default {
                            Throw-PhpError 'ValueError' ('assert_options(): Argument #1 ($option) must be an ASSERT_* constant')
                        }
                    }
                }
                'php_sapi_name' {
                    Assert-PhpStringBuiltinArity 'php_sapi_name' $callArgs 0 0
                    return (To-PhpBytes 'cli')
                }
                'stream_get_contents' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 3) {
                        Throw-PhpError 'ArgumentCountError' ('stream_get_contents() expects between 1 and 3 arguments, ' + $callArgs.Count + ' given')
                    }
                    $stream = $callArgs[0]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                    if ($null -eq $stream -or -not ($stream -is [pscustomobject] -and (($stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource) -or ($stream.PSObject.Properties['PhpType'] -and $stream.PhpType -ceq 'resource')))) {
                        Throw-PhpError 'TypeError' ('stream_get_contents(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $stream) + ' given')
                    }
                    $maxLen = if ($callArgs.Count -ge 2 -and $null -ne $callArgs[1]) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'stream_get_contents' 2 'length' $true } else { [long]-1 }
                    $reqOffset = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinInteger $callArgs[2] 'stream_get_contents' 3 'offset' } else { [long]-1 }
                    $resId = if ($stream.PSObject.Properties['ResourceId']) { [long]$stream.ResourceId } else { [long]0 }
                    if ($resId -eq 1) {
                        $inArr = $state['StdinBytes']
                        $curPos = if ($reqOffset -ge 0) { [int]$reqOffset } else { [int]$state['StdinPos'] }
                        if ($null -eq $inArr -or $curPos -ge $inArr.Length) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                        $avail = $inArr.Length - $curPos
                        $take = if ($maxLen -lt 0) { $avail } else { [int][Math]::Min($maxLen, [long]$avail) }
                        if ($take -le 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                        $buf = [byte[]]::new($take)
                        [Array]::Copy($inArr, $curPos, $buf, 0, $take)
                        $state['StdinPos'] = [long]($curPos + $take)
                        return ([AllPhp.ByteValues.PhpBytes]::FromBytes($buf))
                    }
                    $sPath = if ($stream.PSObject.Properties['StreamPath']) { [string]$stream.StreamPath } else { '' }
                    $rawStreamBytes = [byte[]]@()
                    if ($sPath -cmatch '^data:([^,]*),(.*)$') {
                        $dMeta = $Matches[1]; $dBody = $Matches[2]
                        if ($dMeta -match ';base64') { $rawStreamBytes = [Convert]::FromBase64String($dBody) }
                        else { $rawStreamBytes = [Text.Encoding]::UTF8.GetBytes([Uri]::UnescapeDataString($dBody)) }
                    } elseif (-not [string]::IsNullOrEmpty($sPath) -and [IO.File]::Exists($sPath)) {
                        $rawStreamBytes = [IO.File]::ReadAllBytes($sPath)
                    }
                    $curPos = if ($reqOffset -ge 0) { $reqOffset } elseif ($stream.PSObject.Properties['StreamPos']) { [long]$stream.StreamPos } else { [long]0 }
                    $avail = [Math]::Max([long]0, [long]$rawStreamBytes.Length - $curPos)
                    $take = if ($maxLen -lt 0) { [int]$avail } else { [int][Math]::Min($maxLen, $avail) }
                    if ($take -le 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    $slice = [byte[]]::new($take)
                    [Array]::Copy($rawStreamBytes, [int]$curPos, $slice, 0, $take)
                    if ($stream.PSObject.Properties['StreamPos']) { $stream.StreamPos = $curPos + $take }
                    else { $stream | Add-Member -NotePropertyName StreamPos -NotePropertyValue ($curPos + $take) -Force }
                    return ([AllPhp.ByteValues.PhpBytes]::FromBytes($slice))
                }
                'getcwd' {
                    Assert-PhpStringBuiltinArity 'getcwd' $callArgs 0 0
                    return (To-PhpBytes (Get-PhpCwd))
                }
                'chdir' {
                    Assert-PhpStringBuiltinArity 'chdir' $callArgs 1 1
                    $rawDir = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'chdir' 1 'directory')
                    if ([string]::IsNullOrEmpty($rawDir) -or $rawDir.IndexOf([char]0) -ge 0) {
                        Write-PhpDiagnostic 2 ('chdir(): No such file or directory (errno 2)')
                        return $false
                    }
                    if (-not (Test-PhpOpenBasedir $rawDir 'chdir' $true)) { return $false }
                    $canonDir = Get-PhpCanonicalPath $rawDir
                    if (-not [IO.Directory]::Exists($canonDir)) {
                        Write-PhpDiagnostic 2 ('chdir(): No such file or directory (errno 2)')
                        return $false
                    }
                    $state['Cwd'] = $canonDir
                    try { [Environment]::CurrentDirectory = $canonDir } catch {}
                    return $true
                }
                'mkdir' {
                    Assert-PhpStringBuiltinArity 'mkdir' $callArgs 1 4
                    $rawDir = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'mkdir' 1 'directory')
                    $recursive = if ($callArgs.Count -ge 3) { ConvertTo-PhpBuiltinBoolean $callArgs[2] 'mkdir' 3 'recursive' } else { $false }
                    if ([string]::IsNullOrEmpty($rawDir) -or $rawDir.IndexOf([char]0) -ge 0) {
                        Write-PhpDiagnostic 2 'mkdir(): Invalid path'
                        return $false
                    }
                    if (-not (Test-PhpOpenBasedir $rawDir 'mkdir' $true)) { return $false }
                    $resolved = Resolve-PhpFilesystemPath $rawDir $true
                    if ([IO.Directory]::Exists($resolved) -or [IO.File]::Exists($resolved)) {
                        Write-PhpDiagnostic 2 'mkdir(): File exists'
                        return $false
                    }
                    $parentD = [IO.Path]::GetDirectoryName($resolved)
                    if (-not $recursive -and -not [string]::IsNullOrEmpty($parentD) -and -not [IO.Directory]::Exists($parentD)) {
                        Write-PhpDiagnostic 2 'mkdir(): No such file or directory'
                        return $false
                    }
                    try {
                        [void][IO.Directory]::CreateDirectory($resolved)
                        return $true
                    } catch {
                        Write-PhpDiagnostic 2 ('mkdir(): ' + $_.Exception.Message)
                        return $false
                    }
                }
                'rmdir' {
                    Assert-PhpStringBuiltinArity 'rmdir' $callArgs 1 2
                    $rawDir = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'rmdir' 1 'directory')
                    if ([string]::IsNullOrEmpty($rawDir) -or $rawDir.IndexOf([char]0) -ge 0) {
                        Write-PhpDiagnostic 2 ('rmdir(' + $rawDir + '): No such file or directory')
                        return $false
                    }
                    if (-not (Test-PhpOpenBasedir $rawDir 'rmdir' $true)) { return $false }
                    $resolved = Resolve-PhpFilesystemPath $rawDir $false
                    if (-not [IO.Directory]::Exists($resolved)) {
                        Write-PhpDiagnostic 2 ('rmdir(' + $rawDir + '): No such file or directory')
                        return $false
                    }
                    try {
                        [IO.Directory]::Delete($resolved, $false)
                        return $true
                    } catch {
                        Write-PhpDiagnostic 2 ('rmdir(' + $rawDir + '): Directory not empty')
                        return $false
                    }
                }
                'opendir' {
                    Assert-PhpStringBuiltinArity 'opendir' $callArgs 1 2
                    $rawDir = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'opendir' 1 'directory')
                    $h = Open-PhpDirHandle $rawDir 'opendir'
                    if ($null -eq $h) { return $false }
                    return $h
                }
                'readdir' {
                    Assert-PhpStringBuiltinArity 'readdir' $callArgs 0 1
                    $h = if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) { $callArgs[0] } elseif ($state.ContainsKey('LastDirHandle')) { $state['LastDirHandle'] } else { $null }
                    if (Is-PhpRefCell $h) { $h = $h.Value }
                    if ($null -eq $h -or -not ($h.PSObject.Properties['DirEntries']) -or $null -eq $h.DirEntries) { return $false }
                    if ($h.DirPos -ge $h.DirEntries.Count) { return $false }
                    $ent = [string]$h.DirEntries[$h.DirPos]
                    $h.DirPos = [long]$h.DirPos + 1
                    return (To-PhpBytes $ent)
                }
                'closedir' {
                    Assert-PhpStringBuiltinArity 'closedir' $callArgs 0 1
                    $h = if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) { $callArgs[0] } elseif ($state.ContainsKey('LastDirHandle')) { $state['LastDirHandle'] } else { $null }
                    if (Is-PhpRefCell $h) { $h = $h.Value }
                    if ($null -ne $h) {
                        if ($h.PSObject.Properties['StreamKind'] -and $h.StreamKind -ceq 'user' -and $h.PSObject.Properties['WrapperObject'] -and $null -ne $h.WrapperObject) {
                            if ($null -ne (Find-OptionalPhpMethod $h.WrapperObject.Class 'dir_closedir')) {
                                [void](Invoke-PhpMethod $h.WrapperObject 'dir_closedir' @())
                            }
                        }
                        if ($h.PSObject.Properties['DirEntries']) { $h.DirEntries = $null; $h.DirClosed = $true }
                        $h | Add-Member -NotePropertyName IsClosed -NotePropertyValue $true -Force
                    }
                    return $null
                }
                'rewinddir' {
                    Assert-PhpStringBuiltinArity 'rewinddir' $callArgs 0 1
                    $h = if ($callArgs.Count -ge 1 -and $null -ne $callArgs[0]) { $callArgs[0] } elseif ($state.ContainsKey('LastDirHandle')) { $state['LastDirHandle'] } else { $null }
                    if (Is-PhpRefCell $h) { $h = $h.Value }
                    if ($null -ne $h -and $h.PSObject.Properties['DirEntries']) { $h.DirPos = [long]0 }
                    return $null
                }
                'scandir' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 3) {
                        Throw-PhpError 'ArgumentCountError' ('scandir() expects between 1 and 3 arguments, ' + $callArgs.Count + ' given')
                    }
                    $rawDir = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'scandir' 1 'directory')
                    $sortOrder = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'scandir' 2 'sorting_order' } else { [long]0 }
                    if (-not (Test-PhpOpenBasedir $rawDir 'scandir' $true)) {
                        Write-PhpDiagnostic 2 ('scandir(' + $rawDir + '): Failed to open directory: Operation not permitted')
                        Write-PhpDiagnostic 2 'scandir(): (errno 1): Operation not permitted'
                        return $false
                    }
                    $resolved = Resolve-PhpFilesystemPath $rawDir $false
                    if (-not [IO.Directory]::Exists($resolved)) {
                        Write-PhpDiagnostic 2 ('scandir(' + $rawDir + '): Failed to open directory: No such file or directory')
                        return $false
                    }
                    $items = [System.Collections.Generic.List[string]]::new()
                    [void]$items.Add('.')
                    [void]$items.Add('..')
                    foreach ($p in [IO.Directory]::GetFileSystemEntries($resolved)) {
                        [void]$items.Add([IO.Path]::GetFileName($p))
                    }
                    $arrList = @($items)
                    if ($sortOrder -eq 0) { $arrList = @($arrList | Sort-Object) }
                    elseif ($sortOrder -eq 1) { $arrList = @($arrList | Sort-Object -Descending) }
                    $out = New-PhpArray
                    foreach ($it in $arrList) { Set-PhpArrayItem $out $null (To-PhpBytes $it) $true }
                    return $out
                }
                'dir' {
                    Assert-PhpStringBuiltinArity 'dir' $callArgs 1 2
                    $rawDir = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'dir' 1 'directory')
                    $h = Open-PhpDirHandle $rawDir 'dir'
                    if ($null -eq $h) { return $false }
                    Ensure-PhpPrelude
                    $propsDict = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    $propsDict['path'] = To-PhpBytes $rawDir
                    $propsDict['handle'] = $h
                    $dObj = [pscustomobject]@{
                        PhpType = 'object'
                        Id = (New-PhpObjectId)
                        Class = 'Directory'
                        Props = $propsDict
                    }
                    if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($dObj) }
                    return $dObj
                }
                { $_ -in @('file_exists','is_dir','is_file','is_link','is_readable','is_writable','is_writeable','is_executable') } {
                    $fnL = ConvertTo-PhpAsciiLower $name
                    Assert-PhpStringBuiltinArity $fnL $callArgs 1 1
                    $rawP = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] $fnL 1 'filename')
                    if ([string]::IsNullOrEmpty($rawP) -or $rawP.IndexOf([char]0) -ge 0) { return $false }
                    if (-not (Test-PhpOpenBasedir $rawP $fnL $true)) { return $false }
                    $resolved = Resolve-PhpFilesystemPath $rawP $false
                    if ($fnL -ceq 'is_link') {
                        if (-not ([IO.File]::Exists($resolved) -or [IO.Directory]::Exists($resolved))) { return $false }
                        $attrs = [IO.File]::GetAttributes($resolved)
                        return (($attrs -band [IO.FileAttributes]::ReparsePoint) -ne 0)
                    }
                    if ($fnL -ceq 'is_dir') { return [IO.Directory]::Exists($resolved) }
                    if ($fnL -ceq 'is_file') { return [IO.File]::Exists($resolved) }
                    $existsAny = ([IO.File]::Exists($resolved) -or [IO.Directory]::Exists($resolved))
                    if (-not $existsAny) { return $false }
                    if ($fnL -ceq 'file_exists' -or $fnL -ceq 'is_readable') { return $true }
                    if ($fnL -ceq 'is_writable' -or $fnL -ceq 'is_writeable') {
                        if ([IO.Directory]::Exists($resolved)) { return $true }
                        $attrs = [IO.File]::GetAttributes($resolved)
                        return (($attrs -band [IO.FileAttributes]::ReadOnly) -eq 0)
                    }
                    if ($fnL -ceq 'is_executable') {
                        if ([IO.Directory]::Exists($resolved)) { return $false }
                        return ($resolved -imatch '\.(exe|bat|cmd|com|ps1)$')
                    }
                    return $false
                }
                { $_ -in @('stat','lstat') } {
                    $fnL = ConvertTo-PhpAsciiLower $name
                    Assert-PhpStringBuiltinArity $fnL $callArgs 1 1
                    $rawP = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] $fnL 1 'filename')
                    if (-not (Test-PhpOpenBasedir $rawP $fnL $true)) { return $false }
                    $resolved = Resolve-PhpFilesystemPath $rawP $false
                    if (-not ([IO.File]::Exists($resolved) -or [IO.Directory]::Exists($resolved))) {
                        Write-PhpDiagnostic 2 ($fnL + '(): stat failed for ' + $rawP)
                        return $false
                    }
                    return (New-PhpStatArray $resolved)
                }
                { $_ -in @('filesize','filetype','fileatime','filectime','filemtime','fileperms','fileowner','filegroup','fileinode') } {
                    $fnL = ConvertTo-PhpAsciiLower $name
                    Assert-PhpStringBuiltinArity $fnL $callArgs 1 1
                    $rawP = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] $fnL 1 'filename')
                    if (-not (Test-PhpOpenBasedir $rawP $fnL $true)) { return $false }
                    $resolved = Resolve-PhpFilesystemPath $rawP $false
                    $isD = [IO.Directory]::Exists($resolved)
                    $isF = [IO.File]::Exists($resolved)
                    if (-not $isD -and -not $isF) {
                        Write-PhpDiagnostic 2 ($fnL + '(): stat failed for ' + $rawP)
                        return $false
                    }
                    if ($fnL -ceq 'filetype') {
                        if (($([IO.File]::GetAttributes($resolved)) -band [IO.FileAttributes]::ReparsePoint) -ne 0) { return (To-PhpBytes 'link') }
                        return (To-PhpBytes $(if ($isD) { 'dir' } else { 'file' }))
                    }
                    $info = if ($isD) { [IO.DirectoryInfo]::new($resolved) } else { [IO.FileInfo]::new($resolved) }
                    switch ($fnL) {
                        'filesize' { return $(if ($isD) { [long]0 } else { [long]$info.Length }) }
                        'fileatime' { return [DateTimeOffset]::new($info.LastAccessTimeUtc).ToUnixTimeSeconds() }
                        'filectime' { return [DateTimeOffset]::new($info.CreationTimeUtc).ToUnixTimeSeconds() }
                        'filemtime' { return [DateTimeOffset]::new($info.LastWriteTimeUtc).ToUnixTimeSeconds() }
                        'fileperms' {
                            $ro = ((-not $isD) -and (($info.Attributes -band [IO.FileAttributes]::ReadOnly) -ne 0))
                            return $(if ($isD) { [long]16895 } elseif ($ro) { [long]33060 } else { [long]33206 })
                        }
                        default { return [long]0 }
                    }
                }
                'chmod' {
                    Assert-PhpStringBuiltinArity 'chmod' $callArgs 2 2
                    $rawP = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'chmod' 1 'filename')
                    $perms = ConvertTo-PhpBuiltinInteger $callArgs[1] 'chmod' 2 'permissions'
                    if (-not (Test-PhpOpenBasedir $rawP 'chmod' $true)) { return $false }
                    $resolved = Resolve-PhpFilesystemPath $rawP $false
                    if (-not ([IO.File]::Exists($resolved) -or [IO.Directory]::Exists($resolved))) {
                        Write-PhpDiagnostic 2 'chmod(): No such file or directory'
                        return $false
                    }
                    if ([IO.File]::Exists($resolved)) {
                        $attrs = [IO.File]::GetAttributes($resolved)
                        if (($perms -band 0x80) -eq 0) { [IO.File]::SetAttributes($resolved, ($attrs -bor [IO.FileAttributes]::ReadOnly)) }
                        else { [IO.File]::SetAttributes($resolved, ($attrs -band (-bnot [IO.FileAttributes]::ReadOnly))) }
                    }
                    return $true
                }
                'copy' {
                    Assert-PhpStringBuiltinArity 'copy' $callArgs 2 3
                    $srcRaw = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'copy' 1 'from')
                    $dstRaw = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'copy' 2 'to')
                    if (-not (Test-PhpOpenBasedir $srcRaw 'copy' $true)) {
                        return $false
                    }
                    if (-not (Test-PhpOpenBasedir $dstRaw 'copy' $true)) {
                        Write-PhpDiagnostic 2 ('copy(' + $dstRaw + '): Failed to open stream: Operation not permitted')
                        return $false
                    }
                    $srcRes = Resolve-PhpFilesystemPath $srcRaw $false
                    $dstRes = Resolve-PhpFilesystemPath $dstRaw $true
                    if (-not [IO.File]::Exists($srcRes)) {
                        Write-PhpDiagnostic 2 ('copy(' + $srcRaw + '): Failed to open stream: No such file or directory')
                        return $false
                    }
                    try {
                        [IO.File]::Copy($srcRes, $dstRes, $true)
                        return $true
                    } catch {
                        Write-PhpDiagnostic 2 ('copy(' + $dstRaw + '): Failed to open stream: ' + $_.Exception.Message)
                        return $false
                    }
                }
                'rename' {
                    Assert-PhpStringBuiltinArity 'rename' $callArgs 2 3
                    $srcRaw = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'rename' 1 'from')
                    $dstRaw = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'rename' 2 'to')
                    if (-not (Test-PhpOpenBasedir $srcRaw 'rename' $true)) { return $false }
                    if (-not (Test-PhpOpenBasedir $dstRaw 'rename' $true)) { return $false }
                    $srcRes = Resolve-PhpFilesystemPath $srcRaw $false
                    $dstRes = Resolve-PhpFilesystemPath $dstRaw $true
                    try {
                        if ([IO.File]::Exists($srcRes)) {
                            if ([IO.File]::Exists($dstRes)) { [IO.File]::Delete($dstRes) }
                            [IO.File]::Move($srcRes, $dstRes)
                            return $true
                        } elseif ([IO.Directory]::Exists($srcRes)) {
                            [IO.Directory]::Move($srcRes, $dstRes)
                            return $true
                        }
                        Write-PhpDiagnostic 2 ('rename(' + $srcRaw + ',' + $dstRaw + '): No such file or directory')
                        return $false
                    } catch {
                        Write-PhpDiagnostic 2 ('rename(' + $srcRaw + ',' + $dstRaw + '): ' + $_.Exception.Message)
                        return $false
                    }
                }
                'touch' {
                    Assert-PhpStringBuiltinArity 'touch' $callArgs 1 3
                    $rawP = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'touch' 1 'filename')
                    if (-not (Test-PhpOpenBasedir $rawP 'touch' $true)) { return $false }
                    $resolved = Resolve-PhpFilesystemPath $rawP $true
                    if (-not [IO.File]::Exists($resolved) -and -not [IO.Directory]::Exists($resolved)) {
                        [IO.File]::WriteAllBytes($resolved, [byte[]]@())
                    }
                    $mtimeDt = if ($callArgs.Count -ge 2 -and $null -ne $callArgs[1]) {
                        [DateTimeOffset]::FromUnixTimeSeconds((ConvertTo-PhpBuiltinInteger $callArgs[1] 'touch' 2 'mtime')).UtcDateTime
                    } else { [DateTime]::UtcNow }
                    $atimeDt = if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) {
                        [DateTimeOffset]::FromUnixTimeSeconds((ConvertTo-PhpBuiltinInteger $callArgs[2] 'touch' 3 'atime')).UtcDateTime
                    } else { $mtimeDt }
                    if ([IO.Directory]::Exists($resolved)) {
                        [IO.Directory]::SetLastWriteTimeUtc($resolved, $mtimeDt)
                        [IO.Directory]::SetLastAccessTimeUtc($resolved, $atimeDt)
                    } else {
                        [IO.File]::SetLastWriteTimeUtc($resolved, $mtimeDt)
                        [IO.File]::SetLastAccessTimeUtc($resolved, $atimeDt)
                    }
                    return $true
                }
                'realpath' {
                    Assert-PhpStringBuiltinArity 'realpath' $callArgs 1 1
                    $rawP = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'realpath' 1 'path')
                    if ($rawP.IndexOf([char]0) -ge 0) { return $false }
                    $canon = Get-PhpCanonicalPath $rawP
                    if (-not (Test-PhpOpenBasedir $rawP 'realpath' $true $canon)) { return $false }
                    if (-not ([IO.File]::Exists($canon) -or [IO.Directory]::Exists($canon))) { return $false }
                    return (To-PhpBytes $canon)
                }
                'sys_get_temp_dir' {
                    Assert-PhpStringBuiltinArity 'sys_get_temp_dir' $callArgs 0 0
                    if ($state.Ini.ContainsKey('sys_temp_dir') -and -not [string]::IsNullOrWhiteSpace([string]$state.Ini['sys_temp_dir'])) {
                        return (To-PhpBytes ([string]$state.Ini['sys_temp_dir']))
                    }
                    $tmpD = [IO.Path]::GetTempPath().TrimEnd([char[]]@('\','/'))
                    return (To-PhpBytes $tmpD)
                }
                'tempnam' {
                    Assert-PhpStringBuiltinArity 'tempnam' $callArgs 2 2
                    $rawDir = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'tempnam' 1 'directory')
                    $prefix = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[1] 'tempnam' 2 'prefix')
                    if ([string]::IsNullOrEmpty($rawDir)) {
                        $rawDir = [IO.Path]::GetTempPath().TrimEnd([char[]]@('\','/'))
                    }
                    if (-not (Test-PhpOpenBasedir $rawDir 'tempnam' $true)) { return $false }
                    $dirCand = Get-PhpCanonicalPath $rawDir
                    if (-not [IO.Directory]::Exists($dirCand)) {
                        $sysTmp = [IO.Path]::GetTempPath().TrimEnd([char[]]@('\','/'))
                        if (-not (Test-PhpOpenBasedir $sysTmp 'tempnam' $true)) { return $false }
                        $dirCand = $sysTmp
                    }
                    $pfx3 = if ($prefix.Length -gt 3) { $prefix.Substring(0, 3) } else { $prefix }
                    $pfx3 = [regex]::Replace($pfx3, '[^A-Za-z0-9_-]', '')
                    for ($ti = 0; $ti -lt 100; $ti++) {
                        $cand = [IO.Path]::Combine($dirCand, $pfx3 + [Guid]::NewGuid().ToString('N').Substring(0, 8) + '.tmp')
                        if (-not [IO.File]::Exists($cand)) {
                            [IO.File]::WriteAllBytes($cand, [byte[]]@())
                            return (To-PhpBytes $cand)
                        }
                    }
                    return $false
                }
                { $_ -in @('disk_free_space','diskfreespace') } {
                    $fnL = ConvertTo-PhpAsciiLower $name
                    Assert-PhpStringBuiltinArity $fnL $callArgs 1 1
                    $rawDir = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] $fnL 1 'directory')
                    if (-not (Test-PhpOpenBasedir $rawDir $fnL $true)) { return $false }
                    $canon = Get-PhpCanonicalPath $rawDir
                    $rootP = [IO.Path]::GetPathRoot($canon)
                    try {
                        return [double]([IO.DriveInfo]::new($rootP)).AvailableFreeSpace
                    } catch {
                        return $false
                    }
                }
                'glob' {
                    Assert-PhpStringBuiltinArity 'glob' $callArgs 1 2
                    $pat = Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[0] 'glob' 1 'pattern')
                    $flags = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'glob' 2 'flags' } else { [long]0 }
                    $hasWild = ($pat.IndexOf('*') -ge 0 -or $pat.IndexOf('?') -ge 0 -or $pat.IndexOf('[') -ge 0)
                    if (-not $hasWild) {
                        if (-not (Test-PhpOpenBasedir $pat 'glob' $false)) { return $false }
                        $res = Resolve-PhpFilesystemPath $pat $false
                        $outArr = New-PhpArray
                        if ([IO.File]::Exists($res) -or [IO.Directory]::Exists($res)) {
                            $item = if (($flags -band 1) -ne 0 -and [IO.Directory]::Exists($res) -and -not ($pat.EndsWith('/') -or $pat.EndsWith('\'))) { $pat + [IO.Path]::DirectorySeparatorChar } else { $pat }
                            Set-PhpArrayItem $outArr $null (To-PhpBytes $item) $true
                        }
                        return $outArr
                    }
                    $lastSep = $pat.LastIndexOfAny([char[]]@('/','\'))
                    $dirPart = if ($lastSep -gt 0) { $pat.Substring(0, $lastSep) } elseif ($lastSep -eq 0) { [string]$pat[0] } else { '.' }
                    $dirPrefix = if ($lastSep -ge 0) { $pat.Substring(0, $lastSep + 1) } else { '' }
                    $filePat = if ($lastSep -ge 0) { $pat.Substring($lastSep + 1) } else { $pat }
                    $dirCanon = Get-PhpCanonicalPath $dirPart
                    if (-not [IO.Directory]::Exists($dirCanon)) { return (New-PhpArray) }
                    $rxStr = '^' + [regex]::Escape($filePat).Replace('\*', '.*').Replace('\?', '.') + '$'
                    $rxOpt = if ([IO.Path]::PathSeparator -ceq ';') { [Text.RegularExpressions.RegexOptions]::IgnoreCase } else { [Text.RegularExpressions.RegexOptions]::None }
                    $mRx = [regex]::new($rxStr, $rxOpt)
                    $matched = [System.Collections.Generic.List[string]]::new()
                    foreach ($entryPath in [IO.Directory]::GetFileSystemEntries($dirCanon)) {
                        $bn = [IO.Path]::GetFileName($entryPath)
                        if ($bn.StartsWith('.') -and -not $filePat.StartsWith('.')) { continue }
                        if ($mRx.IsMatch($bn)) {
                            $retItem = $dirPrefix + $bn
                            if (Test-PhpOpenBasedir $retItem 'glob' $false) {
                                if (($flags -band 1) -ne 0 -and [IO.Directory]::Exists($entryPath)) { $retItem += [IO.Path]::DirectorySeparatorChar }
                                [void]$matched.Add($retItem)
                            }
                        }
                    }
                    if (($flags -band 8) -eq 0) { $matched.Sort([System.StringComparer]::Ordinal) }
                    $outArr = New-PhpArray
                    foreach ($mItem in $matched) { Set-PhpArrayItem $outArr $null (To-PhpBytes $mItem) $true }
                    return $outArr
                }
                'error_log' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 4) {
                        Throw-PhpError 'ArgumentCountError' ('error_log() expects between 1 and 4 arguments, ' + $callArgs.Count + ' given')
                    }
                    $msgBytes = ConvertTo-PhpBuiltinBytes $callArgs[0] 'error_log' 1 'message'
                    $msgType = if ($callArgs.Count -ge 2) { ConvertTo-PhpBuiltinInteger $callArgs[1] 'error_log' 2 'message_type' } else { [long]0 }
                    $dest = if ($callArgs.Count -ge 3 -and $null -ne $callArgs[2]) { Get-PhpHostText (ConvertTo-PhpBuiltinBytes $callArgs[2] 'error_log' 3 'destination') } else { '' }
                    if ($msgType -eq 3) {
                        if (-not (Test-PhpOpenBasedir $dest 'error_log' $true)) {
                            Write-PhpDiagnostic 2 ('error_log(' + $dest + '): Failed to open stream: Operation not permitted')
                            return $false
                        }
                        $resDest = Resolve-PhpFilesystemPath $dest $true
                        try {
                            $fs = [IO.File]::Open($resDest, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
                            try { $bArr = $msgBytes.ToArray(); $fs.Write($bArr, 0, $bArr.Length) } finally { $fs.Dispose() }
                            return $true
                        } catch {
                            Write-PhpDiagnostic 2 ('error_log(' + $dest + '): Failed to open stream: ' + $_.Exception.Message)
                            return $false
                        }
                    }
                    if ($msgType -eq 0) {
                        $errLogTarget = if ($state.Ini.ContainsKey('error_log')) { [string]$state.Ini['error_log'] } else { '' }
                        if ($errLogTarget.Length -gt 0 -and $errLogTarget -cne 'syslog') {
                            if (-not (Test-PhpOpenBasedir $errLogTarget 'error_log' $true)) { return $false }
                            $resDest = Resolve-PhpFilesystemPath $errLogTarget $true
                            $fs = [IO.File]::Open($resDest, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
                            try { $bArr = $msgBytes.ToArray(); $fs.Write($bArr, 0, $bArr.Length) } finally { $fs.Dispose() }
                            return $true
                        }
                        Write-PhpBytesDirect $msgBytes $true
                        return $true
                    }
                    return $true
                }
                'stream_isatty' {
                    Assert-PhpStringBuiltinArity 'stream_isatty' $callArgs 1 1
                    $stream = $callArgs[0]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                    if ($null -eq $stream -or -not ($stream -is [pscustomobject] -and (($stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource) -or ($stream.PSObject.Properties['PhpType'] -and $stream.PhpType -ceq 'resource')))) {
                        Throw-PhpError 'TypeError' ('stream_isatty(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $stream) + ' given')
                    }
                    $resId = if ($stream.PSObject.Properties['ResourceId']) { [long]$stream.ResourceId } else { [long]0 }
                    if ($resId -notin @([long]1,[long]2,[long]3)) { return $false }
                    $capStr = if ($isCli -and ($CliContext.Keys -contains 'CaptureStdio')) { [string]$CliContext['CaptureStdio'] } else { '' }
                    $capTokens = @($capStr -split '\s+' | Where-Object { $_.Length -gt 0 })
                    $stdName = switch ($resId) { 1 {'STDIN'} 2 {'STDOUT'} 3 {'STDERR'} }
                    return (-not ($capTokens -contains $stdName))
                }
                'sapi_windows_vt100_support' {
                    if ($callArgs.Count -lt 1 -or $callArgs.Count -gt 2) {
                        Throw-PhpError 'ArgumentCountError' ('sapi_windows_vt100_support() expects between 1 and 2 arguments, ' + $callArgs.Count + ' given')
                    }
                    $stream = $callArgs[0]; if (Is-PhpRefCell $stream) { $stream = $stream.Value }
                    if ($null -eq $stream -or -not ($stream -is [pscustomobject] -and (($stream.PSObject.Properties['IsPhpResource'] -and [bool]$stream.IsPhpResource) -or ($stream.PSObject.Properties['PhpType'] -and $stream.PhpType -ceq 'resource')))) {
                        Throw-PhpError 'TypeError' ('sapi_windows_vt100_support(): Argument #1 ($stream) must be of type resource, ' + (Get-PhpBuiltinTypeName $stream) + ' given')
                    }
                    $hasEnable = ($callArgs.Count -ge 2 -and $null -ne $callArgs[1])
                    $enableVal = if ($hasEnable) { ConvertTo-PhpBuiltinBoolean $callArgs[1] 'sapi_windows_vt100_support' 2 'enable' } else { $false }
                    $sKind = if ($stream.PSObject.Properties['StreamKind']) { [string]$stream.StreamKind } else { '' }
                    $resId = if ($stream.PSObject.Properties['ResourceId']) { [long]$stream.ResourceId } else { [long]0 }
                    if ($sKind -ceq 'memory' -or $sKind -ceq 'user') {
                        if ($hasEnable) {
                            Write-PhpDiagnostic 2 'sapi_windows_vt100_support(): not able to analyze the specified stream'
                        }
                        return $false
                    }
                    if ($resId -notin @([long]2, [long]3)) { return $false }
                    $capStr = if ($isCli -and ($CliContext.Keys -contains 'CaptureStdio')) { [string]$CliContext['CaptureStdio'] } else { '' }
                    $capTokens = @($capStr -split '\s+' | Where-Object { $_.Length -gt 0 })
                    $stdName = if ($resId -eq 2) { 'STDOUT' } else { 'STDERR' }
                    if ($capTokens -contains $stdName) { return $false }
                    $vtMap = $state['Vt100State']
                    if ($hasEnable) {
                        $vtMap[[int]$resId] = $enableVal
                        return $true
                    }
                    return [bool]$vtMap[[int]$resId]
                }
            }
            if (-not $state.Functions.ContainsKey($name)) {
                if (Test-PhpNativeFunction $name) { return (Invoke-PhpNativeFunction $name $callArgs) }
                if (Test-PhpPolyglotAllFunction $name) { return (Invoke-PhpPolyglotAllFunction $name $callArgs) }
                throw "ALL PHP: Undefined function '$name'"
            }
            $state['DiscardPendingCall'] = $discardForFunc
            return (Invoke-PhpCallable $state.Functions[$name] $callArgs $null '' $null $false $callPolicy)
            } finally {$state.BuiltinCallPolicy=$previousBuiltinPolicy;$state.ActiveBuiltinFrame=$prevBuiltinFrame}
        }
        function Unlock-PhpCloneReadonlyProperties($obj) {
            if ($obj.Class -eq 'stdClass' -or -not $state.Classes.ContainsKey($obj.Class)) { return $null }
            $unlocked = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            foreach ($cls in (Get-PhpClassChain $obj.Class)) {
                foreach ($prop in $cls.Properties) {
                    if ([bool]$prop.Static -or -not [bool]$prop.Readonly) { continue }
                    $k = if ($prop.Visibility -eq 'private') { $prop.Owner + '::' + $prop.Name } else { [string]$prop.Name }
                    [void]$unlocked.Add($k)
                }
            }
            $obj | Add-Member -NotePropertyName CloneReadonlyUnlocked -NotePropertyValue $unlocked -Force
            return $unlocked
        }
        function Invoke-PhpCloneOperation($original, [bool]$hasWith = $false, $withVal = $null, [bool]$isFunctionCall = $false) {
            if (Is-PhpRefCell $original) { $original = $original.Value }
            if ($null -ne $original -and $original.PSObject.Properties['PhpType'] -and $original.PhpType -in @('closure','first_class_callable')) {
                if ($hasWith) {
                    if (Is-PhpRefCell $withVal) { $withVal = $withVal.Value }
                    if (-not (Is-PhpArray $withVal)) {
                        Throw-PhpError 'TypeError' ('clone(): Argument #2 ($withProperties) must be of type array, ' + (Get-PhpStrictUnionActualType $withVal) + ' given')
                    }
                    if ($withVal.Items.Count -gt 0) {
                        $firstWithK = @($withVal.Items.Keys)[0]
                        Throw-PhpError 'Error' ('Cannot create dynamic property Closure::$' + (Get-PhpKeyHostText $firstWithK))
                    }
                }
                if ($original.PhpType -ceq 'closure') {
                    $clonedCaps = if ($null -ne $original.Captures) {
                        $dc = [System.Collections.Generic.Dictionary[string,object]]::new($original.Captures.Comparer)
                        foreach ($ck in $original.Captures.Keys) {
                            $cv = $original.Captures[$ck]
                            $dc[$ck] = if (Is-PhpRefCell $cv) { $cv } else { Copy-PhpValue $cv }
                        }
                        $dc
                    } else { $null }
                    return (Register-PhpTrackedCallable ([pscustomobject]@{
                        PhpType='closure'; Id=(New-PhpObjectId); Definition=$original.Definition
                        DisplayName=$(if ($original.PSObject.Properties['DisplayName']) { $original.DisplayName } else { $null })
                        Captures=$clonedCaps; BoundThis=$original.BoundThis
                        ClassContext=$original.ClassContext; TraitContext=$original.TraitContext
                        CalledClass=$(if ($original.PSObject.Properties['CalledClass']) { $original.CalledClass } else { $null })
                    }))
                }
                $clonedFcc = [pscustomobject]@{
                    PhpType='first_class_callable'; Id=(New-PhpObjectId)
                    Mode=$original.Mode; Name=$original.Name
                }
                foreach ($fpName in @('Class','BoundThis','ScopeClass','CalledClass','MethodDef','UseMagicStatic','UseMagicCall','IsTraitStatic')) {
                    if ($original.PSObject.Properties[$fpName]) {
                        $clonedFcc | Add-Member -NotePropertyName $fpName -NotePropertyValue $original.$fpName -Force
                    }
                }
                return (Register-PhpTrackedCallable $clonedFcc)
            }
            if (-not (Is-PhpObject $original)) {
                Throw-PhpError 'TypeError' ('clone(): Argument #1 ($object) must be of type object, ' + (Get-PhpStrictUnionActualType $original) + ' given') 'ALL PHP: Cannot clone non-object'
            }
            if ($hasWith) {
                if (Is-PhpRefCell $withVal) { $withVal = $withVal.Value }
                if (-not (Is-PhpArray $withVal)) {
                    Throw-PhpError 'TypeError' ('clone(): Argument #2 ($withProperties) must be of type array, ' + (Get-PhpStrictUnionActualType $withVal) + ' given')
                }
            }
            if ($original.PSObject.Properties['EnumCase'] -or $original.Class -in @('Fiber','Generator','Random\Engine\Secure','WeakReference','WeakMapIterator')) {
                Throw-PhpError 'Error' ('Trying to clone an uncloneable object of class ' + $original.Class) 'ALL PHP: Trying to clone an uncloneable object of class enum'
            }
            if ($original.PSObject.Properties['LazyState'] -and $null -ne $original.LazyState) {
                [void](Initialize-PhpLazyObject $original)
            }
            if ($original.PSObject.Properties['LazyState'] -and $null -ne $original.LazyState -and $original.LazyState.Mode -ceq 'proxy' -and [bool]$original.LazyState.Initialized) {
                $clonedReal = Invoke-PhpCloneOperation $original.LazyState.RealInstance $hasWith $withVal $isFunctionCall
                $proxyCopy = [pscustomobject]@{
                    PhpType = 'object'; Id = (New-PhpObjectId); Class = $original.Class
                    Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    UnsetProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    LazyState = [pscustomobject]@{
                        Mode = 'proxy'; Initialized = $true; Initializing = $false
                        Initializer = $null; Options = [long]$original.LazyState.Options
                        LazyProps = $null; RealInstance = $clonedReal
                    }
                }
                if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($proxyCopy) }
                return $proxyCopy
            }
            if ($original.Class -ieq 'WeakMap') {
                $clonedEntries = [System.Collections.Generic.List[object]]::new()
                if ($original.PSObject.Properties['WeakEntries'] -and $null -ne $original.WeakEntries) {
                    foreach ($we in $original.WeakEntries) {
                        $clonedCell = [pscustomobject]@{ PhpType = 'refcell'; Value = (Copy-PhpValue $we.ValueCell.Value) }
                        [void]$clonedEntries.Add([pscustomobject]@{ KeyObj = $we.KeyObj; ValueCell = $clonedCell })
                    }
                }
                $wmCopy = [pscustomobject]@{
                    PhpType = 'object'; Id = (New-PhpObjectId); Class = 'WeakMap'
                    Props = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    PrivateProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    UnsetProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    WeakEntries = $clonedEntries
                }
                if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($wmCopy) }
                [void]$state.ActiveWeakMaps.Add($wmCopy)
                return $wmCopy
            }
            if ($original.Class -ne 'stdClass') {
                if ($original.Class -ieq 'SplFixedArray' -and $state.MemoryLimitBytes -ge 0) {
                    $sfCloneSize = [long]0
                    if ($original.PSObject.Properties['PrivateProps'] -and $null -ne $original.PrivateProps -and $original.PrivateProps.ContainsKey('SplFixedArray::size')) {
                        $sfCloneSize = [long]$original.PrivateProps['SplFixedArray::size']
                    } elseif ($original.Props.ContainsKey('size')) {
                        $sfCloneSize = [long]$original.Props['size']
                    }
                    if ($sfCloneSize -gt 0) { Add-PhpMemoryAllocation ($sfCloneSize * 48) }
                }
                $preHook = Find-OptionalPhpMethod $original.Class '__clone'
                if ($null -ne $preHook) {
                    Assert-PhpVisibility $preHook.Visibility $preHook.Owner 'method' '__clone'
                }
            }
            $registerClonedRefTypedTarget = {
                param($cell, $origStore, $cloneStore, [string]$slotKey)
                if ($cell.PSObject.Properties['TypedTargets'] -and $null -ne $cell.TypedTargets) {
                    foreach ($origTt in @($cell.TypedTargets)) {
                        if ([object]::ReferenceEquals($origTt.Store, $origStore) -and $origTt.Key -ceq $slotKey) {
                            [void]$cell.TypedTargets.Add([pscustomobject]@{
                                Store = $cloneStore; Key = $slotKey
                                Declared = $origTt.Declared; Initialized = [bool]$origTt.Initialized
                            })
                            break
                        }
                    }
                }
            }
            $propRefCtx = $null
            if ($original.Props -is [System.Collections.Specialized.OrderedDictionary]) {
                $props=[System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
            } else {
                $props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
            }
            foreach ($key in $original.Props.Keys) {
                $pv = $original.Props[$key]
                if (Is-PhpRefCell $pv) {
                    if ($null -eq $propRefCtx) { $propRefCtx = New-PhpReferenceContext @($original) }
                    if ((Get-PhpReferenceOwnerCount $propRefCtx $pv) -le 1) {
                        $props[$key] = Copy-PhpValue $pv.Value
                    } else {
                        $props[$key] = $pv
                        & $registerClonedRefTypedTarget $pv $original.Props $props ([string]$key)
                    }
                } else {
                    $props[$key]=Copy-PhpValue $pv
                }
            }
            $privProps=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
            if ($original.PSObject.Properties['PrivateProps'] -and $null -ne $original.PrivateProps) {
                foreach ($key in $original.PrivateProps.Keys) {
                    $ppv = $original.PrivateProps[$key]
                    if (Is-PhpRefCell $ppv) {
                        if ($null -eq $propRefCtx) { $propRefCtx = New-PhpReferenceContext @($original) }
                        if ((Get-PhpReferenceOwnerCount $propRefCtx $ppv) -le 1) {
                            $privProps[$key] = Copy-PhpValue $ppv.Value
                        } else {
                            $privProps[$key] = $ppv
                            & $registerClonedRefTypedTarget $ppv $original.PrivateProps $privProps ([string]$key)
                        }
                    } else {
                        $privProps[$key]=Copy-PhpValue $ppv
                    }
                }
            }
            $clonedUnset = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            if ($original.PSObject.Properties['UnsetProps'] -and $null -ne $original.UnsetProps) {
                foreach ($uk in $original.UnsetProps) { [void]$clonedUnset.Add($uk) }
            }
            $copy=[pscustomobject]@{
                PhpType='object'; Id=(New-PhpObjectId); Class=$original.Class; Props=$props; PrivateProps=$privProps; UnsetProps=$clonedUnset
            }
            if ($original.PSObject.Properties['UriData']) {
                $copy | Add-Member -NotePropertyName UriData -NotePropertyValue $original.UriData -Force
            }
            if ($original.PSObject.Properties['DtOffset']) {
                $copy | Add-Member -NotePropertyName DtOffset -NotePropertyValue $original.DtOffset -Force
            }
            if ($original.PSObject.Properties['ArrayData']) {
                $clonedArrData = if ($null -ne $original.ArrayData) { Copy-PhpValue $original.ArrayData } else { $null }
                $copy.PSObject.Properties.Add([System.Management.Automation.PSNoteProperty]::new('ArrayData', $clonedArrData))
                if ($original.PSObject.Properties['ArrayKeys']) {
                    $clonedKeys = if ($null -ne $clonedArrData -and $null -ne $clonedArrData.Items) { @($clonedArrData.Items.Keys) } else { @() }
                    $copy.PSObject.Properties.Add([System.Management.Automation.PSNoteProperty]::new('ArrayKeys', $clonedKeys))
                }
                if ($original.PSObject.Properties['ArrayCursor']) {
                    $copy.PSObject.Properties.Add([System.Management.Automation.PSNoteProperty]::new('ArrayCursor', [int]$original.ArrayCursor))
                }
            }
            if ($original.PSObject.Properties['AoFlags']) {
                $copy.PSObject.Properties.Add([System.Management.Automation.PSNoteProperty]::new('AoFlags', [long]$original.AoFlags))
            }
            if ($original.PSObject.Properties['IteratorClass']) {
                $copy.PSObject.Properties.Add([System.Management.Automation.PSNoteProperty]::new('IteratorClass', [string]$original.IteratorClass))
            }
            if ($original.PSObject.Properties['StorageEntries'] -and $null -ne $original.StorageEntries) {
                $clonedStorage = [System.Collections.Generic.List[object]]::new()
                foreach ($se in $original.StorageEntries) {
                    [void]$clonedStorage.Add([pscustomobject]@{ Obj = $se.Obj; Info = (Copy-PhpValue $se.Info) })
                }
                $copy.PSObject.Properties.Add([System.Management.Automation.PSNoteProperty]::new('StorageEntries', $clonedStorage))
                if ($original.PSObject.Properties['StorageCursor']) {
                    $copy.PSObject.Properties.Add([System.Management.Automation.PSNoteProperty]::new('StorageCursor', [int]$original.StorageCursor))
                }
            }
            if ($original.PSObject.Properties['InnerIterator']) {
                $copy.PSObject.Properties.Add([System.Management.Automation.PSNoteProperty]::new('InnerIterator', $original.InnerIterator))
            }
            if ($original.PSObject.Properties['HashContextState']) {
                $hcState = $original.HashContextState
                if ($null -eq $hcState -or $hcState.IsFinalized) {
                    Throw-PhpError 'Error' 'Cannot clone a finalized HashContext'
                }
                $copy.PSObject.Properties.Add([System.Management.Automation.PSNoteProperty]::new('HashContextState', $hcState.Clone()))
            }
            if ($original.PSObject.Properties['RandomEngineState'] -and $null -ne $original.RandomEngineState) {
                $copy.PSObject.Properties.Add([System.Management.Automation.PSNoteProperty]::new('RandomEngineState', $original.RandomEngineState.CloneEngine()))
            }
            if (-not $state.ParsingInternalPrelude) { [void]$state.TrackedObjects.Add($copy) }
            $cloneRoot = $state.ReferenceTemporaryRoots.Count
            [void]$state.ReferenceTemporaryRoots.Add($copy)
            try {
                if ($original.Class -ne 'stdClass') {
                    $hook = Find-OptionalPhpMethod $original.Class '__clone'
                    if ($null -ne $hook) {
                        [void](Unlock-PhpCloneReadonlyProperties $copy)
                        try {
                            [void](Invoke-PhpMethod $copy '__clone' @())
                        } finally {
                            $copy | Add-Member -NotePropertyName CloneReadonlyUnlocked -NotePropertyValue $null -Force
                        }
                    }
                }
                if ($hasWith -and (Is-PhpArray $withVal) -and $withVal.Items.Count -gt 0) {
                    $refCtx = $null
                    [void](Unlock-PhpCloneReadonlyProperties $copy)
                    try {
                        foreach ($wKey in @($withVal.Items.Keys)) {
                            $rawEntryVal = $withVal.Items[$wKey]
                            if (Is-PhpRefCell $rawEntryVal) {
                                if ($null -eq $refCtx) { $refCtx = New-PhpReferenceContext @($withVal) }
                                if ((Get-PhpReferenceOwnerCount $refCtx $rawEntryVal) -gt 1) {
                                    Throw-PhpError 'Error' 'Cannot assign by reference when cloning with updated properties'
                                }
                                $rawEntryVal = $rawEntryVal.Value
                            }
                            $propNameStr = if ($wKey.IsInteger) {
                                $wKey.IntegerValue.ToString([Globalization.CultureInfo]::InvariantCulture)
                            } else {
                                Get-PhpHostText $wKey.BytesValue
                            }
                            if ($propNameStr.Length -eq 0 -or $propNameStr[0] -ceq [char]0) {
                                Throw-PhpError 'Error' 'Cannot access property starting with "\0"'
                            }
                            $propTarget = [pscustomobject]@{
                                Kind = 'property'
                                Base = [pscustomobject]@{ Kind = 'literal'; Value = $copy }
                                Name = $propNameStr
                                NullSafe = $false
                            }
                            Set-LValue $propTarget $rawEntryVal '='
                        }
                    } finally {
                        $copy | Add-Member -NotePropertyName CloneReadonlyUnlocked -NotePropertyValue $null -Force
                    }
                }
            } finally {
                Remove-PhpReferenceTemporaryRoots $cloneRoot
            }
            if ($null -ne (Find-OptionalPhpMethod $copy.Class '__destruct')) {
                $copy | Add-Member -NotePropertyName Destructed -NotePropertyValue $false -Force
                [void]$state.LiveObjects.Add($copy)
            }
            return $copy
        }
        function Invoke-PhpPipeOperator($lhsVal, $rhsVal, [bool]$discardResult = $false, [bool]$referenceContext = $false, [string]$nonRefNotice = 'Only variables should be assigned by reference', [bool]$deferNonRefNotice = $false) {
            $callee = Assert-PhpValueCallable $rhsVal
            $def = Get-PhpValueCallableDefinition $callee
            if ($null -ne $def -and $def.Params.Count -ge 1) {
                $firstParam = $def.Params[0]
                if ([bool]$firstParam.ByRef) {
                    $dispName = Get-PhpTypedDisplayName $def
                    Throw-PhpError 'Error' ($dispName + '(): Argument #1 ($' + $firstParam.Name + ') could not be passed by reference')
                }
            } elseif ($callee -is [string] -or ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and $callee.PhpType -ceq 'first_class_callable' -and $callee.Mode -ceq 'function')) {
                $fnStr = if ($callee -is [string]) { $callee } else { [string]$callee.Name }
                $fnLower = ConvertTo-PhpAsciiLower $fnStr
                if ($fnLower -in @('array_push','array_pop','array_shift','array_unshift','sort','rsort','asort','arsort','ksort','krsort','usort','uasort','uksort','array_splice','next','prev','reset','end','array_walk','array_walk_recursive','settype')) {
                    Throw-PhpError 'Error' ($fnStr + '(): Argument #1 ($array) could not be passed by reference')
                }
            }
            $prevPending = [bool]$state['DiscardPendingCall']
            $state['DiscardPendingCall'] = $discardResult
            try {
                if ($referenceContext) {
                    $refPolicy = Get-PhpDirectCallPolicy
                    if ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and $callee.PhpType -ceq 'closure') {
                        return (Invoke-PhpCallable $callee.Definition @($lhsVal) $callee.BoundThis '' $callee $true $refPolicy $nonRefNotice $deferNonRefNotice)
                    }
                    if ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and $callee.PhpType -ceq 'first_class_callable') {
                        $savedPipeScope = $state.ClassContext
                        $savedPipeCalled = $state['CalledClass']
                        $hasPipeScope = ($callee.PSObject.Properties['ScopeClass'] -and -not [string]::IsNullOrEmpty([string]$callee.ScopeClass))
                        if ($hasPipeScope) {
                            $state.ClassContext = [string]$callee.ScopeClass
                            if ($callee.PSObject.Properties['CalledClass'] -and -not [string]::IsNullOrEmpty([string]$callee.CalledClass)) {
                                $state['CalledClass'] = [string]$callee.CalledClass
                            }
                        }
                        try {
                            if ($null -ne $def) {
                                $recv = if ($callee.Mode -ceq 'method') { $callee.BoundThis } else { $null }
                                $fccOwner = if ($callee.Mode -ceq 'function') { '' } else { [string]$def.Owner }
                                $fccCalled = if ($callee.PSObject.Properties['CalledClass']) { [string]$callee.CalledClass } else { $fccOwner }
                                return (Invoke-PhpCallable $def @($lhsVal) $recv $fccOwner $null $true $refPolicy $nonRefNotice $deferNonRefNotice $fccCalled)
                            }
                        } finally {
                            if ($hasPipeScope) {
                                $state.ClassContext = $savedPipeScope
                                $state['CalledClass'] = $savedPipeCalled
                            }
                        }
                    }
                    if ($callee -is [string] -and $state.Functions.ContainsKey($callee)) {
                        return (Invoke-PhpCallable $state.Functions[$callee] @($lhsVal) $null '' $null $true $refPolicy $nonRefNotice $deferNonRefNotice)
                    }
                    $pipeVal = Invoke-PhpValueCallable $callee @($lhsVal)
                    if (-not $deferNonRefNotice) {
                        Write-PhpDiagnostic 8 $nonRefNotice
                    }
                    return [pscustomobject]@{
                        PhpType='refcell'; Value=(Copy-PhpValue $pipeVal)
                        PendingNonRefNotice=$(if ($deferNonRefNotice) { $nonRefNotice } else { '' })
                    }
                }
                return (Invoke-PhpValueCallable $callee @($lhsVal))
            } finally {
                $state['DiscardPendingCall'] = $prevPending
            }
        }
        function Invoke-PhpMethod($object, [string]$name, $callArgs, $callPolicy=$null) {
            $discardMethod = [bool]$state['DiscardPendingCall']
            $state['DiscardPendingCall'] = $false
            if($null-eq$callPolicy){$callPolicy=Get-PhpDirectCallPolicy}
            if (-not (Is-PhpObject $object)) {
                $nonObjMsgType = if ($object -is [bool]) { if ($object) { 'true' } else { 'false' } } else { Get-PhpBuiltinTypeName $object }
                Throw-PhpError 'Error' ('Call to a member function ' + $name + '() on ' + $nonObjMsgType) 'ALL PHP: Method call requires object'
            }
            if ($object.Class -eq 'stdClass') {
                Throw-PhpError 'Error' ('Call to undefined method stdClass::' + $name + '()') 'ALL PHP: stdClass does not define methods'
            }
            $method=Find-OptionalPhpMethodForScope $object.Class $name
            $useMagicCall = $false
            if ($null -eq $method) {
                $useMagicCall = (-not (Test-PhpNameEqual $name '__call'))
            } elseif (-not (Test-PhpVisibilityAllowed $method.Visibility $method.Owner 'method' $method.Name)) {
                if (-not (Test-PhpNameEqual $name '__call') -and $null -ne (Find-OptionalPhpMethod $object.Class '__call')) {
                    $useMagicCall = $true
                } else {
                    Assert-PhpVisibility $method.Visibility $method.Owner 'method' $method.Name
                }
            }
            if ($useMagicCall) {
                $magic = Find-OptionalPhpMethod $object.Class '__call'
                if ($null -eq $magic) {
                    $rawAny = Find-OptionalPhpMethod $object.Class $name
                    if ($null -ne $rawAny -and -not (Test-PhpVisibilityAllowed $rawAny.Visibility $rawAny.Owner 'method' $rawAny.Name)) {
                        Assert-PhpVisibility $rawAny.Visibility $rawAny.Owner 'method' $rawAny.Name
                    }
                    if ($state.PreludeLoaded -and (Test-PhpInstanceOf $object.Class 'IteratorIterator') -and $object.PSObject.Properties['InnerIterator'] -and $null -ne $object.InnerIterator) {
                        $innerCur = $object
                        $guardIt = 0
                        while ($guardIt -lt 64 -and $null -ne $innerCur -and (Is-PhpObject $innerCur) -and (Test-PhpInstanceOf $innerCur.Class 'IteratorIterator') -and $innerCur.PSObject.Properties['InnerIterator'] -and $null -ne $innerCur.InnerIterator) {
                            $innerCur = $innerCur.InnerIterator
                            $guardIt++
                            if (-not (Is-PhpObject $innerCur)) { break }
                            if ($null -ne (Find-OptionalPhpMethodForScope $innerCur.Class $name) -or (-not (Test-PhpNameEqual $name '__call') -and $null -ne (Find-OptionalPhpMethod $innerCur.Class '__call'))) {
                                $state['DiscardPendingCall'] = $discardMethod
                                return (Invoke-PhpMethod $innerCur $name $callArgs $callPolicy)
                            }
                        }
                    }
                    Throw-PhpError 'Error' ('Call to undefined method ' + (Format-PhpClassDisplayName $object.Class) + '::' + $name + '()') "ALL PHP: Undefined method '$name'"
                }
                $collected = New-PhpArray
                foreach ($a in @($callArgs)) {
                    if ($null -ne $a -and $a.PSObject.Properties['PhpType'] -and $a.PhpType -ceq 'named_argument') {
                        Set-PhpArrayItem $collected $a.Name $a.Value $false
                    } else {
                        Set-PhpArrayItem $collected $null $a $true
                    }
                }
                $state['DiscardPendingCall'] = $discardMethod
                $magicLabel = 'method ' + (Format-PhpClassDisplayName $object.Class) + '::' + $name + '()'
                return (Invoke-PhpCallable $magic @((To-PhpBytes $name), $collected) $object $magic.Owner $null $false $callPolicy 'Only variables should be assigned by reference' $false $object.Class $magicLabel)
            }
            $state['DiscardPendingCall'] = $discardMethod
            $directMagicLabel = ''
            if (Test-PhpNameEqual $name '__call') {
                $mOrig = [string]$state['DiscardMagicMethodName']
                $state['DiscardMagicMethodName'] = ''
                if ($mOrig.Length -gt 0) {
                    $directMagicLabel = 'method ' + (Format-PhpClassDisplayName $object.Class) + '::' + $mOrig + '()'
                }
            }
            if ($method.Static) {
                $prevStaticRecv = if ($state.ContainsKey('StaticCallReceiver')) { $state['StaticCallReceiver'] } else { $null }
                $state['StaticCallReceiver'] = $object
                try {
                    return (Invoke-PhpCallable $method $callArgs $null $method.Owner $null $false $callPolicy 'Only variables should be assigned by reference' $false $object.Class $directMagicLabel)
                } finally {
                    $state['StaticCallReceiver'] = $prevStaticRecv
                }
            }
            return (Invoke-PhpCallable $method $callArgs $object $method.Owner $null $false $callPolicy 'Only variables should be assigned by reference' $false $object.Class $directMagicLabel)
        }
        function Invoke-PhpStaticMethod([string]$className, [string]$methodName, $callArgs, $callPolicy=$null, [string]$calledClassOverride='') {
            $discardStatic = [bool]$state['DiscardPendingCall']
            $state['DiscardPendingCall'] = $false
            if($null-eq$callPolicy){$callPolicy=Get-PhpDirectCallPolicy}
            $className=Resolve-PhpClass $className
            if ($state.Classes.ContainsKey($className)) { $className = [string]$state.Classes[$className].Name }
            $effectiveStaticCalled = if ($calledClassOverride.Length -gt 0) { $calledClassOverride } else { $className }
            $method=Find-OptionalPhpMethod $className $methodName
            $useMagicStatic = $false
            if ($null -eq $method) {
                if (Test-PhpNameEqual $methodName '__construct') {
                    Throw-PhpError 'Error' 'Cannot call constructor'
                }
                $useMagicStatic = (-not (Test-PhpNameEqual $methodName '__callStatic'))
            } elseif (-not (Test-PhpVisibilityAllowed $method.Visibility $method.Owner 'method' $method.Name)) {
                if ($method.Name -ieq '__construct') {
                    if ($method.Visibility -ceq 'private') {
                        Throw-PhpError 'Error' ('Cannot call private ' + (Format-PhpClassDisplayName $method.Owner) + '::__construct()') 'ALL PHP: Cannot access private member'
                    }
                    $scope = if ([string]::IsNullOrEmpty([string]$state.ClassContext)) { 'global scope' } else { 'scope ' + (Format-PhpClassDisplayName $state.ClassContext) }
                    Throw-PhpError 'Error' ('Call to ' + $method.Visibility + ' ' + (Format-PhpClassDisplayName $className) + '::__construct() from ' + $scope) ('ALL PHP: Cannot access ' + $method.Visibility + ' member')
                }
                if (-not (Test-PhpNameEqual $methodName '__callStatic')) {
                    $hasInstCall = $false
                    if ($state.Vars.ContainsKey('this')) {
                        $curThisObj = Get-PhpVariableValue 'this'
                        if ((Is-PhpObject $curThisObj) -and (Test-PhpInstanceOf $curThisObj.Class $className) -and $null -ne (Find-OptionalPhpMethod $curThisObj.Class '__call')) {
                            $hasInstCall = $true
                        }
                    }
                    if ($hasInstCall -or $null -ne (Find-OptionalPhpMethod $className '__callStatic')) {
                        $useMagicStatic = $true
                    } else {
                        Assert-PhpVisibility $method.Visibility $method.Owner 'method' $method.Name
                    }
                } else {
                    Assert-PhpVisibility $method.Visibility $method.Owner 'method' $method.Name
                }
            }
            if ($useMagicStatic) {
                if ($state.Vars.ContainsKey('this')) {
                    $curThisObj = Get-PhpVariableValue 'this'
                    if ((Is-PhpObject $curThisObj) -and (Test-PhpInstanceOf $curThisObj.Class $className)) {
                        $instCall = Find-OptionalPhpMethod $curThisObj.Class '__call'
                        if ($null -ne $instCall) {
                            $collected = New-PhpArray
                            foreach ($a in @($callArgs)) {
                                if ($null -ne $a -and $a.PSObject.Properties['PhpType'] -and $a.PhpType -ceq 'named_argument') {
                                    Set-PhpArrayItem $collected $a.Name $a.Value $false
                                } else {
                                    Set-PhpArrayItem $collected $null $a $true
                                }
                            }
                            $state['DiscardPendingCall'] = $discardStatic
                            $magicInstLabel = 'method ' + (Format-PhpClassDisplayName $className) + '::' + $methodName + '()'
                            return (Invoke-PhpCallable $instCall @((To-PhpBytes $methodName), $collected) $curThisObj $instCall.Owner $null $false $callPolicy 'Only variables should be assigned by reference' $false $effectiveStaticCalled $magicInstLabel)
                        }
                    }
                }
                $magic = Find-OptionalPhpMethod $className '__callStatic'
                if ($null -eq $magic) {
                    Throw-PhpError 'Error' ('Call to undefined method ' + (Format-PhpClassDisplayName $className) + '::' + $methodName + '()') "ALL PHP: Undefined method '$methodName'"
                }
                $collected = New-PhpArray
                foreach ($a in @($callArgs)) {
                    if ($null -ne $a -and $a.PSObject.Properties['PhpType'] -and $a.PhpType -ceq 'named_argument') {
                        Set-PhpArrayItem $collected $a.Name $a.Value $false
                    } else {
                        Set-PhpArrayItem $collected $null $a $true
                    }
                }
                $state['DiscardPendingCall'] = $discardStatic
                $magicStaticLabel = 'method ' + (Format-PhpClassDisplayName $className) + '::' + $methodName + '()'
                return (Invoke-PhpCallable $magic @((To-PhpBytes $methodName), $collected) $null $magic.Owner $null $false $callPolicy 'Only variables should be assigned by reference' $false $effectiveStaticCalled $magicStaticLabel)
            }
            if ([bool]$method.Abstract) {
                Throw-PhpError 'Error' ('Cannot call abstract method ' + (Format-PhpClassDisplayName $method.Owner) + '::' + $method.Name + '()') 'ALL PHP: Cannot invoke an abstract method'
            }
            $state['DiscardPendingCall'] = $discardStatic
            $directStaticMagicLabel = ''
            if (Test-PhpNameEqual $methodName '__callStatic') {
                $msOrig = [string]$state['DiscardMagicMethodName']
                $state['DiscardMagicMethodName'] = ''
                if ($msOrig.Length -gt 0) {
                    $directStaticMagicLabel = 'method ' + (Format-PhpClassDisplayName $className) + '::' + $msOrig + '()'
                }
            }
            if ($method.Static) {
                $prevStaticRecv = if ($state.ContainsKey('StaticCallReceiver')) { $state['StaticCallReceiver'] } else { $null }
                $state['StaticCallReceiver'] = $null
                try {
                    return (Invoke-PhpCallable $method $callArgs $null $method.Owner $null $false $callPolicy 'Only variables should be assigned by reference' $false $effectiveStaticCalled $directStaticMagicLabel)
                } finally {
                    $state['StaticCallReceiver'] = $prevStaticRecv
                }
            }
            if ($state.Vars.ContainsKey('this')) {
                $object=Get-PhpVariableValue 'this'
                if ((Is-PhpObject $object) -and (Test-PhpInstanceOf $object.Class $method.Owner)) {
                    return (Invoke-PhpCallable $method $callArgs $object $method.Owner $null $false $callPolicy 'Only variables should be assigned by reference' $false ([string]$object.Class))
                }
            }
            Throw-PhpError 'Error' ('Non-static method ' + (Format-PhpClassDisplayName $method.Owner) + '::' + $method.Name + '() cannot be called statically') 'ALL PHP: Non-static method cannot be called statically'
        }
        function ConvertTo-PhpWeakEnumArgument($value,$enum,[string]$method) {
            if(Is-PhpRefCell $value) { $value=$value.Value }
            $function=$enum.Name+'::'+$method
            $stringBacked=Test-PhpNameEqual $enum.BackingType 'string'
            if((Get-PhpDirectCallPolicy).ArgumentStrict){
                if($stringBacked-and(Is-PhpStringValue $value)){return (To-PhpBytes $value)}
                if(-not$stringBacked-and$value-is[long]){return $value}
                $expected=if($stringBacked){'string'}else{'int'}
                Throw-PhpError 'TypeError' ($function+'(): Argument #1 ($value) must be of type '+$expected+', '+(Get-PhpStrictUnionActualType $value)+' given')
            }
            if(Is-PhpStringValue $value) {
                if($stringBacked) { return (To-PhpBytes $value) }
                return (ConvertTo-PhpBuiltinInteger $value $function 1 'value')
            }
            if($value-is[long]) {
                if($stringBacked) { return (To-PhpBytes $value) }
                return $value
            }
            if($null-eq$value) {
                Write-PhpDiagnostic 8192 ($function+'(): Passing null to parameter #1 ($value) of type string|int is deprecated')
                if($stringBacked) { return (To-PhpBytes ([long]0)) }
                return [long]0
            }
            if($value-is[bool]) {
                $integer=if($value){[long]1}else{[long]0}
                if($stringBacked) { return (To-PhpBytes $integer) }
                return $integer
            }
            if($value-is[double]) {
                if(-not$stringBacked) { return (ConvertTo-PhpBuiltinInteger $value $function 1 'value') }
                if(-not[double]::IsNaN($value)-and-not[double]::IsInfinity($value)-and
                    $value-ge-9223372036854775808.0-and$value-lt9223372036854775808.0) {
                    return (To-PhpBytes (ConvertTo-PhpBuiltinInteger $value $function 1 'value'))
                }
                if([double]::IsNaN($value)) { Write-PhpDiagnostic 2 'unexpected NAN value was coerced to string' }
                return (To-PhpBytes $value)
            }
            if($stringBacked-and(Is-PhpObject $value)-and
                $null-ne(Find-OptionalPhpMethod $value.Class '__toString')) { return (To-PhpBytes $value) }
            $expected=if($stringBacked){'string|int'}else{'int'}
            Throw-PhpError 'TypeError' ($function+'(): Argument #1 ($value) must be of type '+$expected+', '+(Get-PhpBuiltinTypeName $value)+' given')
        }
        function Get-PhpEnumBadStringBytes($value) {
            $bytes=To-PhpBytes $value
            $offset=[long]0;$chunk=[byte[]]::new(65536)
            while($offset-lt$bytes.LongLength) {
                $count=[int][Math]::Min([long]$chunk.Length,$bytes.LongLength-$offset)
                $bytes.CopyTo($offset,$chunk,0,$count)
                for($i=0;$i-lt$count;$i++) { if($chunk[$i]-eq0) { return $bytes.Slice(0,$offset+$i) } }
                $offset+=$count
            }
            return $bytes
        }
        function Ensure-PhpEnumCaseId($caseObj) {
            if ($null -ne $caseObj -and $caseObj.PSObject.Properties['Id'] -and [long]$caseObj.Id -eq 0) {
                $caseObj.Id = New-PhpObjectId
            }
        }
        function Evaluate-PhpLazyConstantEntry($entry, [string]$constName, [string]$refLabel = '') {
            if ($null -eq $entry) { return $null }
            $parentConst = if ($state.ContainsKey('ActiveConstEntry')) { $state['ActiveConstEntry'] } else { $null }
            if ($null -ne $parentConst -and -not [string]::IsNullOrEmpty($refLabel)) {
                $parentConst | Add-Member -NotePropertyName ActiveChildRef -NotePropertyValue $refLabel -Force
            }
            if (-not $entry.PSObject.Properties['Expr']) {
                $cOwned = ConvertTo-PhpOwnedValue $entry.Value
                if ((Is-PhpObject $cOwned) -and $cOwned.PSObject.Properties['EnumCase']) { Ensure-PhpEnumCaseId $cOwned }
                return $cOwned
            }
            if ($entry.PSObject.Properties['Evaluated'] -and [bool]$entry.Evaluated) {
                $cOwned = ConvertTo-PhpOwnedValue $entry.Value
                if ((Is-PhpObject $cOwned) -and $cOwned.PSObject.Properties['EnumCase']) { Ensure-PhpEnumCaseId $cOwned }
                return $cOwned
            }
            $curAlDepth = if ($state.ContainsKey('AutoloadInProgress') -and $null -ne $state.AutoloadInProgress) { [int]$state.AutoloadInProgress.Count } else { 0 }
            $prevEvalFlag = ($entry.PSObject.Properties['Evaluating'] -and [bool]$entry.Evaluating)
            $prevEvalAlDepth = if ($entry.PSObject.Properties['EvaluatingAutoloadDepth']) { [int]$entry.EvaluatingAutoloadDepth } else { 0 }
            if ($prevEvalFlag) {
                if ($curAlDepth -le $prevEvalAlDepth) {
                    $selfRefName = if ($entry.PSObject.Properties['ActiveChildRef'] -and -not [string]::IsNullOrEmpty([string]$entry.ActiveChildRef)) {
                        [string]$entry.ActiveChildRef
                    } elseif (-not [string]::IsNullOrEmpty($refLabel)) {
                        $refLabel
                    } else {
                        (Format-PhpClassDisplayName ([string]$entry.Owner)) + '::' + $constName
                    }
                    Throw-PhpError 'Error' ('Cannot declare self-referencing constant ' + $selfRefName)
                }
            }
            $prevActiveChildRef = if ($entry.PSObject.Properties['ActiveChildRef']) { $entry.ActiveChildRef } else { $null }
            $entry.Evaluating = $true
            $entry | Add-Member -NotePropertyName EvaluatingAutoloadDepth -NotePropertyValue $curAlDepth -Force
            $prevConstEntry = $parentConst
            $state['ActiveConstEntry'] = $entry
            $prevCtx = $state.ClassContext
            $prevConstExpr = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
            $pushConstFrame = (-not $prevConstExpr -and $null -ne $entry.Expr -and $entry.Expr.PSObject.Properties['Kind'] -and $entry.Expr.Kind -cne 'class_name')
            if ($pushConstFrame) {
                $constFrame = [pscustomobject]@{
                    Name='[constant expression]'; Line=$state.Line; SourcePath=$state.ScriptName; Args=@()
                    IsInternalCallback=$false
                }
                [void]$state.CallStack.Add($constFrame)
            }
            $prevConstLine = $state.Line
            $prevConstScript = $state.ScriptName
            if ($entry.PSObject.Properties['Line'] -and $null -ne $entry.Line -and [long]$entry.Line -gt 0) {
                $state.Line = [long]$entry.Line
            }
            $ownerDef = if ($state.Classes.ContainsKey($entry.Owner)) { $state.Classes[$entry.Owner] } elseif ($state.Interfaces.ContainsKey($entry.Owner)) { $state.Interfaces[$entry.Owner] } elseif ($state.Traits.ContainsKey($entry.Owner)) { $state.Traits[$entry.Owner] } else { $null }
            if ($null -ne $ownerDef -and $ownerDef.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$ownerDef.SourcePath)) {
                $state.ScriptName = [string]$ownerDef.SourcePath
            }
            $state.ClassContext = [string]$entry.Owner
            $state['InConstExpr'] = $true
            try {
                $rawVal = Invoke-PhpExpr $entry.Expr
                if ($entry.PSObject.Properties['TypeName'] -and -not [string]::IsNullOrEmpty([string]$entry.TypeName)) {
                    $ccErrCtx = [pscustomobject]@{
                        Role='class_const'
                        Display=((Format-PhpClassDisplayName $entry.Owner) + '::' + $constName)
                        Definition=$null
                        Policy=$null
                    }
                    $rawVal = Convert-PhpTypedValue $rawVal ([string]$entry.TypeName) ('class constant ' + $entry.Owner + '::' + $constName) $true $ccErrCtx
                }
                $entry.Value = Copy-PhpValue $rawVal
                $entry.Evaluated = $true
                $cOwned = ConvertTo-PhpOwnedValue $entry.Value
                if ((Is-PhpObject $cOwned) -and $cOwned.PSObject.Properties['EnumCase']) { Ensure-PhpEnumCaseId $cOwned }
                return $cOwned
            } finally {
                $entry.Evaluating = $prevEvalFlag
                $entry | Add-Member -NotePropertyName EvaluatingAutoloadDepth -NotePropertyValue $prevEvalAlDepth -Force
                $entry | Add-Member -NotePropertyName ActiveChildRef -NotePropertyValue $prevActiveChildRef -Force
                $state['ActiveConstEntry'] = $prevConstEntry
                if ($pushConstFrame -and $state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                $state.ScriptName = $prevConstScript
                $state.Line = $prevConstLine
                $state.ClassContext = $prevCtx
                $state['InConstExpr'] = $prevConstExpr
            }
        }
        function Ensure-PhpEnumCasesInitialized($enumCls) {
            if ($null -eq $enumCls -or -not ($enumCls.PSObject.Properties['Enum'] -and [bool]$enumCls.Enum)) { return }
            if ($enumCls.PSObject.Properties['EnumCasesInitialized'] -and [bool]$enumCls.EnumCasesInitialized) { return }
            if ($null -eq $enumCls.BackingType) {
                $enumCls | Add-Member -NotePropertyName EnumCasesInitialized -NotePropertyValue $true -Force
                return
            }
            if ($enumCls.PSObject.Properties['EnumCasesUpdating'] -and [bool]$enumCls.EnumCasesUpdating) { return }
            $enumCls | Add-Member -NotePropertyName EnumCasesUpdating -NotePropertyValue $true -Force
            $prevCtx = $state.ClassContext
            $prevConstExpr = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
            $constFrame = [pscustomobject]@{
                Name='[constant expression]'; Line=$state.Line; SourcePath=$state.ScriptName; Args=@()
                IsInternalCallback=$false
            }
            [void]$state.CallStack.Add($constFrame)
            $state.ClassContext = [string]$enumCls.Name
            $state['InConstExpr'] = $true
            try {
                $usedValues = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::Ordinal)
                $resolvedPairs = [System.Collections.Generic.List[object]]::new()
                foreach ($caseObj in @($enumCls.EnumCases)) {
                    $cExpr = if ($caseObj.PSObject.Properties['EnumValueExpr']) { $caseObj.EnumValueExpr } else { $null }
                    if ($null -eq $cExpr) { continue }
                    $backedValue = ConvertTo-PhpOwnedValue (Invoke-PhpExpr $cExpr)
                    if ($enumCls.BackingType -ceq 'string' -and -not (Is-PhpStringValue $backedValue)) {
                        Throw-PhpError 'TypeError' ('Enum case type ' + (Get-PhpBuiltinTypeName $backedValue) + ' does not match enum backing type string') 'ALL PHP: Backed enum string case expects a string'
                    }
                    if ($enumCls.BackingType -ceq 'int' -and $backedValue -isnot [long]) {
                        Throw-PhpError 'TypeError' ('Enum case type ' + (Get-PhpBuiltinTypeName $backedValue) + ' does not match enum backing type int') 'ALL PHP: Backed enum int case expects an integer'
                    }
                    $dupKey = if ($enumCls.BackingType -ceq 'string') {
                        'S:' + [Convert]::ToBase64String((To-PhpBytes $backedValue).ToArray())
                    } else {
                        'I:' + $backedValue.ToString([Globalization.CultureInfo]::InvariantCulture)
                    }
                    if ($usedValues.ContainsKey($dupKey)) {
                        Throw-PhpError 'Error' ('Duplicate value in enum ' + (Format-PhpClassDisplayName $enumCls.Name) + ' for cases ' + $usedValues[$dupKey] + ' and ' + $caseObj.EnumCase) 'ALL PHP: Duplicate backed enum case value'
                    }
                    $usedValues[$dupKey] = [string]$caseObj.EnumCase
                    [void]$resolvedPairs.Add([pscustomobject]@{ CaseObj=$caseObj; Val=$backedValue })
                }
                foreach ($rp in $resolvedPairs) {
                    $rp.CaseObj.Props['value'] = $rp.Val
                }
                $enumCls | Add-Member -NotePropertyName EnumCasesInitialized -NotePropertyValue $true -Force
            } finally {
                $enumCls | Add-Member -NotePropertyName EnumCasesUpdating -NotePropertyValue $false -Force
                if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                $state.ClassContext = $prevCtx
                $state['InConstExpr'] = $prevConstExpr
            }
        }
