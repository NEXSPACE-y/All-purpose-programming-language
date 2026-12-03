        function Test-PhpImplements([string]$className, [string]$interfaceName) {
            foreach ($cls in (Get-PhpClassChain $className)) {
                foreach ($name in $cls.Interfaces) {
                    foreach ($iface in (Get-PhpInterfaceChain $name)) {
                        if ((Test-PhpNameEqual $iface.Name $interfaceName)) { return $true }
                    }
                }
            }
            if (Test-PhpNameEqual $interfaceName 'Stringable') {
                if ($state.Classes.ContainsKey($className) -and $null -ne (Find-OptionalPhpMethod $className '__toString')) { return $true }
                if ($state.Interfaces.ContainsKey($className)) {
                    foreach ($ifc in (Get-PhpInterfaceChain $className)) {
                        if ($null -ne $ifc.Methods -and $ifc.Methods.ContainsKey('__toString')) { return $true }
                    }
                }
            }
            return $false
        }
        function Format-PhpSignatureDefaultValue($defaultExpr, [string]$ownerClass = '') {
            if ($null -eq $defaultExpr) { return 'null' }
            if ($defaultExpr.Kind -ceq 'array') {
                if (@($defaultExpr.Entries).Count -eq 0) { return '[]' }
                return '[...]'
            }
            if ($defaultExpr.Kind -ceq 'class_name') {
                $cnRaw = [string]$defaultExpr.Name
                if ($cnRaw -inotmatch '^(?:null|true|false)$') {
                    return $cnRaw.TrimStart('\')
                }
            }
            if ($defaultExpr.Kind -ceq 'const') {
                return (Format-PhpAstExpression $defaultExpr)
            }
            if ($defaultExpr.Kind -ceq 'class_const' -and -not ($defaultExpr.PSObject.Properties['Name'] -and [string]$defaultExpr.Name -ieq 'class')) {
                if ([string]::IsNullOrEmpty([string]$defaultExpr.Name) -and $defaultExpr.PSObject.Properties['NameExpr'] -and $null -ne $defaultExpr.NameExpr) {
                    return '<expression>'
                }
                if ($null -ne $defaultExpr.Base -and $defaultExpr.Base.PSObject.Properties['Kind'] -and $defaultExpr.Base.Kind -ceq 'class_name') {
                    $bResolved = ([string]$defaultExpr.Base.Name).TrimStart('\')
                    return ($bResolved + '::' + [string]$defaultExpr.Name)
                }
                return (Format-PhpAstExpression $defaultExpr)
            }
            $val = $null
            $evaluated = $false
            if ($defaultExpr.Kind -ceq 'literal') {
                $val = $defaultExpr.Value
                $evaluated = $true
            } elseif ($defaultExpr.Kind -ceq 'double_string') {
                try {
                    $val = Invoke-PhpExpr $defaultExpr
                    $evaluated = $true
                } catch {}
            } else {
                $savedCtx = $state.ClassContext
                if (-not [string]::IsNullOrEmpty($ownerClass)) { $state.ClassContext = $ownerClass }
                try {
                    $val = Invoke-PhpExpr $defaultExpr
                    $evaluated = $true
                } catch {} finally {
                    $state.ClassContext = $savedCtx
                }
            }
            if ($evaluated) {
                if ($null -eq $val) { return 'null' }
                if ($val -is [bool]) { if ($val) { return 'true' }; return 'false' }
                if ($val -is [long]) { return (To-PhpText $val) }
                if ($val -is [double]) { return (Format-PhpAstExpression ([pscustomobject]@{ Kind='literal'; Value=$val })) }
                if (Is-PhpArray $val) { if ($val.Items.Count -eq 0) { return '[]' }; return '[...]' }
                if (Is-PhpStringValue $val) {
                    $sTxt = Get-PhpHostText $val
                    if ($sTxt.Length -gt 15) { $sTxt = $sTxt.Substring(0, 10) + '...' }
                    return (Format-PhpAstSingleQuoted $sTxt)
                }
            }
            return (Format-PhpAstExpression $defaultExpr)
        }
        function Format-PhpMethodSignatureDisplay($method, [string]$ownerOverride = '', [string]$selfTypeOverride = '') {
            $effOwner = if (-not [string]::IsNullOrEmpty($ownerOverride)) { $ownerOverride } elseif ($method.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$method.Owner)) { [string]$method.Owner } else { '' }
            $own = if (-not [string]::IsNullOrEmpty($effOwner)) { Format-PhpClassDisplayName $effOwner } else { '' }
            $selfDisp = if (-not [string]::IsNullOrEmpty($selfTypeOverride)) { Format-PhpClassDisplayName $selfTypeOverride } elseif ($own.Length -gt 0) { $own } else { '' }
            $parentDisp = ''
            if ($effOwner.Length -gt 0) {
                if ($state.Classes.ContainsKey($effOwner) -and $null -ne $state.Classes[$effOwner].Parent) {
                    $parentDisp = Format-PhpClassDisplayName ([string]$state.Classes[$effOwner].Parent)
                } elseif ($state.ContainsKey('RegisteringClass') -and $null -ne $state['RegisteringClass'] -and (Test-PhpNameEqual $effOwner ([string]$state['RegisteringClass'].Name)) -and $null -ne $state['RegisteringClass'].Parent) {
                    $parentDisp = Format-PhpClassDisplayName ([string]$state['RegisteringClass'].Parent)
                }
            }
            $refMark = if ([bool]$method.ReturnByRef) { '& ' } else { '' }
            $pStrs = [System.Collections.Generic.List[string]]::new()
            foreach ($p in @($method.Params)) {
                $ps = ''
                if ($p.PSObject.Properties['TypeName'] -and -not [string]::IsNullOrEmpty([string]$p.TypeName)) {
                    $pTypeDisp = Get-PhpDeclaredTypeDisplay ([string]$p.TypeName)
                    if ($selfDisp.Length -gt 0) { $pTypeDisp = [regex]::Replace($pTypeDisp, '(?<![A-Za-z0-9_\\])self(?![A-Za-z0-9_\\])', $selfDisp, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) }
                    if ($parentDisp.Length -gt 0) { $pTypeDisp = [regex]::Replace($pTypeDisp, '(?<![A-Za-z0-9_\\])parent(?![A-Za-z0-9_\\])', $parentDisp, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) }
                    $ps += $pTypeDisp + ' '
                }
                if ([bool]$p.ByRef) { $ps += '&' }
                if ([bool]$p.Variadic) { $ps += '...' }
                $ps += '$' + [string]$p.Name
                if ($null -ne $p.Default) {
                    $ps += ' = ' + (Format-PhpSignatureDefaultValue $p.Default $effOwner)
                }
                [void]$pStrs.Add($ps)
            }
            $retSuffix = ''
            if ($method.PSObject.Properties['ReturnType'] -and -not [string]::IsNullOrEmpty([string]$method.ReturnType)) {
                $retTypeDisp = Get-PhpDeclaredTypeDisplay ([string]$method.ReturnType)
                if ($selfDisp.Length -gt 0) { $retTypeDisp = [regex]::Replace($retTypeDisp, '(?<![A-Za-z0-9_\\])self(?![A-Za-z0-9_\\])', $selfDisp, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) }
                if ($parentDisp.Length -gt 0) { $retTypeDisp = [regex]::Replace($retTypeDisp, '(?<![A-Za-z0-9_\\])parent(?![A-Za-z0-9_\\])', $parentDisp, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase) }
                $retSuffix = ': ' + $retTypeDisp
            }
            $prefix = if ($own.Length -gt 0) { $own + '::' } else { '' }
            return ($refMark + $prefix + [string]$method.Name + '(' + ($pStrs -join ', ') + ')' + $retSuffix)
        }
        function Get-PhpCanonicalPropertyTypeKey([string]$typeSpec, [string]$owner) {
            if ([string]::IsNullOrEmpty($typeSpec)) { return '<UNTYPED>' }
            $atoms = Expand-PhpVarianceTypeAtoms $typeSpec $owner $owner
            if ($atoms -contains 'mixed') { return 'mixed' }
            $normSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($a in $atoms) {
                if ($a.Contains('&')) {
                    $resolvedParts = [System.Collections.Generic.List[string]]::new()
                    foreach ($rawIp in $a.Split('&')) {
                        $x = $rawIp.Trim().TrimStart('\')
                        $xl = ConvertTo-PhpAsciiLower $x
                        if ($xl -ceq 'self' -and $owner.Length -gt 0) { $x = $owner }
                        elseif ($xl -ceq 'parent' -and $owner.Length -gt 0 -and $state.Classes.ContainsKey($owner) -and $null -ne $state.Classes[$owner].Parent) { $x = [string]$state.Classes[$owner].Parent }
                        if ($state.ClassAliases.ContainsKey($x)) { $x = [string]$state.ClassAliases[$x] }
                        $dup = $false
                        foreach ($ex in $resolvedParts) { if (Test-PhpNameEqual $ex $x) { $dup = $true; break } }
                        if (-not $dup) { [void]$resolvedParts.Add($x) }
                    }
                    $reduced = [System.Collections.Generic.List[string]]::new()
                    for ($ri = 0; $ri -lt $resolvedParts.Count; $ri++) {
                        $cand = $resolvedParts[$ri]
                        $isRedundantSuper = $false
                        for ($rj = 0; $rj -lt $resolvedParts.Count; $rj++) {
                            if ($ri -eq $rj) { continue }
                            $other = $resolvedParts[$rj]
                            if (($state.Classes.ContainsKey($other) -or $state.Interfaces.ContainsKey($other)) -and
                                ($state.Classes.ContainsKey($cand) -or $state.Interfaces.ContainsKey($cand)) -and
                                (Test-PhpSingleAtomSubtype $other $cand)) {
                                $isRedundantSuper = $true
                                break
                            }
                        }
                        if (-not $isRedundantSuper) { [void]$reduced.Add((ConvertTo-PhpAsciiLower $cand)) }
                    }
                    $sortedParts = @($reduced | Sort-Object -Unique)
                    if ($sortedParts.Count -eq 1) {
                        [void]$normSet.Add($sortedParts[0])
                    } else {
                        [void]$normSet.Add('(' + ($sortedParts -join '&') + ')')
                    }
                } else {
                    [void]$normSet.Add((ConvertTo-PhpAsciiLower $a))
                }
            }
            if ($normSet.Contains('object')) {
                $builtinsKeepObj = @('int','float','string','array','object','callable','null','void','never','true','false','bool','mixed')
                $filtered = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                foreach ($nk in $normSet) {
                    if ($nk -in $builtinsKeepObj) { [void]$filtered.Add($nk) }
                }
                $normSet = $filtered
            }
            if ($normSet.Count -gt 1) {
                $builtinsKeepProp = @('int','float','string','array','object','callable','null','void','never','true','false','bool','mixed')
                $reducedSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                $normArr = @($normSet)
                for ($ni = 0; $ni -lt $normArr.Count; $ni++) {
                    $nCand = $normArr[$ni]
                    $dropSub = $false
                    if ($nCand -notin $builtinsKeepProp) {
                        for ($nj = 0; $nj -lt $normArr.Count; $nj++) {
                            if ($ni -eq $nj) { continue }
                            $nOther = $normArr[$nj]
                            if ($nOther -notin $builtinsKeepProp -and (Test-PhpSingleAtomSubtype $nCand $nOther)) {
                                $dropSub = $true; break
                            }
                        }
                    }
                    if (-not $dropSub) { [void]$reducedSet.Add($nCand) }
                }
                $normSet = $reducedSet
            }
            return (($normSet | Sort-Object) -join '|')
        }
        function Test-PhpPropertyTypesInvariant([string]$type1, [string]$type2, [string]$owner1, [string]$owner2) {
            return ((Get-PhpCanonicalPropertyTypeKey $type1 $owner1) -ceq (Get-PhpCanonicalPropertyTypeKey $type2 $owner2))
        }
        function Test-PhpPropCanRead($prop) {
            if ($null -eq $prop) { return $false }
            $hasHooks = ($prop.PSObject.Properties['GetHook'] -and $null -ne $prop.GetHook) -or ($prop.PSObject.Properties['SetHook'] -and $null -ne $prop.SetHook)
            if (-not $hasHooks) { return $true }
            if ($prop.PSObject.Properties['HookBacked'] -and [bool]$prop.HookBacked) { return $true }
            return ($null -ne $prop.GetHook)
        }
        function Test-PhpPropCanWrite($prop) {
            if ($null -eq $prop) { return $false }
            $hasHooks = ($prop.PSObject.Properties['GetHook'] -and $null -ne $prop.GetHook) -or ($prop.PSObject.Properties['SetHook'] -and $null -ne $prop.SetHook)
            if (-not $hasHooks) { return (-not [bool]$prop.Readonly) }
            if ($null -ne $prop.SetHook) { return $true }
            return ([bool]$prop.HookBacked -and -not [bool]$prop.Readonly)
        }
        function Get-PhpPropEffectiveSetType($prop) {
            if ($null -ne $prop -and $prop.PSObject.Properties['SetHook'] -and $null -ne $prop.SetHook -and
                $null -ne $prop.SetHook.Params -and $prop.SetHook.Params.Count -eq 1) {
                return [string]$prop.SetHook.Params[0].TypeName
            }
            if ($null -ne $prop) { return [string]$prop.TypeName }
            return ''
        }
        function Get-PhpPropEffectiveSetParamName($prop) {
            if ($null -ne $prop -and $prop.PSObject.Properties['SetHook'] -and $null -ne $prop.SetHook -and
                $null -ne $prop.SetHook.Params -and $prop.SetHook.Params.Count -eq 1) {
                return [string]$prop.SetHook.Params[0].Name
            }
            return 'value'
        }
        function Assert-PhpPropSetHookParamCompat($prop, [string]$ownerName, [long]$errLine) {
            if ($null -eq $prop -or -not ($prop.PSObject.Properties['SetHook'] -and $null -ne $prop.SetHook)) { return }
            if ($null -eq $prop.SetHook.Params -or $prop.SetHook.Params.Count -ne 1) { return }
            $sp = $prop.SetHook.Params[0]
            $spType = [string]$sp.TypeName
            $pType = [string]$prop.TypeName
            if (-not [string]::IsNullOrEmpty($pType) -and [string]::IsNullOrEmpty($spType)) {
                [void]$state.Classes.Remove($ownerName)
                Throw-PhpStrictCompileError ('Type of parameter $' + $sp.Name + ' of hook ' + (Format-PhpClassDisplayName $ownerName) + '::$' + $prop.Name + '::set must be compatible with property type') $errLine
            }
            $prevHookDeferVar = if ($state.ContainsKey('DeferVarianceChecks')) { $state['DeferVarianceChecks'] } else { $false }
            $state['DeferVarianceChecks'] = $false
            try {
                $hookSubOk = (-not [string]::IsNullOrEmpty($spType) -and -not (Test-PhpTypeIsSubtype $pType $spType $ownerName $ownerName $ownerName))
            } finally {
                $state['DeferVarianceChecks'] = $prevHookDeferVar
            }
            if ($hookSubOk) {
                [void]$state.Classes.Remove($ownerName)
                if ($state.ContainsKey('InTypeHoist') -and [bool]$state['InTypeHoist'] -and -not [string]::IsNullOrEmpty([string]$script:LastSubtypeMissingClass)) {
                    throw 'ALL PHP: Defer property hook set type check for autoload'
                }
                Throw-PhpStrictCompileError ('Type of parameter $' + $sp.Name + ' of hook ' + (Format-PhpClassDisplayName $ownerName) + '::$' + $prop.Name + '::set must be compatible with property type') $errLine
            }
        }
        function Expand-PhpVarianceTypeAtoms([string]$typeSpec, [string]$owner, [string]$staticClass) {
            if ([string]::IsNullOrEmpty($typeSpec)) { return ,@('mixed') }
            $raw = $typeSpec.Trim()
            $addNull = $false
            if ($raw.StartsWith('?')) {
                $addNull = $true
                $raw = $raw.Substring(1)
            }
            $atoms = [System.Collections.Generic.List[string]]::new()
            foreach ($part in $raw.Split('|')) {
                $p = $part.Trim()
                if ($p.StartsWith('(') -and $p.EndsWith(')')) {
                    $p = $p.Substring(1, $p.Length - 2).Trim()
                }
                $p = $p.TrimStart('\')
                if ($p.Length -eq 0) { continue }
                $pl = ConvertTo-PhpAsciiLower $p
                if ($pl -ceq 'mixed') { return ,@('mixed') }
                if ($pl -ceq 'iterable') {
                    Ensure-PhpPrelude
                    [void]$atoms.Add('Traversable')
                    [void]$atoms.Add('array')
                } elseif ($pl -ceq 'bool' -or $pl -ceq 'boolean') {
                    [void]$atoms.Add('true')
                    [void]$atoms.Add('false')
                } elseif ($pl -ceq 'integer') {
                    [void]$atoms.Add('int')
                } elseif ($pl -ceq 'double') {
                    [void]$atoms.Add('float')
                } elseif ($pl -ceq 'self') {
                    [void]$atoms.Add($(if ($owner.Length -gt 0) { $owner } else { 'self' }))
                } elseif ($pl -ceq 'static') {
                    $isStaticFinalOrEnum = $false
                    if ($staticClass.Length -gt 0) {
                        if ($state.Classes.ContainsKey($staticClass)) {
                            $scMeta = $state.Classes[$staticClass]
                            if (($scMeta.PSObject.Properties['Final'] -and [bool]$scMeta.Final) -or ($scMeta.PSObject.Properties['Enum'] -and [bool]$scMeta.Enum)) { $isStaticFinalOrEnum = $true }
                        } elseif ($state.ContainsKey('RegisteringClass') -and $null -ne $state['RegisteringClass'] -and (Test-PhpNameEqual $staticClass ([string]$state['RegisteringClass'].Name))) {
                            $rcMeta = $state['RegisteringClass']
                            if (($rcMeta.PSObject.Properties['Final'] -and [bool]$rcMeta.Final) -or $rcMeta.Kind -ceq 'enumdef') { $isStaticFinalOrEnum = $true }
                        }
                    }
                    [void]$atoms.Add($(if ($isStaticFinalOrEnum) { $staticClass } else { 'static' }))
                } elseif ($pl -ceq 'parent') {
                    if ($owner.Length -gt 0 -and $state.Classes.ContainsKey($owner) -and $null -ne $state.Classes[$owner].Parent) {
                        [void]$atoms.Add([string]$state.Classes[$owner].Parent)
                    } elseif ($owner.Length -gt 0 -and $state.ContainsKey('RegisteringClass') -and $null -ne $state['RegisteringClass'] -and (Test-PhpNameEqual $owner ([string]$state['RegisteringClass'].Name)) -and $null -ne $state['RegisteringClass'].Parent) {
                        [void]$atoms.Add([string]$state['RegisteringClass'].Parent)
                    } else {
                        [void]$atoms.Add('parent')
                    }
                } elseif ($pl -in @('int','float','string','array','object','callable','null','void','never','true','false')) {
                    [void]$atoms.Add($pl)
                } else {
                    if ($state.ClassAliases.ContainsKey($p)) { $p = [string]$state.ClassAliases[$p] }
                    [void]$atoms.Add($p)
                }
            }
            if ($addNull -and -not $atoms.Contains('null')) { [void]$atoms.Add('null') }
            return ,($atoms.ToArray())
        }
        function Add-PhpVarianceMissingClass([string]$name) {
            if ([string]::IsNullOrEmpty($name)) { return }
            $cleanM = $name.Trim().TrimStart('\')
            if ([string]::IsNullOrEmpty($cleanM)) { return }
            if ([string]::IsNullOrEmpty($script:LastSubtypeMissingClass)) { $script:LastSubtypeMissingClass = $cleanM }
            if ($state.ContainsKey('CurrentVarianceMissingClasses') -and $null -ne $state['CurrentVarianceMissingClasses']) {
                foreach ($exM in $state['CurrentVarianceMissingClasses']) {
                    if (Test-PhpNameEqual $exM $cleanM) { return }
                }
                [void]$state['CurrentVarianceMissingClasses'].Add($cleanM)
            }
        }
        function Test-PhpUnlinkedSubtype([string]$subName, [string]$supName, $seen = $null) {
            if ($null -eq $seen) {
                $seen = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            }
            if (Test-PhpNameEqual $subName $supName) { return $true }
            if (-not $seen.Add($subName)) { return $false }
            if ($subName -ieq 'stdClass' -or $state.Classes.ContainsKey($subName)) {
                try { return (Test-PhpInstanceOf $subName $supName) } catch { return $false }
            }
            if ($state.Interfaces.ContainsKey($subName)) {
                try {
                    foreach ($ifc in (Get-PhpInterfaceChain $subName)) {
                        if (Test-PhpNameEqual $ifc.Name $supName) { return $true }
                    }
                } catch {}
                return $false
            }
            if ($state.UnlinkedClasses.ContainsKey($subName)) {
                $u = $state.UnlinkedClasses[$subName]
                $u.HasVarianceDeps = $true
                $uNode = $u.Node
                if ($null -ne $uNode.Parent -and -not [string]::IsNullOrEmpty([string]$uNode.Parent)) {
                    $pName = [string]$uNode.Parent
                    if ($state.Classes.ContainsKey($pName) -or $state.UnlinkedClasses.ContainsKey($pName)) {
                        if (Test-PhpUnlinkedSubtype $pName $supName $seen) { return $true }
                    } elseif (-not [bool]$u.ParentMissing) {
                        $script:LastSubtypePendingUnlinked = $true
                    }
                }
                if ($uNode.PSObject.Properties['Interfaces'] -and $null -ne $uNode.Interfaces) {
                    foreach ($ifn in @($uNode.Interfaces)) {
                        $ifStr = [string]$ifn
                        if ($state.Interfaces.ContainsKey($ifStr)) {
                            if (Test-PhpUnlinkedSubtype $ifStr $supName $seen) { return $true }
                        } elseif (-not [bool]$u.ParentMissing) {
                            $script:LastSubtypePendingUnlinked = $true
                        }
                    }
                }
                return $false
            }
            return $false
        }
        function Test-PhpSingleAtomSubtype([string]$subAtom, [string]$supAtom) {
            if ($supAtom -ceq 'mixed') { return $true }
            if ($subAtom -ceq 'never') { return $true }
            if (Test-PhpNameEqual $subAtom $supAtom) { return $true }
            $regCls = if ($state.ContainsKey('RegisteringClass')) { $state['RegisteringClass'] } else { $null }
            $deferVarNow = ($state.ContainsKey('DeferVarianceChecks') -and [bool]$state['DeferVarianceChecks'])
            $noAutoVarNow = ($state.ContainsKey('NoAutoloadInVariance') -and [bool]$state['NoAutoloadInVariance'])
            $loadVarianceAtom = {
                param([string]$atomName)
                if ($state.UnlinkedClasses.ContainsKey($atomName)) {
                    $state.UnlinkedClasses[$atomName].HasVarianceDeps = $true
                    Add-PhpVarianceMissingClass $atomName
                    return
                }
                if ($deferVarNow -or $noAutoVarNow) {
                    Add-PhpVarianceMissingClass $atomName
                    return
                }
                try {
                    [void](Invoke-PhpAutoload $atomName)
                } catch {
                    if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                    $autoThrown = Get-PhpThrown $_
                    if ($null -ne $autoThrown -and $null -ne $regCls) {
                        Remove-PhpCaughtThrown $_
                        [void]$state.Classes.Remove([string]$regCls.Name)
                        $vLine = if ($state.ContainsKey('InheritanceCheckLine') -and $null -ne $state['InheritanceCheckLine']) { [long]$state['InheritanceCheckLine'] } else { [long]$state.Line }
                        $vMsg = 'During inheritance of ' + (Format-PhpClassDisplayName ([string]$regCls.Name)) + ', while autoloading ' + (Format-PhpClassDisplayName $atomName) + ': Uncaught ' + (To-PhpText (Get-PhpThrowableString $autoThrown))
                        Throw-PhpStrictCompileError $vMsg $vLine '' $true
                    }
                    throw
                }
            }
            $builtins = @('int','float','string','array','object','callable','null','void','never','true','false','mixed','static')
            $subIsBuiltin = ($subAtom -in $builtins)
            $supIsBuiltin = ($supAtom -in $builtins)
            if ($subAtom -ceq 'static') {
                if ($supAtom -ceq 'static' -or $supAtom -ceq 'object') { return $true }
                if ($supIsBuiltin) { return $false }
                $staticFallbackOwner = if ($null -ne $regCls) { [string]$regCls.Name } else { '' }
                if ($staticFallbackOwner.Length -gt 0) { return (Test-PhpSingleAtomSubtype $staticFallbackOwner $supAtom) }
                return $false
            }
            if ($supAtom -ceq 'static') { return $false }
            if ($subIsBuiltin -and $supIsBuiltin) { return $false }
            if ($subIsBuiltin -and -not $supIsBuiltin) { return $false }
            if (-not $subIsBuiltin -and $supIsBuiltin) {
                if ($supAtom -ceq 'object') {
                    if ($subAtom.Contains('&')) {
                        $anyResolvedObjPart = $false
                        $firstMissingObjPart = ''
                        foreach ($objSubPart in $subAtom.Split('&')) {
                            $pName = $objSubPart.Trim().TrimStart('\')
                            if ([string]::IsNullOrEmpty($pName)) { continue }
                            $pIsReg = ($null -ne $regCls -and (Test-PhpNameEqual $pName ([string]$regCls.Name)))
                            if ($pIsReg -or $pName -ieq 'stdClass' -or $state.Classes.ContainsKey($pName) -or $state.Interfaces.ContainsKey($pName)) {
                                $anyResolvedObjPart = $true
                                break
                            }
                            if ($state.UnlinkedClasses.ContainsKey($pName)) {
                                $state.UnlinkedClasses[$pName].HasVarianceDeps = $true
                                $anyResolvedObjPart = $true
                                break
                            }
                            if ($state.ContainsKey('InTypeHoist') -and [bool]$state['InTypeHoist']) {
                                if ($firstMissingObjPart.Length -eq 0) { $firstMissingObjPart = $pName }
                            } else {
                                & $loadVarianceAtom $pName
                                if ($state.Classes.ContainsKey($pName) -or $state.Interfaces.ContainsKey($pName)) {
                                    $anyResolvedObjPart = $true
                                    break
                                }
                                if ($firstMissingObjPart.Length -eq 0) { $firstMissingObjPart = $pName }
                            }
                        }
                        if ($anyResolvedObjPart) { return $true }
                        if ($firstMissingObjPart.Length -gt 0) { Add-PhpVarianceMissingClass $firstMissingObjPart }
                        return $false
                    }
                    $pName = $subAtom.Trim().TrimStart('\')
                    $pIsReg = ($null -ne $regCls -and (Test-PhpNameEqual $pName ([string]$regCls.Name)))
                    if ($state.UnlinkedClasses.ContainsKey($pName)) {
                        $state.UnlinkedClasses[$pName].HasVarianceDeps = $true
                        return $true
                    }
                    if (-not [string]::IsNullOrEmpty($pName) -and -not $pIsReg -and $pName -ine 'stdClass' -and -not $state.Classes.ContainsKey($pName) -and -not $state.Interfaces.ContainsKey($pName)) {
                        if ($null -ne $regCls -and $state.ContainsKey('InTypeHoist') -and [bool]$state['InTypeHoist']) {
                            Add-PhpVarianceMissingClass $pName
                            return $false
                        }
                        & $loadVarianceAtom $pName
                        if (-not $state.Classes.ContainsKey($pName) -and -not $state.Interfaces.ContainsKey($pName)) {
                            Add-PhpVarianceMissingClass $pName
                            return $false
                        }
                    }
                    return $true
                }
                if ($supAtom -ceq 'callable' -and (Test-PhpNameEqual $subAtom 'Closure')) { return $true }
                return $false
            }
            if ($subAtom.Contains('&') -or $supAtom.Contains('&')) {
                $subParts = @($subAtom.Split('&') | ForEach-Object { $_.Trim().TrimStart('\') })
                $supParts = @($supAtom.Split('&') | ForEach-Object { $_.Trim().TrimStart('\') })
                foreach ($reqSup in $supParts) {
                    $matched = $false
                    foreach ($haveSub in $subParts) {
                        if (Test-PhpSingleAtomSubtype $haveSub $reqSup) { $matched = $true; break }
                    }
                    if (-not $matched) { return $false }
                }
                return $true
            }
            if ($phpPreludeTriggers.Contains($subAtom) -or $phpPreludeTriggers.Contains($supAtom)) { Ensure-PhpPrelude }
            $subIsReg = ($null -ne $regCls -and (Test-PhpNameEqual $subAtom ([string]$regCls.Name)))
            $supIsReg = ($null -ne $regCls -and (Test-PhpNameEqual $supAtom ([string]$regCls.Name)))
            $subKnown = ($subIsReg -or $subAtom -ieq 'stdClass' -or $state.Classes.ContainsKey($subAtom) -or $state.Interfaces.ContainsKey($subAtom))
            $supKnown = ($supIsReg -or $supAtom -ieq 'stdClass' -or $state.Classes.ContainsKey($supAtom) -or $state.Interfaces.ContainsKey($supAtom))
            if ($subIsReg -and -not $supKnown) {
                return $false
            }
            if (-not $subKnown -and $state.UnlinkedClasses.ContainsKey($subAtom)) {
                $script:LastSubtypePendingUnlinked = $false
                $uOk = Test-PhpUnlinkedSubtype $subAtom $supAtom $null
                if ($uOk) { return $true }
                if ($script:LastSubtypePendingUnlinked) {
                    Add-PhpVarianceMissingClass $subAtom
                }
                return $false
            }
            if (-not $subKnown -or -not $supKnown) {
                if ($deferVarNow -or $noAutoVarNow) {
                    if (-not $subKnown) { Add-PhpVarianceMissingClass $subAtom }
                    if (-not $supKnown) { Add-PhpVarianceMissingClass $supAtom }
                    return $false
                }
            }
            if (-not $subKnown) {
                & $loadVarianceAtom $subAtom
            }
            if (-not $supKnown) {
                & $loadVarianceAtom $supAtom
            }
            if (-not $subIsReg -and $subAtom -ine 'stdClass' -and -not $state.Classes.ContainsKey($subAtom) -and -not $state.Interfaces.ContainsKey($subAtom)) {
                Add-PhpVarianceMissingClass $subAtom
            }
            if (-not $supIsReg -and $supAtom -ine 'stdClass' -and -not $state.Classes.ContainsKey($supAtom) -and -not $state.Interfaces.ContainsKey($supAtom)) {
                Add-PhpVarianceMissingClass $supAtom
            }
            if ($subIsReg) {
                if ($null -ne $regCls.Parent -and (Test-PhpSingleAtomSubtype ([string]$regCls.Parent) $supAtom)) { return $true }
                if ($regCls.PSObject.Properties['Interfaces'] -and $null -ne $regCls.Interfaces -and $state.Interfaces.ContainsKey($supAtom)) {
                    foreach ($ri in @($regCls.Interfaces)) {
                        try {
                            foreach ($ifc in (Get-PhpInterfaceChain ([string]$ri))) {
                                if (Test-PhpNameEqual $ifc.Name $supAtom) { return $true }
                            }
                        } catch {}
                    }
                }
                if (Test-PhpNameEqual $supAtom 'Stringable') {
                    foreach ($rcm in @($regCls.Methods)) {
                        if ($null -ne $rcm -and (Test-PhpNameEqual ([string]$rcm.Name) '__toString')) { return $true }
                    }
                }
                return $false
            }
            if ($supIsReg) { return $false }
            if ($subAtom -ieq 'stdClass' -or $state.Classes.ContainsKey($subAtom)) {
                try { return (Test-PhpInstanceOf $subAtom $supAtom) } catch { return $false }
            }
            if ($state.Interfaces.ContainsKey($subAtom) -and $state.Interfaces.ContainsKey($supAtom)) {
                try {
                    foreach ($ifc in (Get-PhpInterfaceChain $subAtom)) {
                        if (Test-PhpNameEqual $ifc.Name $supAtom) { return $true }
                    }
                } catch {}
            }
            return $false
        }
        function Test-PhpTypeIsSubtype([string]$subSpec, [string]$supSpec, [string]$subOwner, [string]$supOwner, [string]$staticContext) {
            $script:LastSubtypeMissingClass = ''
            $subAtoms = Expand-PhpVarianceTypeAtoms $subSpec $subOwner $staticContext
            $supAtoms = Expand-PhpVarianceTypeAtoms $supSpec $supOwner $staticContext
            if ($subAtoms -contains 'void') { return ($supAtoms -contains 'void') }
            if ($supAtoms -contains 'mixed') { return $true }
            if ($subAtoms -contains 'mixed') { return $false }
            foreach ($sa in $subAtoms) {
                $armMissing = ''
                $anyMatch = $false
                foreach ($pa in $supAtoms) {
                    $script:LastSubtypeMissingClass = ''
                    if (Test-PhpSingleAtomSubtype $sa $pa) { $anyMatch = $true; break }
                    if ($armMissing.Length -eq 0 -and $script:LastSubtypeMissingClass.Length -gt 0) {
                        $armMissing = $script:LastSubtypeMissingClass
                    }
                }
                if (-not $anyMatch) {
                    $script:LastSubtypeMissingClass = $armMissing
                    return $false
                }
            }
            $script:LastSubtypeMissingClass = ''
            return $true
        }
        function Assert-PhpMethodSignature($implementation, $required, [string]$context, [string]$implOwner = '', [bool]$skipVisibilityCheck = $false, [string]$requiredSelfOverride = '') {
            $errLine = if ($implementation.PSObject.Properties['DefinitionLine'] -and $null -ne $implementation.DefinitionLine) { [long]$implementation.DefinitionLine } else { [long]$state.Line }
            $prevInherLine = if ($state.ContainsKey('InheritanceCheckLine')) { $state['InheritanceCheckLine'] } else { $null }
            $prevVarMissingList = if ($state.ContainsKey('CurrentVarianceMissingClasses')) { $state['CurrentVarianceMissingClasses'] } else { $null }
            $state['InheritanceCheckLine'] = $errLine
            $state['CurrentVarianceMissingClasses'] = [System.Collections.Generic.List[string]]::new()
            try {
            $childClsName = if (-not [string]::IsNullOrEmpty($implOwner)) { $implOwner } elseif ($implementation.PSObject.Properties['Owner']) { [string]$implementation.Owner } else { '' }
            $parentClsName = if ($required.PSObject.Properties['Owner']) { [string]$required.Owner } else { '' }
            $requiredSelfCls = if (-not [string]::IsNullOrEmpty($requiredSelfOverride)) { $requiredSelfOverride } else { $parentClsName }
            if ([bool]$implementation.Static -ne [bool]$required.Static) {
                if ([bool]$required.Static) {
                    Throw-PhpStrictCompileError ('Cannot make static method ' + (Format-PhpClassDisplayName $parentClsName) + '::' + $required.Name + '() non static in class ' + (Format-PhpClassDisplayName $childClsName)) $errLine "ALL PHP: Static/non-static method mismatch for '$context'"
                } else {
                    Throw-PhpStrictCompileError ('Cannot make non static method ' + (Format-PhpClassDisplayName $parentClsName) + '::' + $required.Name + '() static in class ' + (Format-PhpClassDisplayName $childClsName)) $errLine "ALL PHP: Static/non-static method mismatch for '$context'"
                }
            }
            if (-not $skipVisibilityCheck) {
                if ($required.Visibility -eq 'public' -and $implementation.Visibility -ne 'public') {
                    Throw-PhpStrictCompileError ('Access level to ' + (Format-PhpClassDisplayName $childClsName) + '::' + $implementation.Name + '() must be public (as in class ' + (Format-PhpClassDisplayName $parentClsName) + ')') $errLine "ALL PHP: Cannot reduce method visibility for '$context'"
                }
                if ($required.Visibility -eq 'protected' -and $implementation.Visibility -eq 'private') {
                    Throw-PhpStrictCompileError ('Access level to ' + (Format-PhpClassDisplayName $childClsName) + '::' + $implementation.Name + '() must be protected (as in class ' + (Format-PhpClassDisplayName $parentClsName) + ') or weaker') $errLine "ALL PHP: Cannot reduce method visibility for '$context'"
                }
            }
            $incompat = $false
            $varianceMissingClass = ''
            if ([bool]$required.ReturnByRef -and -not [bool]$implementation.ReturnByRef) { $incompat = $true }
            $requiredMin=0
            foreach ($param in $required.Params) {
                if (-not $param.Variadic -and $null -eq $param.Default) { $requiredMin++ }
            }
            $actualMin=0
            $actualVariadic=$false
            foreach ($param in $implementation.Params) {
                if ($param.Variadic) { $actualVariadic=$true }
                elseif ($null -eq $param.Default) { $actualMin++ }
            }
            if ($actualMin -gt $requiredMin) { $incompat = $true }
            if (-not $actualVariadic -and $implementation.Params.Count -lt $required.Params.Count) { $incompat = $true }
            if (-not $incompat) {
                $minShared = [Math]::Min($required.Params.Count, $implementation.Params.Count)
                for ($pi = 0; $pi -lt $minShared; $pi++) {
                    $rp = $required.Params[$pi]
                    $ip = $implementation.Params[$pi]
                    if ([bool]$rp.ByRef -ne [bool]$ip.ByRef) { $incompat = $true; break }
                    $rType = if ($rp.PSObject.Properties['TypeName']) { [string]$rp.TypeName } else { '' }
                    $iType = if ($ip.PSObject.Properties['TypeName']) { [string]$ip.TypeName } else { '' }
                    if ($rType -cne $iType -or $rType -imatch '(?<![A-Za-z0-9_\\])(self|parent|static)(?![A-Za-z0-9_\\])') {
                        if (-not (Test-PhpTypeIsSubtype $rType $iType $requiredSelfCls $childClsName $childClsName)) {
                            $varianceMissingClass = [string]$script:LastSubtypeMissingClass
                            $incompat = $true; break
                        }
                    }
                    if (-not [bool]$rp.Variadic -and [bool]$ip.Variadic) {
                        for ($remPi = $pi + 1; $remPi -lt $required.Params.Count; $remPi++) {
                            $remRp = $required.Params[$remPi]
                            if ([bool]$remRp.ByRef -ne [bool]$ip.ByRef) { $incompat = $true; break }
                            $remRType = if ($remRp.PSObject.Properties['TypeName']) { [string]$remRp.TypeName } else { '' }
                            if (($remRType -cne $iType -or $remRType -imatch '(?<![A-Za-z0-9_\\])(self|parent|static)(?![A-Za-z0-9_\\])') -and -not (Test-PhpTypeIsSubtype $remRType $iType $requiredSelfCls $childClsName $childClsName)) {
                                $varianceMissingClass = [string]$script:LastSubtypeMissingClass
                                $incompat = $true; break
                            }
                        }
                        break
                    }
                    if ([bool]$rp.Variadic -and -not [bool]$ip.Variadic) {
                        if (-not $actualVariadic) { $incompat = $true; break }
                        for ($remIi = $pi; $remIi -lt $implementation.Params.Count; $remIi++) {
                            $remIp = $implementation.Params[$remIi]
                            if (-not [bool]$remIp.Variadic -and $null -eq $remIp.Default) { $incompat = $true; break }
                            if ([bool]$rp.ByRef -ne [bool]$remIp.ByRef) { $incompat = $true; break }
                            $remIType = if ($remIp.PSObject.Properties['TypeName']) { [string]$remIp.TypeName } else { '' }
                            if (($rType -cne $remIType -or $rType -imatch '(?<![A-Za-z0-9_\\])(self|parent|static)(?![A-Za-z0-9_\\])') -and -not (Test-PhpTypeIsSubtype $rType $remIType $requiredSelfCls $childClsName $childClsName)) {
                                $varianceMissingClass = [string]$script:LastSubtypeMissingClass
                                $incompat = $true; break
                            }
                        }
                        break
                    }
                }
            }
            if (-not $incompat) {
                $rRet = if ($required.PSObject.Properties['ReturnType']) { [string]$required.ReturnType } else { '' }
                $iRet = if ($implementation.PSObject.Properties['ReturnType']) { [string]$implementation.ReturnType } else { '' }
                if ($rRet.Length -gt 0) {
                    $hasRetWillChange = $false
                    if ($implementation.PSObject.Properties['Attributes'] -and $null -ne $implementation.Attributes) {
                        foreach ($ma in @($implementation.Attributes)) {
                            if (Test-PhpNameEqual ([string]$ma.Name).TrimStart('\') 'ReturnTypeWillChange') { $hasRetWillChange = $true; break }
                        }
                    }
                    if (-not $hasRetWillChange) {
                        $retIncompat = $false
                        if ($iRet.Length -eq 0) {
                            $retIncompat = $true
                        } elseif (($iRet -cne $rRet -or $iRet -imatch '(?<![A-Za-z0-9_\\])(self|parent|static)(?![A-Za-z0-9_\\])') -and -not (Test-PhpTypeIsSubtype $iRet $rRet $childClsName $requiredSelfCls $childClsName)) {
                            $varianceMissingClass = [string]$script:LastSubtypeMissingClass
                            $retIncompat = $true
                        }
                        if ($retIncompat) {
                            $parentMetaForDep = if ($state.Classes.ContainsKey($parentClsName)) { $state.Classes[$parentClsName] } elseif ($state.Interfaces.ContainsKey($parentClsName)) { $state.Interfaces[$parentClsName] } else { $null }
                            $isInternalTentative = ($null -ne $parentMetaForDep -and $parentMetaForDep.PSObject.Properties['IsInternalPrelude'] -and [bool]$parentMetaForDep.IsInternalPrelude -and
                                ($parentClsName -iin @('DateTime','DateTimeImmutable','DateTimeInterface','DateTimeZone','ArrayAccess','Iterator','IteratorAggregate','Countable','JsonSerializable','ArrayObject','ArrayIterator','IteratorIterator','FilterIterator','CallbackFilterIterator','RegexIterator','RecursiveArrayIterator','RecursiveIteratorIterator','SplObjectStorage','SplDoublyLinkedList','SplStack','SplFixedArray','OuterIterator','RecursiveIterator')))
                            if ($isInternalTentative -and [string]::IsNullOrEmpty($varianceMissingClass)) {
                                $depRetMsg = 'Return type of ' + (Format-PhpMethodSignatureDisplay $implementation $childClsName) + ' should either be compatible with ' + (Format-PhpMethodSignatureDisplay $required $parentClsName) + ', or the #[\ReturnTypeWillChange] attribute should be used to temporarily suppress the notice'
                                if ($state.ContainsKey('DeferredInheritanceDeprecations') -and $null -ne $state['DeferredInheritanceDeprecations']) {
                                    $alreadyQueuedDep = $false
                                    foreach ($qd in $state['DeferredInheritanceDeprecations']) {
                                        if (Test-PhpNameEqual ([string]$qd.MethodName) ([string]$implementation.Name)) { $alreadyQueuedDep = $true; break }
                                    }
                                    if (-not $alreadyQueuedDep) {
                                        [void]$state['DeferredInheritanceDeprecations'].Add([pscustomobject]@{ MethodName=[string]$implementation.Name; Line=$errLine; Message=$depRetMsg })
                                    }
                                } else {
                                    $prevDepLine = $state.Line
                                    $state.Line = $errLine
                                    try { Write-PhpDiagnostic 8192 $depRetMsg } finally { $state.Line = $prevDepLine }
                                }
                            } else {
                                $incompat = $true
                            }
                        }
                    }
                }
            }
            if ($incompat) {
                if ($varianceMissingClass.Length -gt 0 -and
                    $state.ContainsKey('DeferVarianceChecks') -and [bool]$state['DeferVarianceChecks'] -and
                    $state.ContainsKey('CurrentClassDeferredObligations') -and $null -ne $state['CurrentClassDeferredObligations']) {
                    $neededArr = if ($state.ContainsKey('CurrentVarianceMissingClasses') -and $null -ne $state['CurrentVarianceMissingClasses'] -and $state['CurrentVarianceMissingClasses'].Count -gt 0) {
                        $state['CurrentVarianceMissingClasses'].ToArray()
                    } else {
                        @($varianceMissingClass)
                    }
                    $implSrcPath = if ($implementation.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$implementation.SourcePath)) { [string]$implementation.SourcePath } else { [string]$state.ScriptName }
                    [void]$state['CurrentClassDeferredObligations'].Add([pscustomobject]@{
                        ChildClass = $childClsName
                        Implementation = $implementation
                        Required = $required
                        Context = $context
                        RequiredSelfOverride = $requiredSelfOverride
                        ErrLine = $errLine
                        SourcePath = $implSrcPath
                        NeededClasses = $neededArr
                        TriedClasses = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    })
                    return
                }
                $prevImplSrcPath = $state.ScriptName
                if ($implementation.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$implementation.SourcePath)) {
                    $state.ScriptName = [string]$implementation.SourcePath
                }
                try {
                    if ($varianceMissingClass.Length -gt 0) {
                        Throw-PhpStrictCompileError ('Could not check compatibility between ' + (Format-PhpMethodSignatureDisplay $implementation $childClsName) + ' and ' + (Format-PhpMethodSignatureDisplay $required $parentClsName $requiredSelfOverride) + ', because class ' + $varianceMissingClass + ' is not available') $errLine "ALL PHP: Incompatible method signature for '$context'"
                    }
                    Throw-PhpStrictCompileError ('Declaration of ' + (Format-PhpMethodSignatureDisplay $implementation $childClsName) + ' must be compatible with ' + (Format-PhpMethodSignatureDisplay $required $parentClsName $requiredSelfOverride)) $errLine "ALL PHP: Incompatible method signature for '$context'"
                } finally {
                    $state.ScriptName = $prevImplSrcPath
                }
            }
            } finally {
                $state['CurrentVarianceMissingClasses'] = $prevVarMissingList
                $state['InheritanceCheckLine'] = $prevInherLine
            }
        }
        function Resolve-PhpDelayedVarianceObligations([bool]$forceFailUnlinked = $false, $scopeChildClasses = $null) {
            if (-not $state.ContainsKey('DelayedVarianceObligations') -or $null -eq $state.DelayedVarianceObligations) { return }
            if ($state.ContainsKey('InTypeHoist') -and [bool]$state['InTypeHoist']) { return }
            $prevResDepth = if ($state.ContainsKey('InVarianceResolveDepth')) { [int]$state['InVarianceResolveDepth'] } else { 0 }
            $state['InVarianceResolveDepth'] = $prevResDepth + 1
            try {
            while ($state.DelayedVarianceObligations.Count -gt 0) {
                $progressed = $false
                for ($oi = 0; $oi -lt $state.DelayedVarianceObligations.Count; $oi++) {
                    $ob = $state.DelayedVarianceObligations[$oi]
                    if ($null -ne $scopeChildClasses -and -not $scopeChildClasses.Contains([string]$ob.ChildClass)) { continue }
                    $waitingOnInProgress = $false
                    $needToLoad = $null
                    foreach ($nc in $ob.NeededClasses) {
                        if ($state.Classes.ContainsKey($nc) -or $state.Interfaces.ContainsKey($nc)) { continue }
                        if ($state.AutoloadInProgress.Contains($nc)) { $waitingOnInProgress = $true; continue }
                        if ($state.UnlinkedClasses.ContainsKey($nc)) {
                            if (-not $forceFailUnlinked -and -not [bool]$state.UnlinkedClasses[$nc].ParentMissing) {
                                $waitingOnInProgress = $true
                                continue
                            }
                            continue
                        }
                        if (-not $ob.TriedClasses.Contains($nc)) {
                            $needToLoad = $nc
                            break
                        }
                    }
                    if ($null -ne $needToLoad) {
                        [void]$ob.TriedClasses.Add($needToLoad)
                        try {
                            [void](Invoke-PhpAutoload $needToLoad)
                        } catch {
                            if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                            $autoThrown = Get-PhpThrown $_
                            if ($null -ne $autoThrown) {
                                Remove-PhpCaughtThrown $_
                                $errL = if ($ob.Checks.Count -gt 0) { [long]$ob.Checks[0].ErrLine } else { [long]$state.Line }
                                $vMsg = 'During inheritance of ' + (Format-PhpClassDisplayName ([string]$ob.ChildClass)) + ', while autoloading ' + (Format-PhpClassDisplayName $needToLoad) + ': Uncaught ' + (To-PhpText (Get-PhpThrowableString $autoThrown))
                                Throw-PhpStrictCompileError $vMsg $errL '' $true
                            }
                            throw
                        }
                        $progressed = $true
                        break
                    }
                    if ($waitingOnInProgress) { continue }
                    $addedNewDep = $false
                    $prevDefer = if ($state.ContainsKey('DeferVarianceChecks')) { $state['DeferVarianceChecks'] } else { $false }
                    $prevNoAuto = if ($state.ContainsKey('NoAutoloadInVariance')) { $state['NoAutoloadInVariance'] } else { $false }
                    $prevCurObs = if ($state.ContainsKey('CurrentClassDeferredObligations')) { $state['CurrentClassDeferredObligations'] } else { $null }
                    try {
                        while ($ob.Checks.Count -gt 0) {
                            $chk = $ob.Checks[0]
                            $recheckObs = [System.Collections.Generic.List[object]]::new()
                            $state['DeferVarianceChecks'] = $true
                            $state['NoAutoloadInVariance'] = $false
                            $state['CurrentClassDeferredObligations'] = $recheckObs
                            Assert-PhpMethodSignature $chk.Implementation $chk.Required $chk.Context $chk.ChildClass $true $chk.RequiredSelfOverride
                            if ($recheckObs.Count -gt 0) {
                                $foundUntried = $false
                                foreach ($rcOb in $recheckObs) {
                                    foreach ($rnc in $rcOb.NeededClasses) {
                                        if (-not $ob.TriedClasses.Contains($rnc) -and -not $state.Classes.ContainsKey($rnc) -and -not $state.Interfaces.ContainsKey($rnc) -and -not $state.UnlinkedClasses.ContainsKey($rnc)) {
                                            if ($ob.NeededClasses -notcontains $rnc) { [void]$ob.NeededClasses.Add($rnc) }
                                            $foundUntried = $true
                                        }
                                    }
                                }
                                if ($foundUntried) {
                                    $addedNewDep = $true
                                    break
                                }
                                $state['DeferVarianceChecks'] = $false
                                $state['NoAutoloadInVariance'] = $true
                                $state['CurrentClassDeferredObligations'] = $null
                                Assert-PhpMethodSignature $chk.Implementation $chk.Required $chk.Context $chk.ChildClass $true $chk.RequiredSelfOverride
                            }
                            $ob.Checks.RemoveAt(0)
                        }
                    } finally {
                        $state['DeferVarianceChecks'] = $prevDefer
                        $state['NoAutoloadInVariance'] = $prevNoAuto
                        $state['CurrentClassDeferredObligations'] = $prevCurObs
                    }
                    if (-not $addedNewDep -and $ob.Checks.Count -eq 0) {
                        $state.DelayedVarianceObligations.RemoveAt($oi)
                    }
                    $progressed = $true
                    break
                }
                if (-not $progressed) { break }
            }
            } finally {
                $state['InVarianceResolveDepth'] = $prevResDepth
            }
        }
        function Assert-PhpClassConstantInheritance([string]$childOwner, [string]$constName, [string]$childType, $parentConst, [string]$fallbackParentOwner, [long]$errLine) {
            if ($null -eq $parentConst -or -not $parentConst.PSObject.Properties['TypeName']) { return }
            $pType = [string]$parentConst.TypeName
            if ([string]::IsNullOrEmpty($pType)) { return }
            $pOwner = if ($parentConst.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$parentConst.Owner)) { [string]$parentConst.Owner } else { $fallbackParentOwner }
            if ([string]::IsNullOrEmpty($childType) -or -not (Test-PhpTypeIsSubtype $childType $pType $childOwner $pOwner $childOwner)) {
                Throw-PhpStrictCompileError ('Type of ' + (Format-PhpClassDisplayName $childOwner) + '::' + $constName + ' must be compatible with ' + (Format-PhpClassDisplayName $pOwner) + '::' + $constName + ' of type ' + (Get-PhpDeclaredTypeDisplay $pType)) $errLine
            }
        }
        function Assert-PhpLiteralClassConstantValue([string]$ownerName, [string]$constName, [string]$typeName, $valueExpr, [long]$errLine) {
            if ($state.ParsingInternalPrelude -or [string]::IsNullOrEmpty($typeName) -or $null -eq $valueExpr) { return }
            if (-not $valueExpr.PSObject.Properties['Kind']) { return }
            $litVal = $null
            if ($valueExpr.Kind -ceq 'literal') {
                $litVal = $valueExpr.Value
            } elseif ($valueExpr.Kind -ceq 'double_string') {
                try {
                    $litVal = Invoke-PhpExpr $valueExpr
                } catch {
                    $tErr = Get-PhpThrown $_
                    if ($null -ne $tErr) { Remove-PhpCaughtThrown $_ }
                    return
                }
            } else {
                return
            }
            try {
                [void](Convert-PhpTypedValue $litVal $typeName ('class constant ' + $ownerName + '::' + $constName) $true)
            } catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                $thrown = Get-PhpThrown $_
                if ($null -ne $thrown) { Remove-PhpCaughtThrown $_ }
                Throw-PhpStrictCompileError ('Cannot use ' + (Get-PhpBuiltinTypeName $litVal) + ' as value for class constant ' + (Format-PhpClassDisplayName $ownerName) + '::' + $constName + ' of type ' + (Get-PhpDeclaredTypeDisplay $typeName)) $errLine
            }
        }
        function Assert-PhpRefCellIncDecOverflow($cell, [string]$op) {
            if (-not (Is-PhpRefCell $cell)) { return }
            if (-not ($cell.PSObject.Properties['TypedTargets'] -and $null -ne $cell.TypedTargets -and $cell.TypedTargets.Count -gt 0)) { return }
            $verb = if ($op -ceq '++') { 'increment' } else { 'decrement' }
            $bound = if ($op -ceq '++') { 'maximal' } else { 'minimal' }
            for ($ti = $cell.TypedTargets.Count - 1; $ti -ge 0; $ti--) {
                $tt = $cell.TypedTargets[$ti]
                $stillBound = if ($tt.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                    $tt.Store.Contains($tt.Key) -and [object]::ReferenceEquals($tt.Store[$tt.Key], $cell)
                } else {
                    $tt.Store.ContainsKey($tt.Key) -and [object]::ReferenceEquals($tt.Store[$tt.Key], $cell)
                }
                if (-not $stillBound) {
                    $cell.TypedTargets.RemoveAt($ti)
                    continue
                }
                if (-not (Test-PhpTypeSpecAcceptsFloat ([string]$tt.Declared.TypeName))) {
                    Throw-PhpError 'TypeError' ('Cannot ' + $verb + ' a reference held by property ' + (Format-PhpClassDisplayName ([string]$tt.Declared.Owner)) + '::$' + [string]$tt.Declared.Name + ' of type ' + (Get-PhpDeclaredTypeDisplay ([string]$tt.Declared.TypeName)) + ' past its ' + $bound + ' value')
                }
            }
        }
        function Assert-PhpTargetIncDecOverflow($updTarget, [string]$op) {
            if ($null -eq $updTarget) { return }
            $verb = if ($op -ceq '++') { 'increment' } else { 'decrement' }
            $bound = if ($op -ceq '++') { 'maximal' } else { 'minimal' }
            if ($updTarget.Kind -in @('variable','dynamic_variable')) {
                $vName = if ($updTarget.Kind -ceq 'variable') { $updTarget.Name } else { Resolve-PhpDynamicVariableName $updTarget }
                $vSlot = Get-PhpVariableSlot $vName
                if ($vSlot.Store.ContainsKey($vSlot.Key) -and (Is-PhpRefCell $vSlot.Store[$vSlot.Key])) {
                    Assert-PhpRefCellIncDecOverflow $vSlot.Store[$vSlot.Key] $op
                }
                return
            }
            if ($updTarget.Kind -ceq 'property') {
                $pBase = if ($updTarget.Base.Kind -ceq 'literal') { $updTarget.Base.Value } else { Invoke-PhpExpr $updTarget.Base }
                if (-not (Is-PhpObject $pBase) -or $pBase.Class -eq 'stdClass') { return }
                $pName = Resolve-PhpMemberNodeName $updTarget
                $pDecl = Find-PhpPropertyForScope $pBase.Class $pName $false
                if ($null -eq $pDecl) { return }
                $pReadyBase = Ensure-PhpPropertyTargetReady $pBase $pDecl $pName 'write'
                $pSt = Get-PhpObjectPropertyStorage $pReadyBase $pDecl $pName
                $pPres = if ($pSt.Store -is [System.Collections.Specialized.OrderedDictionary]) { $pSt.Store.Contains($pSt.Key) } else { $pSt.Store.ContainsKey($pSt.Key) }
                if ($pPres -and (Is-PhpRefCell $pSt.Store[$pSt.Key])) {
                    Assert-PhpRefCellIncDecOverflow $pSt.Store[$pSt.Key] $op
                }
                if (-not [string]::IsNullOrEmpty([string]$pDecl.TypeName) -and -not (Test-PhpTypeSpecAcceptsFloat ([string]$pDecl.TypeName))) {
                    Throw-PhpError 'TypeError' ('Cannot ' + $verb + ' property ' + (Format-PhpClassDisplayName ([string]$pDecl.Owner)) + '::$' + $pDecl.Name + ' of type ' + (Get-PhpDeclaredTypeDisplay ([string]$pDecl.TypeName)) + ' past its ' + $bound + ' value')
                }
                return
            }
            if ($updTarget.Kind -ceq 'static_property') {
                $sCls = Resolve-PhpClassNode $updTarget.Base
                $spName = Resolve-PhpMemberNodeName $updTarget
                $spDecl = Find-PhpProperty $sCls $spName $true
                if ($null -eq $spDecl) { return }
                $sSt = if ($state.Traits.ContainsKey($sCls)) {
                    (Resolve-PhpTraitStaticProperty $sCls $spName $true).Store
                } else {
                    $state.Classes[$spDecl.Owner].StaticValues
                }
                if ($null -ne $sSt -and $sSt.ContainsKey($spName) -and (Is-PhpRefCell $sSt[$spName])) {
                    Assert-PhpRefCellIncDecOverflow $sSt[$spName] $op
                }
                if (-not [string]::IsNullOrEmpty([string]$spDecl.TypeName) -and -not (Test-PhpTypeSpecAcceptsFloat ([string]$spDecl.TypeName))) {
                    Throw-PhpError 'TypeError' ('Cannot ' + $verb + ' property ' + (Format-PhpClassDisplayName ([string]$spDecl.Owner)) + '::$' + $spDecl.Name + ' of type ' + (Get-PhpDeclaredTypeDisplay ([string]$spDecl.TypeName)) + ' past its ' + $bound + ' value')
                }
                return
            }
            if ($updTarget.Kind -ceq 'index' -and $null -ne $updTarget.Key) {
                $baseArr = if ($updTarget.Base.Kind -ceq 'literal') { $updTarget.Base.Value } else { Invoke-PhpExpr $updTarget.Base }
                if (Is-PhpArray $baseArr) {
                    $kVal = if ($updTarget.Key.Kind -ceq 'literal') { $updTarget.Key.Value } else { Invoke-PhpExpr $updTarget.Key }
                    $tKey = To-PhpKey $kVal
                    if ($baseArr.Items.Contains($tKey) -and (Is-PhpRefCell $baseArr.Items[$tKey])) {
                        Assert-PhpRefCellIncDecOverflow $baseArr.Items[$tKey] $op
                    }
                }
                return
            }
        }
        function Test-PhpInstanceOf([string]$actual, [string]$target) {
            if ($state.ClassAliases.ContainsKey($actual)) { $actual = $state.ClassAliases[$actual] }
            if ($state.ClassAliases.ContainsKey($target)) { $target = $state.ClassAliases[$target] }
            if ((Test-PhpNameEqual $actual $target)) { return $true }
            if ($state.Classes.ContainsKey($actual) -and
                $state.Classes[$actual].PSObject.Properties['Enum'] -and
                $state.Classes[$actual].Enum) {
                if ((Test-PhpNameEqual $target 'UnitEnum')) { return $true }
                if ((Test-PhpNameEqual $target 'BackedEnum')) {
                    return ($null -ne $state.Classes[$actual].BackingType)
                }
            }
            if ($actual -eq 'stdClass') { return $false }
            foreach ($cls in (Get-PhpClassChain $actual)) {
                if ((Test-PhpNameEqual $cls.Name $target)) { return $true }
            }
            if ((Test-PhpNameEqual $target 'Stringable') -or $state.Interfaces.ContainsKey($target)) {
                return (Test-PhpImplements $actual $target)
            }
            return $false
        }
        function Find-PhpMethod([string]$className, [string]$methodName) {
            foreach ($cls in (Get-PhpClassChain $className)) {
                if ($cls.Methods.ContainsKey($methodName)) {
                    return $cls.Methods[$methodName]
                }
            }
            throw "ALL PHP: Undefined method '$methodName'"
        }
        function Find-OptionalPhpMethod([string]$className, [string]$methodName) {
            if ($className -eq 'stdClass') { return $null }
            try { return (Find-PhpMethod $className $methodName) }
            catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                if ($_.Exception.Message -notlike 'ALL PHP: Undefined method*') { throw }
                return $null
            }
        }
        function Find-OptionalPhpMethodForScope([string]$className, [string]$methodName) {
            if ($className -eq 'stdClass') { return $null }
            if ($null -ne $state.ClassContext -and $state.Classes.ContainsKey($state.ClassContext) -and
                (Test-PhpInstanceOf $className $state.ClassContext)) {
                $ctxCls = $state.Classes[$state.ClassContext]
                if ($ctxCls.Methods.ContainsKey($methodName)) {
                    $ctxMethod = $ctxCls.Methods[$methodName]
                    if ($ctxMethod.Visibility -ceq 'private') {
                        return $ctxMethod
                    }
                }
            }
            $found = Find-OptionalPhpMethod $className $methodName
            if ($null -ne $found -and $found.Visibility -ceq 'private' -and
                -not (Test-PhpNameEqual $found.Owner $className) -and
                ($null -eq $state.ClassContext -or -not (Test-PhpNameEqual $state.ClassContext $found.Owner))) {
                return $null
            }
            return $found
        }
        function Find-PhpProperty([string]$className, [string]$propertyName, [bool]$staticOnly) {
            foreach ($cls in (Get-PhpClassChain $className)) {
                foreach ($prop in $cls.Properties) {
                    if ((Test-PhpRawNameEqual $prop.Name $propertyName) -and [bool]$prop.Static -eq $staticOnly) {
                        return $prop
                    }
                }
            }
            return $null
        }
        function Find-PhpPropertyForScope([string]$className, [string]$propertyName, [bool]$staticOnly) {
            if ($null -ne $state.ClassContext -and
                $state.Classes.ContainsKey($state.ClassContext) -and
                (Test-PhpInstanceOf $className $state.ClassContext)) {
                foreach ($prop in $state.Classes[$state.ClassContext].Properties) {
                    if (([bool]$prop.Static -eq $staticOnly) -and $prop.Visibility -eq 'private' -and (Test-PhpRawNameEqual $prop.Name $propertyName)) {
                        return $prop
                    }
                }
            }
            $found = Find-PhpProperty $className $propertyName $staticOnly
            if (-not $staticOnly -and $null -ne $found -and $found.Visibility -eq 'private' -and
                -not (Test-PhpNameEqual $found.Owner $className) -and
                ($null -eq $state.ClassContext -or -not (Test-PhpNameEqual $state.ClassContext $found.Owner))) {
                return $null
            }
            return $found
        }
        function Test-PhpPrivateShadowed($chain, [int]$ownerIndex, [string]$propName) {
            for ($j = 0; $j -lt $ownerIndex; $j++) {
                foreach ($cp in $chain[$j].Properties) {
                    if (-not $cp.Static -and (Test-PhpRawNameEqual $cp.Name $propName)) {
                        return $true
                    }
                }
            }
            return $false
        }
        function Get-PhpObjectPropertyStorage($object, $declared, [string]$propName) {
            if ($null -ne $declared -and $declared.Visibility -eq 'private' -and
                $object.PSObject.Properties['PrivateProps'] -and $null -ne $object.PrivateProps) {
                $privKey = $declared.Owner + '::' + $propName
                if (-not (Test-PhpNameEqual $declared.Owner $object.Class) -or $object.PrivateProps.ContainsKey($privKey)) {
                    return [pscustomobject]@{ Store=$object.PrivateProps; Key=$privKey }
                }
            }
            return [pscustomobject]@{ Store=$object.Props; Key=$propName }
        }
        function Resolve-PhpMemberNodeName($node) {
            if ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr) {
                $prevMnNsD = [int]$state['NullsafeChainDepth']
                $state['NullsafeChainDepth'] = 0
                try { return (To-PhpText (Invoke-PhpExpr $node.NameExpr)) }
                finally { $state['NullsafeChainDepth'] = $prevMnNsD }
            }
            return [string]$node.Name
        }
        function Initialize-PhpObjectProperties($object, $chain, [bool]$strictTyped) {
            for ($i = $chain.Count - 1; $i -ge 0; $i--) {
                $prevInitCtx = $state.ClassContext
                $state.ClassContext = [string]$chain[$i].Name
                try {
                    foreach ($prop in $chain[$i].Properties) {
                        if ($prop.Static) { continue }
                        $isVirtProp = Test-PhpPropertyIsVirtual $prop
                        $usePrivStore = ($prop.Visibility -eq 'private' -and ($i -gt 0 -or (Test-PhpPrivateShadowed $chain $i $prop.Name)))
                        if ($isVirtProp) {
                            if (-not $usePrivStore) {
                                $curFullProp = Find-PhpProperty $object.Class $prop.Name $false
                                if ($null -ne $curFullProp -and -not (Test-PhpPropertyIsVirtual $curFullProp) -and $curFullProp.Visibility -ne 'private') { continue }
                            }
                            continue
                        }
                        if ($null -eq $prop.Default -and -not [string]::IsNullOrEmpty([string]$prop.TypeName)) {
                            if (-not $usePrivStore -and $object.Props.ContainsKey($prop.Name)) {
                                [void]$object.Props.Remove($prop.Name)
                            }
                            continue
                        }
                        $val = $null
                        if ($null -ne $prop.Default) {
                            $prevPropConst = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
                            $oldInitProp = $state.CurrentPropertyName
                            $state.CurrentPropertyName = [string]$prop.Name
                            $state['InConstExpr'] = $true
                            try {
                                $val = Invoke-PhpExpr $prop.Default
                            } catch {
                                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                                $propThrown = Get-PhpThrown $_
                                if ($null -ne $propThrown) {
                                    $oldTraceArr = Get-PhpThrowablePrivateProp $propThrown 'trace'
                                    $newTraceArr = New-PhpArray
                                    $ceEntry = New-PhpArray
                                    Set-PhpArrayItem $ceEntry 'file' (To-PhpBytes ([string]$state.ScriptName)) $false
                                    Set-PhpArrayItem $ceEntry 'line' ([long]$state.Line) $false
                                    Set-PhpArrayItem $ceEntry 'function' (To-PhpBytes '[constant expression]') $false
                                    Set-PhpArrayItem $ceEntry 'args' (New-PhpArray) $false
                                    Set-PhpArrayItem $newTraceArr $null $ceEntry $true
                                    if (Is-PhpArray $oldTraceArr) {
                                        foreach ($otk in $oldTraceArr.Items.Keys) {
                                            Set-PhpArrayItem $newTraceArr $null $oldTraceArr.Items[$otk] $true
                                        }
                                    }
                                    Set-PhpThrowablePrivateProp $propThrown 'trace' $newTraceArr
                                }
                                throw
                            } finally {
                                $state['InConstExpr'] = $prevPropConst
                                $state.CurrentPropertyName = $oldInitProp
                            }
                        }
                        $converted = if ($strictTyped) {
                            Convert-PhpTypedValue $val ([string]$prop.TypeName) ('property ' + $prop.Name) $true (New-PhpPropertyTypedContext $prop)
                        } else { $val }
                        if ($usePrivStore -and $object.PSObject.Properties['PrivateProps'] -and $null -ne $object.PrivateProps) {
                            $object.PrivateProps[$prop.Owner + '::' + $prop.Name] = Copy-PhpValue $converted
                        } else {
                            $object.Props[$prop.Name] = Copy-PhpValue $converted
                        }
                    }
                } finally {
                    $state.ClassContext = $prevInitCtx
                }
            }
        }
        function Test-PhpVisibilityAllowed([string]$visibility, [string]$owner, [string]$memberKind = 'property', [string]$memberName = '') {
            if ($visibility -eq 'public') { return $true }
            if ([string]::IsNullOrEmpty([string]$state.ClassContext)) { return $false }
            if ($visibility -eq 'private') { return (Test-PhpNameEqual $state.ClassContext $owner) }
            if ($visibility -eq 'protected') {
                if ((Test-PhpInstanceOf $state.ClassContext $owner) -or (Test-PhpInstanceOf $owner $state.ClassContext)) { return $true }
                if ($memberKind -eq 'method' -and -not [string]::IsNullOrEmpty($memberName) -and $memberName -ine '__construct' -and $state.Classes.ContainsKey($state.ClassContext)) {
                    foreach ($anc in (Get-PhpClassChain $state.ClassContext)) {
                        if ($anc.Methods.ContainsKey($memberName) -and $anc.Methods[$memberName].Visibility -in @('protected','public') -and (Test-PhpInstanceOf $owner $anc.Name)) {
                            return $true
                        }
                    }
                }
                if ($memberKind -eq 'property' -and -not [string]::IsNullOrEmpty($memberName) -and $state.Classes.ContainsKey($state.ClassContext)) {
                    foreach ($anc in (Get-PhpClassChain $state.ClassContext)) {
                        if (-not (Test-PhpInstanceOf $owner $anc.Name)) { continue }
                        foreach ($ap in $anc.Properties) {
                            if (-not $ap.Static -and (Test-PhpRawNameEqual $ap.Name $memberName) -and $ap.Visibility -in @('protected','public')) {
                                return $true
                            }
                        }
                    }
                }
                return $false
            }
            return $true
        }
        function Assert-PhpVisibility([string]$visibility, [string]$owner, [string]$memberKind = 'property', [string]$memberName = '', [string]$receiverClass = '', [bool]$useReceiverAlways = $false) {
            if (Test-PhpVisibilityAllowed $visibility $owner $memberKind $memberName) { return }
            $legacy = 'ALL PHP: Cannot access ' + $visibility + ' member'
            $scope = if ([string]::IsNullOrEmpty([string]$state.ClassContext)) { 'global scope' } else { 'scope ' + $state.ClassContext }
            if ($memberKind -eq 'method' -and -not [string]::IsNullOrEmpty($memberName)) {
                if ($memberName -iin @('__construct','__destruct')) {
                    $msg = 'Call to ' + $visibility + ' ' + (Format-PhpClassDisplayName $owner) + '::' + $memberName + '() from ' + $scope
                } else {
                    $msg = 'Call to ' + $visibility + ' method ' + (Format-PhpClassDisplayName $owner) + '::' + $memberName + '() from ' + $scope
                }
            } elseif ($memberKind -eq 'property' -and -not [string]::IsNullOrEmpty($memberName)) {
                $propCls = if (($useReceiverAlways -or $visibility -ceq 'protected') -and -not [string]::IsNullOrEmpty($receiverClass)) { Format-PhpClassDisplayName $receiverClass } else { Format-PhpClassDisplayName $owner }
                $msg = 'Cannot access ' + $visibility + ' property ' + $propCls + '::$' + $memberName
            } elseif ($memberKind -eq 'constant' -and -not [string]::IsNullOrEmpty($memberName)) {
                $msg = 'Cannot access ' + $visibility + ' constant ' + $owner + '::' + $memberName
            } else {
                $msg = 'Cannot access ' + $visibility + ' member of class ' + $owner
            }
            Throw-PhpError 'Error' $msg $legacy
        }
        function Test-PhpSetVisibilityAllowed($declared) {
            if ($null -eq $declared) { return $true }
            $setVis = ''
            if ($declared.PSObject.Properties['SetVisibility'] -and -not [string]::IsNullOrEmpty([string]$declared.SetVisibility)) {
                $setVis = [string]$declared.SetVisibility
            } elseif ([bool]$declared.Readonly -and ($isCli -or $PhpDiagnostics)) {
                $setVis = 'protected'
            } else {
                return $true
            }
            if ($setVis -ceq 'public') { return $true }
            if ([string]::IsNullOrEmpty([string]$state.ClassContext)) { return $false }
            $owner = [string]$declared.Owner
            if ($setVis -ceq 'private') {
                return (Test-PhpNameEqual $state.ClassContext $owner)
            }
            if ($setVis -ceq 'protected') {
                if ((Test-PhpInstanceOf $state.ClassContext $owner) -or
                    (Test-PhpInstanceOf $owner $state.ClassContext)) { return $true }
                if ($state.Classes.ContainsKey($state.ClassContext)) {
                    foreach ($anc in (Get-PhpClassChain $state.ClassContext)) {
                        if (-not (Test-PhpInstanceOf $owner $anc.Name)) { continue }
                        foreach ($ap in $anc.Properties) {
                            if (-not $ap.Static -and (Test-PhpRawNameEqual $ap.Name $declared.Name) -and $ap.Visibility -in @('protected','public')) {
                                return $true
                            }
                        }
                    }
                }
                return $false
            }
            return $true
        }
        function Assert-PhpSetVisibility($declared, [string]$action = 'modify') {
            if (Test-PhpSetVisibilityAllowed $declared) { return }
            $setVis = if ($declared.PSObject.Properties['SetVisibility'] -and -not [string]::IsNullOrEmpty([string]$declared.SetVisibility)) {
                [string]$declared.SetVisibility
            } elseif ([bool]$declared.Readonly) {
                'protected'
            } else { 'public' }
            $owner = [string]$declared.Owner
            $verb = if ($action -ceq 'indirect') { 'indirectly modify' } elseif ($action -ceq 'unset') { 'unset' } else { 'modify' }
            $roText = if ([bool]$declared.Readonly -and $setVis -ceq 'protected') { ' readonly' } else { '' }
            $legacy = if ([bool]$declared.Readonly) { "ALL PHP: Cannot initialize readonly property '$($declared.Name)' outside its declaring class" } else { '' }
            $scopeText = if ([string]::IsNullOrEmpty([string]$state.ClassContext)) { 'global scope' } else { 'scope ' + $state.ClassContext }
            Throw-PhpError 'Error' ('Cannot ' + $verb + ' ' + $setVis + '(set)' + $roText + ' property ' + $owner + '::$' + $declared.Name + ' from ' + $scopeText) $legacy
        }
        function Ensure-PhpClassStaticsInitialized([string]$className) {
            if ([string]::IsNullOrEmpty($className) -or -not $state.Classes.ContainsKey($className)) { return }
            $chain = Get-PhpClassChain $className
            for ($ci = $chain.Count - 1; $ci -ge 0; $ci--) {
                $cls = $chain[$ci]
                if ($cls.PSObject.Properties['StaticsNeedRuntimeInit'] -and [bool]$cls.StaticsNeedRuntimeInit) {
                    $cls.StaticsNeedRuntimeInit = $false
                    $prevCtx = $state.ClassContext
                    $state.ClassContext = [string]$cls.Name
                    try {
                        foreach ($prop in $cls.Properties) {
                            if (-not $prop.Static) { continue }
                            if ($null -eq $prop.Default -and -not [string]::IsNullOrEmpty([string]$prop.TypeName)) { continue }
                            $defVal = if ($null -ne $prop.Default) {
                                $prevStConst = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
                                $stConstFrame = [pscustomobject]@{ Name='[constant expression]'; Line=$state.Line; SourcePath=$state.ScriptName; Args=@(); IsInternalCallback=$false }
                                [void]$state.CallStack.Add($stConstFrame)
                                $prevStScript = $state.ScriptName
                                $prevStLine = $state.Line
                                if ($cls.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$cls.SourcePath)) {
                                    $state.ScriptName = [string]$cls.SourcePath
                                }
                                if ($prop.PSObject.Properties['DefinitionLine'] -and $null -ne $prop.DefinitionLine -and [long]$prop.DefinitionLine -gt 0) {
                                    $state.Line = [long]$prop.DefinitionLine
                                }
                                $state['InConstExpr'] = $true
                                try { Invoke-PhpExpr $prop.Default }
                                finally {
                                    $state.ScriptName = $prevStScript
                                    $state.Line = $prevStLine
                                    $state['InConstExpr'] = $prevStConst
                                    if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                                }
                            } else { $null }
                            $cls.StaticValues[$prop.Name] = Copy-PhpValue (Convert-PhpTypedValue $defVal ([string]$prop.TypeName) ('property ' + $prop.Name) $true (New-PhpPropertyTypedContext $prop))
                        }
                    } finally {
                        $state.ClassContext = $prevCtx
                    }
                }
            }
        }
        function Resolve-PhpTraitStaticProperty([string]$klass, [string]$sPropName, [bool]$emitDep = $true) {
            $trObj = $state.Traits[$klass]
            $trRealName = [string]$trObj.Name
            $trProp = $null
            foreach ($tp in @($trObj.Properties)) {
                if ((Test-PhpRawNameEqual $tp.Name $sPropName) -and [bool]$tp.Static) { $trProp = $tp; break }
            }
            if ($null -eq $trProp) {
                Throw-PhpError 'Error' ('Access to undeclared static property ' + (Format-PhpClassDisplayName $trRealName) + '::$' + $sPropName) "ALL PHP: Undefined static property '$sPropName'"
            }
            if ($emitDep) {
                Write-PhpDiagnostic 8192 ('Accessing static trait property ' + (Format-PhpClassDisplayName $trRealName) + '::$' + $sPropName + ' is deprecated, it should only be accessed on a class using the trait')
            }
            Assert-PhpVisibility $trProp.Visibility $trRealName 'property' $sPropName $trRealName $true
            if (-not $trObj.PSObject.Properties['StaticValues'] -or $null -eq $trObj.StaticValues) {
                $trStatDict = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                $trObj | Add-Member -NotePropertyName StaticValues -NotePropertyValue $trStatDict -Force
            }
            return [pscustomobject]@{ Trait=$trObj; RealName=$trRealName; Prop=$trProp; Store=$trObj.StaticValues }
        }
        function Get-PhpStaticProperty($node) {
            if ($null -ne $node.Base -and $node.Base.Kind -cne 'class_name') {
                $baseClsVal = Invoke-PhpChainBaseExpr $node.Base
                if ([object]::ReferenceEquals($baseClsVal, $script:ALLPhpNullsafeSentinel)) { return (Return-PhpNullsafeShortCircuit) }
                $prevSpNsD = [int]$state['NullsafeChainDepth']
                $state['NullsafeChainDepth'] = 0
                try { $klass = Resolve-PhpClassRef $baseClsVal }
                finally { $state['NullsafeChainDepth'] = $prevSpNsD }
            } else {
                $klass = Resolve-PhpClass ([string]$node.Base.Name)
            }
            if ($phpPreludeTriggers.Contains($klass)) { Ensure-PhpPrelude }
            if ($state.Traits.ContainsKey($klass)) {
                $sPropName = Resolve-PhpMemberNodeName $node
                $trInfo = Resolve-PhpTraitStaticProperty $klass $sPropName $true
                $trStore = $trInfo.Store; $trProp = $trInfo.Prop; $trRealName = $trInfo.RealName
                if (-not $trStore.ContainsKey($sPropName)) {
                    if ($null -eq $trProp.Default -and -not [string]::IsNullOrEmpty([string]$trProp.TypeName)) {
                        Throw-PhpError 'Error' ('Typed static property ' + (Format-PhpClassDisplayName $trRealName) + '::$' + $sPropName + ' must not be accessed before initialization') "ALL PHP: Typed static property '$sPropName' must not be accessed before initialization"
                    }
                    $trDefVal = if ($null -ne $trProp.Default) { Evaluate-PhpTraitConstExpr $trProp.Default $trRealName } else { $null }
                    $trStore[$sPropName] = Copy-PhpValue $trDefVal
                } elseif (Test-PhpTypedCellUninitialized $trStore[$sPropName] $trStore $sPropName) {
                    Throw-PhpError 'Error' ('Typed static property ' + (Format-PhpClassDisplayName $trRealName) + '::$' + $sPropName + ' must not be accessed before initialization') "ALL PHP: Typed static property '$sPropName' must not be accessed before initialization"
                }
                $trRes = $trStore[$sPropName]
                if (Is-PhpRefCell $trRes) { return $trRes.Value }
                return $trRes
            }
            if ($state.Classes.ContainsKey($klass)) { $klass = [string]$state.Classes[$klass].Name }
            $prevSpMemD = [int]$state['NullsafeChainDepth']
            $state['NullsafeChainDepth'] = 0
            try {
                $sPropName = Resolve-PhpMemberNodeName $node
            $prop = Find-PhpProperty $klass $sPropName $true
            if ($null -eq $prop) {
                Throw-PhpError 'Error' ('Access to undeclared static property ' + (Format-PhpClassDisplayName $klass) + '::$' + $sPropName) "ALL PHP: Undefined static property '$sPropName'"
            }
            Ensure-PhpClassStaticsInitialized ([string]$prop.Owner)
            Assert-PhpVisibility $prop.Visibility $prop.Owner 'property' $sPropName $klass $true
            $store=$state.Classes[$prop.Owner].StaticValues
            if (-not $store.ContainsKey($sPropName) -or (Test-PhpTypedCellUninitialized $store[$sPropName] $store $sPropName)) {
                Throw-PhpError 'Error' ('Typed static property ' + (Format-PhpClassDisplayName $prop.Owner) + '::$' + $sPropName + ' must not be accessed before initialization') "ALL PHP: Typed static property '$sPropName' must not be accessed before initialization"
            }
            $result = $store[$sPropName]
            if (Is-PhpRefCell $result) { return $result.Value }
            return $result
            } finally {
                $state['NullsafeChainDepth'] = $prevSpMemD
            }
        }
        function Set-PhpStaticProperty($node, $value, $AssignmentResult = $null) {
            $klass = Resolve-PhpClassNode $node.Base
            if ($phpPreludeTriggers.Contains($klass)) { Ensure-PhpPrelude }
            if ($state.Traits.ContainsKey($klass)) {
                $sPropName = Resolve-PhpMemberNodeName $node
                $trInfo = Resolve-PhpTraitStaticProperty $klass $sPropName $true
                $trProp = $trInfo.Prop; $trStore = $trInfo.Store
                Assert-PhpSetVisibility $trProp 'modify'
                $strictHere = ([bool](Get-PhpDirectCallPolicy).ArgumentStrict)
                $prevInTrStatic = ($state.ContainsKey('InTraitStaticTypeCheck') -and [bool]$state['InTraitStaticTypeCheck'])
                $state['InTraitStaticTypeCheck'] = $true
                try {
                    $typedVal = Convert-PhpTypedValue $value ([string]$trProp.TypeName) ('property ' + $sPropName) $strictHere (New-PhpPropertyTypedContext $trProp)
                } finally {
                    $state['InTraitStaticTypeCheck'] = $prevInTrStatic
                }
                if ($trStore.ContainsKey($sPropName) -and (Is-PhpRefCell $trStore[$sPropName])) {
                    $oldTrCellVal = $trStore[$sPropName].Value
                    Set-PhpRefCellValue $trStore[$sPropName] $typedVal $strictHere
                    Try-PhpDestructUnsetValue $oldTrCellVal
                } else {
                    $hasOldTrVal = $trStore.ContainsKey($sPropName)
                    $oldTrVal = if ($hasOldTrVal) { $trStore[$sPropName] } else { $null }
                    $trStore[$sPropName] = Copy-PhpValue $typedVal
                    if ($hasOldTrVal) { Try-PhpDestructUnsetValue $oldTrVal }
                }
                if ($null -ne $AssignmentResult) {
                    $AssignmentResult | Add-Member -NotePropertyName HasValue -NotePropertyValue $true -Force
                    $AssignmentResult.Value = $typedVal
                }
                return
            }
            if ($state.Classes.ContainsKey($klass)) { $klass = [string]$state.Classes[$klass].Name }
            $sPropName = Resolve-PhpMemberNodeName $node
            $prop = Find-PhpProperty $klass $sPropName $true
            if ($null -eq $prop) {
                Throw-PhpError 'Error' ('Access to undeclared static property ' + (Format-PhpClassDisplayName $klass) + '::$' + $sPropName) "ALL PHP: Undefined static property '$sPropName'"
            }
            Ensure-PhpClassStaticsInitialized ([string]$prop.Owner)
            Assert-PhpVisibility $prop.Visibility $prop.Owner 'property' $sPropName $klass $true
            Assert-PhpSetVisibility $prop 'modify'
            $store = $state.Classes[$prop.Owner].StaticValues
            $strictHere = ([bool](Get-PhpDirectCallPolicy).ArgumentStrict)
            $prevClsStaticCtx = $state.ClassContext
            $state.ClassContext = [string]$prop.Owner
            try {
                $value=Convert-PhpTypedValue $value ([string]$prop.TypeName) ('property ' + $sPropName) $strictHere (New-PhpPropertyTypedContext $prop)
            } finally {
                $state.ClassContext = $prevClsStaticCtx
            }
            if ($store.ContainsKey($sPropName) -and (Is-PhpRefCell $store[$sPropName])) {
                $oldClsCellVal = $store[$sPropName].Value
                Set-PhpRefCellValue $store[$sPropName] $value $strictHere
                Try-PhpDestructUnsetValue $oldClsCellVal
            } else {
                $hasOldClsVal = $store.ContainsKey($sPropName)
                $oldClsVal = if ($hasOldClsVal) { $store[$sPropName] } else { $null }
                $store[$sPropName] = Copy-PhpValue $value
                if ($hasOldClsVal) { Try-PhpDestructUnsetValue $oldClsVal }
            }
            if ($null -ne $AssignmentResult) {
                $AssignmentResult | Add-Member -NotePropertyName HasValue -NotePropertyValue $true -Force
                $AssignmentResult.Value = $value
            }
        }
        function Resolve-PhpDynamicVariableName($node) {
            $prevDvNsD = [int]$state['NullsafeChainDepth']
            $state['NullsafeChainDepth'] = 0
            try { $value = Invoke-PhpExpr $node.NameExpr }
            finally { $state['NullsafeChainDepth'] = $prevDvNsD }
            if ($null -eq $value) { return '' }
            if (-not (Is-PhpStringValue $value) -and -not (Is-PhpNum $value) -and
                $value -isnot [bool] -and -not (Is-PhpObject $value)) {
                throw 'ALL PHP: Invalid dynamic variable name type'
            }
            $name=Get-PhpHostText (To-PhpBytes $value)
            return $name
        }
        function Invoke-PhpPropertyHook($object, $declared, [string]$mode, $value=$null, [bool]$byRefContext=$false) {
            $hook=if ($mode -ceq 'get') { $declared.GetHook } else { $declared.SetHook }
            if ($null -eq $hook) { throw 'ALL PHP: Missing property hook' }
            $hookKey = Get-PhpPropertyHookKey $object ([string]$declared.Name)
            if (-not $state.PropertyHookActive.Add($hookKey)) {
                throw 'ALL PHP: Recursive property hook invocation'
            }
            try {
                $parameters=@()
                if ($mode -ceq 'set') {
                    if ($null -ne $hook.Params -and $hook.Params.Count -eq 1) {
                        $parameters=@($hook.Params)
                    } else {
                        $parameters=@([pscustomobject]@{
                            Name='value'; Default=$null; TypeName=([string]$declared.TypeName); ByRef=$false
                            Variadic=$false; Promoted=$false
                        })
                    }
                }
                $hookRetByRef = ($mode -ceq 'get' -and $hook.PSObject.Properties['ReturnByRef'] -and [bool]$hook.ReturnByRef)
                $hookOwner = if ($hook.PSObject.Properties['HookOwner'] -and -not [string]::IsNullOrEmpty([string]$hook.HookOwner)) { [string]$hook.HookOwner } else { [string]$declared.Owner }
                $hookTraitOwner = if ($hook.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$hook.TraitOwner)) { [string]$hook.TraitOwner } else { '' }
                $hookIsGen = ($hook.PSObject.Properties['IsGenerator'] -and [bool]$hook.IsGenerator)
                $hookAttrs = if ($hook.PSObject.Properties['Attributes'] -and $null -ne $hook.Attributes) { @($hook.Attributes) } else { @() }
                $hookDefinition=[pscustomobject]@{
                    Name=('$' + $declared.Name + '::' + $mode)
                    Abstract=$false; ReturnByRef=$hookRetByRef; ReturnType=$(if($mode-ceq'get'){[string]$declared.TypeName}else{''})
                    StrictSourceUnit=(Get-PhpDefinitionUnit $hook);DefinitionLine=$hook.DefinitionLine
                    TypedDisplayName=($hookOwner+'::$'+[string]$declared.Name+'::'+$mode)
                    TraitOwner=$hookTraitOwner; IsGenerator=$hookIsGen; Attributes=$hookAttrs
                    PropertyHookName=([string]$declared.Name); PropertyHookKey=$hookKey
                    Params=$parameters; Body=$hook.Body; Expr=$hook.Expr
                }
                if ($mode -ceq 'get') { $callArgs = [object[]]@() } else { $callArgs = [object[]]@(,$value) }
                $result=Invoke-PhpCallable $hookDefinition $callArgs $object $hookOwner $null $byRefContext
                if ($mode -ceq 'get') {
                    return $result
                }
                if ($hook.Arrow) {
                    # PHP expression-bodied setter writes the expression result
                    # into the backing storage. Within its own hook, access to
                    # this property bypasses the hook (same as PHP).
                    $target=[pscustomobject]@{
                        Kind='property'; Base=[pscustomobject]@{Kind='literal';Value=$object}
                        Name=$declared.Name; NullSafe=$false
                    }
                    $oldHookUnit=$state.ActiveSourceUnit
                    try{$state.ActiveSourceUnit=Get-PhpDefinitionUnit $hook;Set-LValue $target $result '='}
                    finally{$state.ActiveSourceUnit=$oldHookUnit}
                }
                return $null
            } finally {
                [void]$state.PropertyHookActive.Remove($hookKey)
            }
        }
        # isset/empty container reads are quiet, but offset expressions are normal
        # expressions. Keep that distinction explicit rather than incrementing
        # QuietDepth around a complete dimension expression.
        function Get-PhpCliQuietPath($node, [bool]$FetchLeafValue = $true, [bool]$IsIssetEmptyLeaf = $false) {
            $missing = [pscustomobject]@{ Found=$false; Value=$null; ShortCircuited=$false }
            if ($node.Kind -ceq 'refcell_target') {
                return [pscustomobject]@{ Found=$true; Value=$node.Cell.Value; ShortCircuited=$false }
            }
            if ($node.Kind -in @('variable','dynamic_variable')) {
                $name = if ($node.Kind -ceq 'variable') { $node.Name } else { Resolve-PhpDynamicVariableName $node }
                $slot = Get-PhpVariableSlot $name
                if (-not $slot.Store.ContainsKey($slot.Key)) { return $missing }
                $value = $slot.Store[$slot.Key]
                if (Is-PhpRefCell $value) { $value = $value.Value }
                return [pscustomobject]@{ Found=$true; Value=$value; ShortCircuited=$false }
            }
            if ($node.Kind -ceq 'index') {
                if ($null -eq $node.Key) { Throw-PhpRuntimeFatalError 'Cannot use [] for reading' 'ALL PHP: Cannot read an empty [] index' }
                if ($node.Base.Kind -ceq 'variable' -and $node.Base.Name -ceq 'this' -and -not $state.Vars.ContainsKey('this')) {
                    Throw-PhpError 'Error' 'Using $this when not in object context' 'ALL PHP: Using $this when not in object context'
                }
                if ($node.Base.Kind -eq 'variable' -and $node.Base.Name -ceq 'GLOBALS') {
                    $gKey = Get-PhpHostText (To-PhpBytes (Invoke-PhpExpr $node.Key))
                    if (-not $state.Globals.ContainsKey($gKey)) { return $missing }
                    $gVal = $state.Globals[$gKey]
                    if (Is-PhpRefCell $gVal) { $gVal = $gVal.Value }
                    return [pscustomobject]@{ Found=$true; Value=$gVal; ShortCircuited=$false }
                }
                $container = Get-PhpCliQuietPath $node.Base $true $false
                if ($container.ShortCircuited) { return $container }
                # Evaluate even if a parent variable/offset is absent. Undefined
                # key variables, user callbacks, throws and exit retain normal
                # evaluation/diagnostic semantics, in source order.
                $prevQKey = $state.QuietDepth
                $state.QuietDepth = 0
                try { $key = Invoke-PhpExpr $node.Key } finally { $state.QuietDepth = $prevQKey }
                if (-not $container.Found -or $null -eq $container.Value) { return $missing }
                if ((Is-PhpObject $container.Value)) {
                    if (Test-PhpSxeObject $container.Value) {
                        if (-not (Test-PhpSxeIndexExists $container.Value $key)) { return $missing }
                        $sxIVal = if ($FetchLeafValue) { Get-PhpSxeIndexValue $container.Value $key } else { $true }
                        return [pscustomobject]@{ Found=$true; Value=$sxIVal; ShortCircuited=$false }
                    }
                    if ($state.PreludeLoaded -and (Test-PhpInstanceOf $container.Value.Class 'ArrayAccess')) {
                        if (Test-PhpInstanceOf $container.Value.Class 'ArrayObject') {
                            $oeM = Find-OptionalPhpMethod $container.Value.Class 'offsetExists'
                            $ogM = Find-OptionalPhpMethod $container.Value.Class 'offsetGet'
                            if (($null -eq $oeM -or $oeM.Owner -ieq 'ArrayObject') -and ($null -eq $ogM -or $ogM.Owner -ieq 'ArrayObject')) {
                                if ((Is-PhpArray $key) -or ((Is-PhpObject $key) -and -not ($key.PSObject.Properties['IsPhpResource'] -and [bool]$key.IsPhpResource))) {
                                    Throw-PhpError 'TypeError' ('Cannot access offset of type ' + (Get-PhpBuiltinTypeName $key) + ' in isset or empty')
                                }
                                $ekAo = To-PhpKey $key
                                if (-not $container.Value.ArrayData.Items.Contains($ekAo)) { return $missing }
                                $aoVal = $container.Value.ArrayData.Items[$ekAo]
                                if (Is-PhpRefCell $aoVal) { $aoVal = $aoVal.Value }
                                return [pscustomobject]@{ Found=$true; Value=$aoVal; ShortCircuited=$false }
                            }
                        }
                        $exists = Is-Truthy (Invoke-PhpMethod $container.Value 'offsetExists' @($key))
                        if (-not $exists) { return $missing }
                        $aaVal = if ($FetchLeafValue -or $container.Value.Class -ieq 'WeakMap') { Invoke-PhpMethod $container.Value 'offsetGet' @($key) } else { $true }
                        return [pscustomobject]@{ Found=$true; Value=$aaVal; ShortCircuited=$false }
                    }
                    Throw-PhpError 'Error' ('Cannot use object of type ' + $container.Value.Class + ' as array')
                }
                if (Is-PhpStringValue $container.Value) {
                    $isInvalidStrKey = (Is-PhpArray $key) -or (Is-PhpObject $key) -or ($null -ne $key -and $key -is [pscustomobject] -and $key.PSObject.Properties['IsPhpResource'] -and [bool]$key.IsPhpResource)
                    if ($isInvalidStrKey) {
                        if ($IsIssetEmptyLeaf) { return $missing }
                        $sKeyType = if (Is-PhpArray $key) { 'array' } elseif (Is-PhpObject $key) { $key.Class } else { 'resource' }
                        Throw-PhpError 'TypeError' ('Cannot access offset of type ' + $sKeyType + ' on string')
                    }
                    $strOffset = $null
                    if ($key -is [long]) { $strOffset = $key }
                    elseif ($key -is [bool]) { $strOffset = if ($key) { [long]1 } else { [long]0 } }
                    elseif ($null -eq $key) { $strOffset = [long]0 }
                    elseif ($key -is [double]) {
                        if ($IsIssetEmptyLeaf -and ($isCli -or $PhpDiagnostics)) {
                            if ([double]::IsNaN($key) -or [double]::IsInfinity($key) -or
                                $key -ge 9223372036854775808.0 -or $key -lt -9223372036854775808.0) {
                                Write-PhpDiagnostic 2 ('The float ' + (Format-PhpFloat $key 0) + ' is not representable as an int, cast occurred')
                                Write-PhpDiagnostic 8192 ('Implicit conversion from float ' + (Format-PhpFloat $key 0) + ' to int loses precision')
                            } elseif ([Math]::Truncate($key) -ne $key) {
                                Write-PhpDiagnostic 8192 ('Implicit conversion from float ' + (Format-PhpFloat $key 0) + ' to int loses precision')
                            }
                        }
                        $strOffset = To-PhpInt $key
                    }
                    elseif (Is-PhpStringValue $key) {
                        $parsed = ConvertFrom-PhpNumericString $key $false
                        if ($parsed -is [long]) {
                            $strOffset = $parsed
                        } elseif (-not $IsIssetEmptyLeaf) {
                            $lead = ConvertFrom-PhpNumericString $key $true
                            if ($lead -is [long]) {
                                if ($state.QuietDepth -eq 0) {
                                    $bStr = [AllPhp.ByteValues.PhpByteBuilder]::new()
                                    $bStr.AppendUtf8('Illegal string offset "')
                                    $bStr.Append((To-PhpBytes $key))
                                    $bStr.AppendUtf8('"')
                                    Write-PhpDiagnostic 2 ($bStr.ToPhpBytes())
                                }
                                $strOffset = $lead
                            }
                        }
                    }
                    if ($null -eq $strOffset) { return $missing }
                    $bytes = To-PhpBytes $container.Value
                    if ($strOffset -lt 0) { $strOffset = $bytes.Length + $strOffset }
                    if ($strOffset -lt 0 -or $strOffset -ge $bytes.Length) { return $missing }
                    return [pscustomobject]@{ Found=$true; Value=$bytes.Slice($strOffset, [long]1); ShortCircuited=$false }
                }
                if (-not (Is-PhpArray $container.Value)) { return $missing }
                if ((Is-PhpArray $key) -or ((Is-PhpObject $key) -and -not ($key.PSObject.Properties['IsPhpResource'] -and [bool]$key.IsPhpResource))) {
                    $type = if (Is-PhpArray $key) { 'array' } else { $key.Class }
                    $where = if ($IsIssetEmptyLeaf) { 'in isset or empty' } else { 'on array' }
                    Throw-PhpError 'TypeError' ('Cannot access offset of type ' + $type + ' ' + $where)
                }
                $encoded = To-PhpKey $key
                if ($node.Base.Kind -in @('variable','dynamic_variable') -and ($key -is [double] -or $null -eq $key)) {
                    $recheck = Get-PhpCliQuietPath $node.Base $true $false
                    if (-not $recheck.Found -or -not (Is-PhpArray $recheck.Value)) { return $missing }
                    $container = $recheck
                }
                if (-not $container.Value.Items.Contains($encoded)) { return $missing }
                $value = $container.Value.Items[$encoded]
                if (Is-PhpRefCell $value) { $value=$value.Value }
                return [pscustomobject]@{ Found=$true; Value=$value; ShortCircuited=$false }
            }
            if ($node.Kind -ceq 'static_property') {
                if ($node.Base.Kind -ceq 'class_name') {
                    $spKlass = Resolve-PhpClass ([string]$node.Base.Name)
                } else {
                    $prevSpQ = $state.QuietDepth; $state.QuietDepth = 0
                    try { $spRawCls = Invoke-PhpExpr $node.Base } finally { $state.QuietDepth = $prevSpQ }
                    if (-not (Is-PhpObject $spRawCls) -and -not (Is-PhpStringValue $spRawCls)) {
                        Throw-PhpError 'Error' 'Class name must be a valid object or a string'
                    }
                    $spKlass = Resolve-PhpClassRef $spRawCls
                }
                $spName = Resolve-PhpMemberNodeName $node
                if ($phpPreludeTriggers.Contains($spKlass)) { Ensure-PhpPrelude }
                if (-not $state.Classes.ContainsKey($spKlass)) { [void](Invoke-PhpAutoload $spKlass) }
                if (-not $state.Classes.ContainsKey($spKlass)) { return $missing }
                $spRealCls = [string]$state.Classes[$spKlass].Name
                $spDecl = Find-PhpPropertyForScope $spRealCls $spName $true
                if ($null -eq $spDecl -or -not (Test-PhpVisibilityAllowed $spDecl.Visibility $spDecl.Owner 'property' $spName)) { return $missing }
                Ensure-PhpClassStaticsInitialized ([string]$spDecl.Owner)
                $spStore = $state.Classes[$spDecl.Owner].StaticValues
                if (-not $spStore.ContainsKey($spDecl.Name)) { return $missing }
                $spVal = $spStore[$spDecl.Name]
                if (Test-PhpTypedCellUninitialized $spVal $spStore $spDecl.Name) { return $missing }
                if (Is-PhpRefCell $spVal) { $spVal = $spVal.Value }
                return [pscustomobject]@{ Found=$true; Value=$spVal; ShortCircuited=$false }
            }
            if ($node.Kind -ceq 'property') {
                if ($node.Base.Kind -ceq 'variable' -and $node.Base.Name -ceq 'this' -and -not $state.Vars.ContainsKey('this')) {
                    Throw-PhpError 'Error' 'Using $this when not in object context' 'ALL PHP: Using $this when not in object context'
                }
                $container = Get-PhpCliQuietPath $node.Base $true $false
                if ($container.ShortCircuited) { return $container }
                if ($node.NullSafe -and $null -eq $container.Value) {
                    return [pscustomobject]@{ Found=$false; Value=$null; ShortCircuited=$true }
                }
                if (-not $container.Found -or -not (Is-PhpObject $container.Value)) {
                    if ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr) {
                        $prevPropNameQ = $state.QuietDepth
                        $state.QuietDepth = 0
                        $prevPropNsD = [int]$state['NullsafeChainDepth']
                        $state['NullsafeChainDepth'] = 0
                        try { [void](Invoke-PhpExpr $node.NameExpr) }
                        finally {
                            $state['NullsafeChainDepth'] = $prevPropNsD
                            $state.QuietDepth = $prevPropNameQ
                        }
                    }
                    return $missing
                }
                $prevPropNameQ = $state.QuietDepth
                $state.QuietDepth = 0
                try { $propName = Resolve-PhpMemberNodeName $node } finally { $state.QuietDepth = $prevPropNameQ }
                $receiver = $container.Value
                $declared = if ($receiver.Class -ne 'stdClass') { Find-PhpPropertyForScope $receiver.Class $propName $false } else { $null }
                $isVisHook = ($null -eq $declared -or (Test-PhpVisibilityAllowed $declared.Visibility $declared.Owner 'property' $propName))
                $hasGetHook = ($null -ne $declared -and $isVisHook -and $declared.PSObject.Properties['GetHook'] -and
                    $null -ne $declared.GetHook -and -not (Test-PhpPropertyHookActive $receiver $propName))
                if ($hasGetHook) {
                    try {
                        $hookVal = Invoke-PhpPropertyHook $receiver $declared 'get'
                        return [pscustomobject]@{ Found=$true; Value=$hookVal; ShortCircuited=$false }
                    } catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        if ($_.Exception.Message -like 'ALL PHP: Typed property *') { return $missing }
                        $thrownHk = Get-PhpThrown $_
                        if ($null -ne $thrownHk -and $thrownHk.Props.ContainsKey('message') -and (To-PhpText $thrownHk.Props['message']) -like 'Typed property * must not be accessed before initialization') {
                            return $missing
                        }
                        throw
                    }
                }
                if (-not $hasGetHook) {
                    if ($null -ne $declared -and $isVisHook -and $declared.PSObject.Properties['SetHook'] -and
                        $null -ne $declared.SetHook -and -not $declared.HookBacked -and
                        -not (Test-PhpPropertyHookActive $receiver $propName)) {
                        Throw-PhpError 'Error' ('Property ' + (Format-PhpClassDisplayName $receiver.Class) + '::$' + $propName + ' is write-only')
                    }
                    $issetOpKind = 'isset'
                    if ($FetchLeafValue -and (Test-PhpIsUninitializedLazy $receiver) -and (Test-PhpMagicGuardActive '__isset' $receiver $propName)) {
                        $getFallbackDef = Find-OptionalPhpMethod $receiver.Class '__get'
                        if ($null -ne $getFallbackDef -and -not (Test-PhpMagicGuardActive '__get' $receiver $propName)) {
                            $issetOpKind = 'read'
                        }
                    }
                    if ($null -eq $declared -and (Test-PhpSxeObject $receiver)) {
                        $sxRec = Get-PhpSxeState $receiver
                        if ($null -eq $sxRec -or -not $sxRec.IssetProperty($propName)) { return $missing }
                        $sxSubRead = $sxRec.GetPropertyForRead($propName)
                        $sxPVal = if ($FetchLeafValue) { New-PhpSxeObject $sxSubRead ([string]$receiver.Class) } else { $true }
                        return [pscustomobject]@{ Found=$true; Value=$sxPVal; ShortCircuited=$false }
                    }
                    $realReceiver = Ensure-PhpPropertyTargetReady $receiver $declared $propName $issetOpKind
                    if ($null -eq $declared -and $realReceiver.Class -ne 'stdClass' -and -not (Test-PhpNameEqual $realReceiver.Class $receiver.Class)) {
                        $declared = Find-PhpPropertyForScope $realReceiver.Class $propName $false
                    }
                    $storageInfo = Get-PhpObjectPropertyStorage $realReceiver $declared $propName
                    $present = if ($storageInfo.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                        $storageInfo.Store.Contains($storageInfo.Key)
                    } else { $storageInfo.Store.ContainsKey($storageInfo.Key) }
                    if ($present -and (Test-PhpTypedCellUninitialized $storageInfo.Store[$storageInfo.Key] $storageInfo.Store $storageInfo.Key)) { $present = $false }
                    if ($present -and (Test-PhpIsUninitializedLazy $realReceiver) -and $null -ne $realReceiver.LazyState.LazyProps -and $realReceiver.LazyState.LazyProps.Contains($storageInfo.Key)) { $present = $false }
                    $unsetTrackKey = if ($null -ne $declared -and $declared.Visibility -eq 'private') { $declared.Owner + '::' + $propName } else { $propName }
                    $wasExplicitlyUnset = ($realReceiver.PSObject.Properties['UnsetProps'] -and $null -ne $realReceiver.UnsetProps -and $realReceiver.UnsetProps.Contains($unsetTrackKey))
                    $isInaccessible = ($null -ne $declared -and -not (Test-PhpVisibilityAllowed $declared.Visibility $declared.Owner 'property' $propName))
                    if ($isInaccessible -or -not $present) {
                        if (-not $isInaccessible -and -not $wasExplicitlyUnset -and $null -ne $declared -and -not [string]::IsNullOrEmpty([string]$declared.TypeName)) {
                            return $missing
                        }
                        $issetMethod = Find-OptionalPhpMethod $receiver.Class '__isset'
                        $needMagicIsset = ($null -ne $issetMethod -and ($null -eq $declared -or $isInaccessible -or $wasExplicitlyUnset))
                        $issetGuardKey = if ($needMagicIsset) { Enter-PhpMagicGuard '__isset' $receiver $propName } else { $null }
                        if ($null -ne $issetGuardKey) {
                            $hasProp = $false
                            try {
                                $hasProp = Is-Truthy (Invoke-PhpMethod $receiver '__isset' @($propName))
                            } finally {
                                Exit-PhpMagicGuard '__isset' $issetGuardKey
                            }
                            if (-not $hasProp) { return $missing }
                            if (-not $FetchLeafValue) {
                                return [pscustomobject]@{ Found=$true; Value=$true; ShortCircuited=$false }
                            }
                        } elseif ($needMagicIsset -and $FetchLeafValue) {
                            # __isset ガード中に非リーフのベース値を読み出す場合（isset($this->$name['']) 等）は後続の Get-LValue/__get にフォールバックする
                        } else {
                            return $missing
                        }
                    }
                }
                $property = [pscustomobject]@{
                    Kind='property'; Base=[pscustomobject]@{Kind='literal';Value=$receiver}
                    Name=$propName; NullSafe=$node.NullSafe
                }
                $state.QuietDepth++
                try { $value=Get-LValue $property }
                catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                    if ($_.Exception.Message -like 'ALL PHP: Undefined *' -or
                        $_.Exception.Message -like 'ALL PHP: Typed property *') { return $missing }
                    throw
                } finally { $state.QuietDepth-- }
                return [pscustomobject]@{Found=$true;Value=$value;ShortCircuited=$false}
            }
            # Function/method receivers and their argument expressions execute
            # normally. A real base exception precedes every outer offset.
            $value = Invoke-PhpExpr $node
            return [pscustomobject]@{Found=$true;Value=$value;ShortCircuited=$false}
        }
        function Get-LValue($node) {
            if ($node.Kind -ceq 'refcell_target') {
                return $node.Cell.Value
            }
            if ($node.Kind -eq 'dynamic_variable') {
                return (Get-PhpVariableValue (Resolve-PhpDynamicVariableName $node))
            }
            if ($node.Kind -eq 'variable') {
                return (Get-PhpVariableValue $node.Name)
            }
            if ($node.Kind -eq 'index') {
                if ($null -eq $node.Key) { Throw-PhpError 'Error' 'Cannot use [] for reading' 'ALL PHP: Cannot read an empty [] index' }
                $idxBase = Invoke-PhpChainBaseExpr $node.Base
                if ([object]::ReferenceEquals($idxBase, $script:ALLPhpNullsafeSentinel)) { return (Return-PhpNullsafeShortCircuit) }
                $prevIdxNsD = [int]$state['NullsafeChainDepth']
                $state['NullsafeChainDepth'] = 0
                try {
                    if ($node.Base.Kind -eq 'variable' -and $node.Base.Name -ceq 'GLOBALS') {
                        $gKey = Get-PhpHostText (To-PhpBytes (Invoke-PhpExpr $node.Key))
                        if ($state.Globals.ContainsKey($gKey)) {
                            $gVal = $state.Globals[$gKey]
                            if (Is-PhpRefCell $gVal) { return $gVal.Value }
                            return $gVal
                        }
                        if (($PhpDiagnostics -or $isCli) -and $state.QuietDepth -eq 0) {
                            Write-PhpDiagnostic 2 ('Undefined global variable $' + $gKey)
                            return $null
                        }
                        throw "ALL PHP: Undefined array key $gKey"
                    }
                    if ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'] -and (Is-PhpObject $idxBase)) {
                        Throw-PhpError 'Error' 'Cannot use [] on objects in constant expression'
                    }
                    return (Get-PhpArrayItem $idxBase (Invoke-PhpExpr $node.Key))
                } finally {
                    $state['NullsafeChainDepth'] = $prevIdxNsD
                }
            }
            if ($node.Kind -eq 'static_property') {
                return (Get-PhpStaticProperty $node)
            }
            if ($node.Kind -eq 'property') {
                if (-not $node.NullSafe -and $null -ne $node.Base -and $node.Base.Kind -ceq 'property' -and -not $node.Base.NullSafe -and $null -ne $node.NameExpr -and $node.NameExpr.Kind -notin @('literal','variable')) {
                    $propChain = [System.Collections.Generic.List[object]]::new()
                    $pw = $node
                    while ($null -ne $pw -and $pw.Kind -ceq 'property' -and -not $pw.NullSafe) {
                        [void]$propChain.Add($pw)
                        $pw = $pw.Base
                    }
                    $propChain.Reverse()
                    $curBase = Invoke-PhpChainBaseExpr $propChain[0].Base
                    if ([object]::ReferenceEquals($curBase, $script:ALLPhpNullsafeSentinel)) { return (Return-PhpNullsafeShortCircuit) }
                    $preNames = [System.Collections.Generic.List[object]]::new()
                    foreach ($pStep in $propChain) {
                        if ($pStep.PSObject.Properties['NameExpr'] -and $null -ne $pStep.NameExpr) {
                            $evalN = Invoke-PhpExpr $pStep.NameExpr
                            [void]$preNames.Add([pscustomobject]@{ HasExpr=$true; Name=[string]$pStep.Name; Expr=[pscustomobject]@{ Kind='literal'; Value=$evalN } })
                        } else {
                            [void]$preNames.Add([pscustomobject]@{ HasExpr=$false; Name=[string]$pStep.Name; Expr=$null })
                        }
                    }
                    for ($pi = 0; $pi -lt $propChain.Count; $pi++) {
                        $pnInfo = $preNames[$pi]
                        $stepNode = [pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$curBase }; Name=$pnInfo.Name; NameExpr=$pnInfo.Expr; NullSafe=$false }
                        $curBase = Get-LValue $stepNode
                        if ([object]::ReferenceEquals($curBase, $script:ALLPhpNullsafeSentinel)) { return (Return-PhpNullsafeShortCircuit) }
                    }
                    return $curBase
                }
                $base = Invoke-PhpChainBaseExpr $node.Base
                if ([object]::ReferenceEquals($base, $script:ALLPhpNullsafeSentinel)) { return (Return-PhpNullsafeShortCircuit) }
                if ($node.NullSafe -and $null -eq $base) { return (Return-PhpNullsafeShortCircuit) }
                $prevPropNsD = [int]$state['NullsafeChainDepth']
                $state['NullsafeChainDepth'] = 0
                try {
                if (-not (Is-PhpObject $base)) {
                    if ($isCli -or $PhpDiagnostics) {
                        $pName = Resolve-PhpMemberNodeName $node
                        if ($null -ne $base -and $base -is [pscustomobject] -and $base.PSObject.Properties['PhpType'] -and $base.PhpType -in @('closure','first_class_callable')) {
                            Write-PhpDiagnostic 2 ('Undefined property: Closure::$' + $pName)
                            return $null
                        }
                        Write-PhpDiagnostic 2 ('Attempt to read property "' + $pName + '" on ' + (Get-PhpStrictUnionActualType $base))
                        return $null
                    }
                    throw 'ALL PHP: Property access requires object'
                }
                $propName = Resolve-PhpMemberNodeName $node
                if ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'] -and
                    -not ($base.PSObject.Properties['EnumCase'] -and -not [string]::IsNullOrEmpty([string]$base.EnumCase))) {
                    Throw-PhpError 'Error' 'Fetching properties on non-enums in constant expressions is not allowed'
                }
                $declared = $null
                if ($base.Class -ne 'stdClass') {
                    $declared = Find-PhpPropertyForScope $base.Class $propName $false
                    if ($null -ne $declared -and -not (Test-PhpVisibilityAllowed $declared.Visibility $declared.Owner 'property' $propName)) {
                        $magic = Find-OptionalPhpMethod $base.Class '__get'
                        $guardKey = if ($null -ne $magic) { Enter-PhpMagicGuard '__get' $base $propName } else { $null }
                        if ($null -ne $guardKey) {
                            try { return (Invoke-PhpMethod $base '__get' @($propName)) }
                            finally { Exit-PhpMagicGuard '__get' $guardKey }
                        }
                        Assert-PhpVisibility $declared.Visibility $declared.Owner 'property' $propName ([string]$base.Class)
                    }
                }
                if ($null -ne $declared -and $declared.PSObject.Properties['GetHook'] -and
                    $null -ne $declared.GetHook -and
                    -not (Test-PhpPropertyHookActive $base $propName)) {
                    return (Invoke-PhpPropertyHook $base $declared 'get')
                }
                if ($null -ne $declared -and $declared.PSObject.Properties['SetHook'] -and
                    $null -ne $declared.SetHook -and $null -eq $declared.GetHook -and
                    -not $declared.HookBacked -and
                    -not (Test-PhpPropertyHookActive $base $propName)) {
                    Throw-PhpError 'Error' ('Property ' + (Format-PhpClassDisplayName $base.Class) + '::$' + $propName + ' is write-only') ("ALL PHP: write-only property '$propName'")
                }
                if ($null -eq $declared -and (Test-PhpSxeObject $base)) {
                    $sxR = Get-PhpSxeState $base
                    if ($null -eq $sxR -or $sxR.Kind -eq [AllPhp.SimpleXmlRuntime.SxeNodeKind]::Uninitialized) {
                        Throw-PhpError 'Error' 'SimpleXMLElement is not properly initialized'
                    }
                    $sxReadNode = $sxR.GetPropertyForRead($propName)
                    if ($null -eq $sxReadNode) { return $null }
                    return (New-PhpSxeObject $sxReadNode ([string]$base.Class))
                }
                $storageBase = Ensure-PhpPropertyTargetReady $base $declared $propName 'read'
                if ($null -eq $declared -and $storageBase.Class -ne 'stdClass' -and -not (Test-PhpNameEqual $storageBase.Class $base.Class)) {
                    $declared = Find-PhpPropertyForScope $storageBase.Class $propName $false
                }
                $storageInfo = Get-PhpObjectPropertyStorage $storageBase $declared $propName
                $present = if ($storageInfo.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                    $storageInfo.Store.Contains($storageInfo.Key)
                } else { $storageInfo.Store.ContainsKey($storageInfo.Key) }
                if ($present -and (Test-PhpTypedCellUninitialized $storageInfo.Store[$storageInfo.Key] $storageInfo.Store $storageInfo.Key)) { $present = $false }
                if ($present -and (Test-PhpIsUninitializedLazy $storageBase) -and $null -ne $storageBase.LazyState.LazyProps -and $storageBase.LazyState.LazyProps.Contains($storageInfo.Key)) { $present = $false }
                if ($null -eq $declared -and $storageBase.Class -ne 'stdClass' -and $state.QuietDepth -eq 0) {
                    $staticShadow = Find-PhpPropertyForScope $storageBase.Class $propName $true
                    if ($null -ne $staticShadow -and ($present -or $null -eq (Find-OptionalPhpMethod $base.Class '__get'))) {
                        Assert-PhpVisibility $staticShadow.Visibility $staticShadow.Owner 'property' $propName
                        Write-PhpDiagnostic 8 ('Accessing static property ' + (Format-PhpClassDisplayName $storageBase.Class) + '::$' + $propName + ' as non static')
                    }
                }
                if (-not $present) {
                    $unsetKeyRead = if ($null -ne $declared -and $declared.Visibility -eq 'private') { $declared.Owner + '::' + $propName } else { $propName }
                    $wasUnsetRead = ($storageBase.PSObject.Properties['UnsetProps'] -and $null -ne $storageBase.UnsetProps -and $storageBase.UnsetProps.Contains($unsetKeyRead))
                    $magic=Find-OptionalPhpMethod $base.Class '__get'
                    if ($null -ne $magic -and ($null -eq $declared -or $wasUnsetRead)) {
                        $guardKey = Enter-PhpMagicGuard '__get' $base $propName
                        if ($null -ne $guardKey) {
                            try {
                                $gMagicRet = Invoke-PhpMethod $base '__get' @($propName)
                                if ($null -ne $declared -and -not [string]::IsNullOrEmpty([string]$declared.TypeName)) {
                                    $magicUnitGet = Get-PhpDefinitionUnit $magic
                                    $magicStrictGet = ($null -ne $magicUnitGet -and [bool]$magicUnitGet.StrictTypes)
                                    $ugCtxGet = [pscustomobject]@{
                                        Role='unset_prop_get'
                                        Display=((Format-PhpClassDisplayName ([string]$declared.Owner)) + '::$' + $propName)
                                        GetterDisplay=((Format-PhpClassDisplayName ([string]$magic.Owner)) + '::__get')
                                        Definition=$null; Policy=$null
                                    }
                                    return (Convert-PhpTypedValue $gMagicRet ([string]$declared.TypeName) ('property ' + $propName) $magicStrictGet $ugCtxGet)
                                }
                                return $gMagicRet
                            }
                            finally { Exit-PhpMagicGuard '__get' $guardKey }
                        }
                    }
                    if ($null -ne $declared -and
                        -not [string]::IsNullOrEmpty([string]$declared.TypeName)) {
                        Throw-PhpError 'Error' ('Typed property ' + (Format-PhpClassDisplayName ([string]$declared.Owner)) + '::$' + $propName + ' must not be accessed before initialization') ("ALL PHP: Typed property '$propName' must not be accessed before initialization")
                    }
                    if ($null -ne $magic) {
                        $guardKey = Enter-PhpMagicGuard '__get' $base $propName
                        if ($null -ne $guardKey) {
                            try { return (Invoke-PhpMethod $base '__get' @($propName)) }
                            finally { Exit-PhpMagicGuard '__get' $guardKey }
                        }
                    }
                    if ($propName.Length -gt 0 -and $propName[0] -ceq [char]0) {
                        Throw-PhpError 'Error' 'Cannot access property starting with "\0"'
                    }
                    if (($PhpDiagnostics -or $isCli) -and $state.QuietDepth -eq 0) {
                        Write-PhpDiagnostic 2 ('Undefined property: ' + (Format-PhpClassDisplayName $storageBase.Class) + '::$' + $propName)
                        $reStorageInfo = Get-PhpObjectPropertyStorage $storageBase $declared $propName
                        $rePresent = if ($reStorageInfo.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                            $reStorageInfo.Store.Contains($reStorageInfo.Key)
                        } else { $reStorageInfo.Store.ContainsKey($reStorageInfo.Key) }
                        if ($rePresent -and -not (Test-PhpTypedCellUninitialized $reStorageInfo.Store[$reStorageInfo.Key] $reStorageInfo.Store $reStorageInfo.Key)) {
                            $reVal = $reStorageInfo.Store[$reStorageInfo.Key]
                            if (Is-PhpRefCell $reVal) { return $reVal.Value }
                            return $reVal
                        }
                        return $null
                    }
                    throw "ALL PHP: Undefined property '$propName'"
                }
                $value=$storageInfo.Store[$storageInfo.Key]
                if (Is-PhpRefCell $value) { return $value.Value }
                return $value
                } finally {
                    $state['NullsafeChainDepth'] = $prevPropNsD
                }
            }
            throw 'ALL PHP: Not a readable value'
        }
        function Test-PhpHasTemporaryValueRoot($node) {
            $cur = $node
            while ($null -ne $cur -and $cur.PSObject.Properties['Kind'] -and $cur.Kind -ceq 'index') {
                $cur = $cur.Base
            }
            if ($null -eq $cur -or -not $cur.PSObject.Properties['Kind']) { return $false }
            if ($cur.Kind -in @('call','method','static_method','invoke')) { return $true }
            if ($cur.Kind -ceq 'literal' -and $cur.PSObject.Properties['IsTemporary'] -and [bool]$cur.IsTemporary) { return $true }
            return $false
        }
        function Test-PhpIsStringOffsetBaseNode($node) {
            if ($null -eq $node -or -not $node.PSObject.Properties['Kind'] -or $node.Kind -cne 'index') { return $false }
            $steps = [System.Collections.Generic.List[object]]::new()
            $walk = $node
            while ($null -ne $walk -and $walk.PSObject.Properties['Kind'] -and $walk.Kind -ceq 'index') {
                if ($null -eq $walk.Key) { return $false }
                [void]$steps.Add($walk)
                $walk = $walk.Base
            }
            if ($null -eq $walk) { return $false }
            $state.QuietDepth++
            try {
                $curVal = Invoke-PhpExpr $walk
                if (Is-PhpStringValue $curVal) { return $true }
                for ($si = $steps.Count - 1; $si -ge 1; $si--) {
                    $sk = Invoke-PhpExpr $steps[$si].Key
                    $curVal = Get-PhpArrayItem $curVal $sk
                    if (Is-PhpStringValue $curVal) { return $true }
                }
            } catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                return $false
            } finally {
                $state.QuietDepth--
            }
            return $false
        }
        function Resolve-PhpTempIndexChainForRW($indexBaseNode) {
            $steps = [System.Collections.Generic.List[object]]::new()
            $cur = $indexBaseNode
            while ($null -ne $cur -and $cur.PSObject.Properties['Kind'] -and $cur.Kind -ceq 'index') {
                [void]$steps.Add($cur)
                $cur = $cur.Base
            }
            $val = Invoke-PhpExpr $cur
            $allowAuto = ($null -eq $val -or ($val -is [bool] -and -not $val) -or (Is-PhpArray $val))
            for ($i = $steps.Count - 1; $i -ge 0; $i--) {
                $step = $steps[$i]
                if ($null -eq $val) {
                    if (-not $allowAuto) { return [pscustomobject]@{ Handled=$false; BaseValue=$val } }
                    $val = New-PhpArray
                } elseif ($val -is [bool] -and -not $val) {
                    if (-not $allowAuto) { return [pscustomobject]@{ Handled=$false; BaseValue=$val } }
                    if ($isCli -or $PhpDiagnostics) { Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated' }
                    $val = New-PhpArray
                } elseif (Is-PhpArray $val) {
                    $val = Copy-PhpValue $val
                } else {
                    if (Is-PhpObject $val) { return [pscustomobject]@{ Handled=$false; BaseValue=$val } }
                    if (Is-PhpStringValue $val) {
                        if ($null -eq $step.Key) { Throw-PhpError 'Error' '[] operator not supported for strings' }
                        [void](ConvertTo-PhpStringOffset (Invoke-PhpExpr $step.Key))
                        return [pscustomobject]@{ Handled=$false; BaseValue=$val }
                    }
                    Throw-PhpError 'Error' 'Cannot use a scalar value as an array'
                }
                if ($null -eq $step.Key) {
                    Throw-PhpRuntimeFatalError 'Cannot use [] for reading' 'ALL PHP: Cannot read an empty [] index'
                }
                $k = Invoke-PhpExpr $step.Key
                $val = Get-PhpArrayItem $val $k
            }
            if ($null -eq $val) {
                $val = New-PhpArray
                return [pscustomobject]@{ Handled=$true; BaseValue=$val }
            } elseif ($val -is [bool] -and -not $val) {
                if ($isCli -or $PhpDiagnostics) { Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated' }
                $val = New-PhpArray
                return [pscustomobject]@{ Handled=$true; BaseValue=$val }
            } elseif (Is-PhpArray $val) {
                return [pscustomobject]@{ Handled=$true; BaseValue=$val }
            }
            return [pscustomobject]@{ Handled=$false; BaseValue=$val }
        }
        function Resolve-PhpPropertyWriteBase($baseNode, [bool]$suppressRootUndefVar) {
            if ($null -eq $baseNode) { return $null }
            if ($baseNode.Kind -ceq 'literal') { return $baseNode.Value }
            if ($baseNode.Kind -ceq 'variable') {
                if ($suppressRootUndefVar -and $baseNode.Name -cne 'this') {
                    $state.QuietDepth++
                    try { return (Invoke-PhpExpr $baseNode) }
                    catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        if ($_.Exception.Message -like 'ALL PHP: Undefined variable*') { return $null }
                        throw
                    } finally { $state.QuietDepth-- }
                }
                return (Invoke-PhpExpr $baseNode)
            }
            if ($baseNode.Kind -ceq 'dynamic_variable') {
                if ($suppressRootUndefVar) {
                    $dvName = Resolve-PhpDynamicVariableName $baseNode
                    if ($dvName -ceq 'this') {
                        return (Get-PhpVariableValue $dvName)
                    }
                    $state.QuietDepth++
                    try { return (Get-PhpVariableValue $dvName) }
                    catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        if ($_.Exception.Message -like 'ALL PHP: Undefined variable*') { return $null }
                        throw
                    } finally { $state.QuietDepth-- }
                }
                return (Invoke-PhpExpr $baseNode)
            }
            if ($baseNode.Kind -ceq 'property' -and -not $baseNode.NullSafe) {
                $innerBase = Resolve-PhpPropertyWriteBase $baseNode.Base $suppressRootUndefVar
                $innerProp = Resolve-PhpMemberNodeName $baseNode
                if (-not (Is-PhpObject $innerBase)) {
                    if ($null -ne $innerBase -and $innerBase -is [pscustomobject] -and $innerBase.PSObject.Properties['PhpType'] -and $innerBase.PhpType -in @('closure','first_class_callable')) {
                        Throw-PhpError 'Error' ('Cannot create dynamic property Closure::$' + $innerProp) 'ALL PHP: Cannot create dynamic property on Closure'
                    }
                    Throw-PhpError 'Error' ('Attempt to modify property "' + $innerProp + '" on ' + (Get-PhpStrictUnionActualType $innerBase)) 'ALL PHP: Property modification requires object'
                }
                Assert-PhpNotIncompleteObject $innerBase 'modify a property on'
                if ($innerBase.Class -ne 'stdClass') {
                    $innerDecl = Find-PhpPropertyForScope $innerBase.Class $innerProp $false
                    if ($null -ne $innerDecl -and (Test-PhpVisibilityAllowed $innerDecl.Visibility $innerDecl.Owner 'property' $innerProp)) {
                        $innerSt = Get-PhpObjectPropertyStorage $innerBase $innerDecl $innerProp
                        $innerRawPres = if ($innerSt.Store -is [System.Collections.Specialized.OrderedDictionary]) { $innerSt.Store.Contains($innerSt.Key) } else { $innerSt.Store.ContainsKey($innerSt.Key) }
                        $innerPres = ($innerRawPres -and -not (Test-PhpTypedCellUninitialized $innerSt.Store[$innerSt.Key] $innerSt.Store $innerSt.Key))
                        if (-not $innerPres) {
                            if ([bool]$innerDecl.Readonly) {
                                Throw-PhpError 'Error' ('Cannot indirectly modify readonly property ' + (Format-PhpClassDisplayName ([string]$innerDecl.Owner)) + '::$' + $innerProp) ("ALL PHP: Cannot indirectly modify readonly property '$innerProp'")
                            }
                            Assert-PhpSetVisibility $innerDecl 'indirect'
                        }
                    }
                }
                if ((Test-PhpSxeObject $innerBase) -and $null -eq (Find-PhpPropertyForScope $innerBase.Class $innerProp $false)) {
                    return (Get-PhpSxeWriteProperty $innerBase $innerProp)
                }
                return (Get-LValue ([pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$innerBase }; Name=$innerProp; NullSafe=$false }))
            }
            if ($baseNode.Kind -ceq 'index') {
                $idxSteps = [System.Collections.Generic.List[object]]::new()
                $rootWalk = $baseNode
                while ($null -ne $rootWalk -and $rootWalk.PSObject.Properties['Kind'] -and $rootWalk.Kind -ceq 'index') {
                    [void]$idxSteps.Add($rootWalk)
                    $rootWalk = $rootWalk.Base
                }
                $curVal = $null
                $isVarRoot = ($null -ne $rootWalk -and $rootWalk.Kind -in @('variable','dynamic_variable'))
                $varRootName = if ($isVarRoot) {
                    if ($rootWalk.Kind -ceq 'variable') { $rootWalk.Name } else { Resolve-PhpDynamicVariableName $rootWalk }
                } else { '' }
                if ($isVarRoot -and $varRootName -cne 'GLOBALS') {
                    $varSlot = Get-PhpVariableSlot $varRootName
                    $parentKind = 'var'
                    $parentArr = $null
                    $parentKey = $null
                    $parentRefCell = $null
                    if ($varSlot.Store.ContainsKey($varSlot.Key)) {
                        $rawRootVal = $varSlot.Store[$varSlot.Key]
                        if (Is-PhpRefCell $rawRootVal) {
                            $parentRefCell = $rawRootVal
                            $curVal = $rawRootVal.Value
                        } else {
                            $curVal = $rawRootVal
                        }
                    } else {
                        if (-not $suppressRootUndefVar -and $varRootName -cne 'this') {
                            $curVal = Get-PhpVariableValue $varRootName
                        } else {
                            $curVal = $null
                        }
                    }
                    $writeBackToParent = {
                        param($newContainerVal)
                        if ($null -ne $parentRefCell) {
                            Set-PhpRefCellValue $parentRefCell $newContainerVal
                            return $parentRefCell.Value
                        } elseif ($parentKind -ceq 'var') {
                            Set-PhpVariableValue $varRootName $newContainerVal
                            $reSlot = Get-PhpVariableSlot $varRootName
                            if ($reSlot.Store.ContainsKey($reSlot.Key)) {
                                $reRaw = $reSlot.Store[$reSlot.Key]
                                if (Is-PhpRefCell $reRaw) { return $reRaw.Value }
                                return $reRaw
                            }
                            return $newContainerVal
                        } elseif ($parentKind -ceq 'array' -and (Is-PhpArray $parentArr)) {
                            Set-PhpArrayItem $parentArr $parentKey $newContainerVal $false
                            $reKey = To-PhpKey $parentKey $true
                            if ($parentArr.Items.Contains($reKey)) {
                                $reRaw = $parentArr.Items[$reKey]
                                if (Is-PhpRefCell $reRaw) { return $reRaw.Value }
                                return $reRaw
                            }
                            return $newContainerVal
                        }
                        return $newContainerVal
                    }
                    for ($si = $idxSteps.Count - 1; $si -ge 0; $si--) {
                        $stepNode = $idxSteps[$si]
                        $isAppend = ($null -eq $stepNode.Key)
                        $stepKeyVal = if ($isAppend) { $null } else { Invoke-PhpExpr $stepNode.Key }
                        if (Is-PhpStringValue $curVal) {
                            if ($isAppend) { Throw-PhpError 'Error' '[] operator not supported for strings' }
                            Throw-PhpError 'Error' 'Cannot use string offset as an object'
                        }
                        if ($null -eq $curVal -or (($isCli -or $PhpDiagnostics) -and $curVal -is [bool] -and -not $curVal)) {
                            if ($curVal -is [bool]) {
                                Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated'
                            }
                            $curVal = & $writeBackToParent (New-PhpArray)
                        }
                        if (Is-PhpArray $curVal) {
                            if ($isAppend) {
                                Set-PhpArrayItem $curVal $null $null $true
                                $appKey = New-PhpIntegerKey ([long]($curVal.NextIndex - 1))
                                $parentKind = 'array'
                                $parentArr = $curVal
                                $parentKey = $appKey
                                $parentRefCell = $null
                                $curVal = $null
                            } else {
                                $tk = To-PhpKey $stepKeyVal $true
                                if ($curVal.Items.Contains($tk)) {
                                    $rawElem = $curVal.Items[$tk]
                                    $parentKind = 'array'
                                    $parentArr = $curVal
                                    $parentKey = $stepKeyVal
                                    if (Is-PhpRefCell $rawElem) {
                                        $parentRefCell = $rawElem
                                        $curVal = $rawElem.Value
                                    } else {
                                        $parentRefCell = $null
                                        $curVal = $rawElem
                                    }
                                } else {
                                    Set-PhpArrayItem $curVal $stepKeyVal $null $false
                                    $parentKind = 'array'
                                    $parentArr = $curVal
                                    $parentKey = $stepKeyVal
                                    $parentRefCell = $null
                                    $curVal = $null
                                }
                            }
                        } else {
                            if ($isAppend) {
                                Throw-PhpRuntimeFatalError 'Cannot use [] for reading' 'ALL PHP: Cannot read an empty [] index'
                            }
                            $curVal = Get-LValue ([pscustomobject]@{ Kind='index'; Base=[pscustomobject]@{ Kind='literal'; Value=$curVal }; Key=[pscustomobject]@{ Kind='literal'; Value=$stepKeyVal } })
                            $parentKind = 'none'
                            $parentArr = $null
                            $parentKey = $null
                            $parentRefCell = $null
                        }
                    }
                    return $curVal
                }
                if ($isVarRoot -and $varRootName -ceq 'GLOBALS') {
                    $curVal = Get-PhpVariableValue 'GLOBALS'
                } elseif ($null -ne $rootWalk -and $rootWalk.Kind -ceq 'property' -and -not $rootWalk.NullSafe) {
                    $rObj = Resolve-PhpPropertyWriteBase $rootWalk.Base $suppressRootUndefVar
                    $rProp = Resolve-PhpMemberNodeName $rootWalk
                    if (-not (Is-PhpObject $rObj)) {
                        if ($null -ne $rObj -and $rObj -is [pscustomobject] -and $rObj.PSObject.Properties['PhpType'] -and $rObj.PhpType -in @('closure','first_class_callable')) {
                            Throw-PhpError 'Error' ('Cannot create dynamic property Closure::$' + $rProp) 'ALL PHP: Cannot create dynamic property on Closure'
                        }
                        Throw-PhpError 'Error' ('Attempt to modify property "' + $rProp + '" on ' + (Get-PhpStrictUnionActualType $rObj)) 'ALL PHP: Property modification requires object'
                    }
                    if ((Test-PhpSxeObject $rObj) -and $null -eq (Find-PhpPropertyForScope $rObj.Class $rProp $false)) {
                        $curVal = Get-PhpSxeWriteProperty $rObj $rProp
                    } else {
                        $curVal = Get-LValue ([pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$rObj }; Name=$rProp; NullSafe=$false })
                    }
                } else {
                    $curVal = Invoke-PhpExpr $rootWalk
                }
                for ($si = $idxSteps.Count - 1; $si -ge 0; $si--) {
                    $stepNode = $idxSteps[$si]
                    if (Test-PhpSxeObject $curVal) {
                        if ($null -eq $stepNode.Key) {
                            $curVal = Get-PhpSxeWriteIndex $curVal $null $true
                        } else {
                            $stepKeyValS = Invoke-PhpExpr $stepNode.Key
                            $curVal = Get-PhpSxeWriteIndex $curVal $stepKeyValS $false
                        }
                        continue
                    }
                    if ($null -eq $stepNode.Key) {
                        Throw-PhpRuntimeFatalError 'Cannot use [] for reading' 'ALL PHP: Cannot read an empty [] index'
                    }
                    $stepKeyVal = Invoke-PhpExpr $stepNode.Key
                    if (Is-PhpStringValue $curVal) {
                        Throw-PhpError 'Error' 'Cannot use string offset as an object'
                    }
                    $curVal = Get-LValue ([pscustomobject]@{ Kind='index'; Base=[pscustomobject]@{ Kind='literal'; Value=$curVal }; Key=[pscustomobject]@{ Kind='literal'; Value=$stepKeyVal } })
                }
                return $curVal
            }
            return (Invoke-PhpExpr $baseNode)
        }
        function Resolve-PhpPreEvaluatedTarget($node) {
            if ($null -eq $node) { return $null }
            switch ($node.Kind) {
                'variable' { return $node }
                'dynamic_variable' {
                    if ($null -ne $node.NameExpr -and $node.NameExpr.Kind -ceq 'variable') {
                        return $node
                    }
                    $nameExprVal = Invoke-PhpExpr $node.NameExpr
                    return [pscustomobject]@{ Kind='dynamic_variable'; NameExpr=[pscustomobject]@{ Kind='literal'; Value=$nameExprVal } }
                }
                'index' {
                    $base = if ($node.Base.Kind -ceq 'property' -and -not $node.Base.NullSafe) {
                        $ovTargetAst = Resolve-PhpPreEvaluatedTarget $node.Base
                        $ovObj = $null
                        if ($ovTargetAst.Base.Kind -ceq 'literal') {
                            $ovObj = $ovTargetAst.Base.Value
                        } elseif ($ovTargetAst.Base.Kind -in @('variable','dynamic_variable')) {
                            $ovObj = Resolve-PhpPropertyWriteBase $ovTargetAst.Base $true
                            if ($null -eq $ovObj -or (Is-PhpObject $ovObj)) {
                                $ovTargetAst = [pscustomobject]@{
                                    Kind='property'
                                    Base=[pscustomobject]@{ Kind='literal'; Value=$ovObj }
                                    Name=$ovTargetAst.Name
                                    NameExpr=$ovTargetAst.NameExpr
                                    NullSafe=[bool]$ovTargetAst.NullSafe
                                }
                            }
                        } elseif ($ovTargetAst.Base.Kind -ceq 'property' -and -not $ovTargetAst.Base.NullSafe) {
                            $ovOuterObj = Resolve-PhpPropertyWriteBase $ovTargetAst.Base.Base $true
                            $ovOuterPropName = Resolve-PhpMemberNodeName $ovTargetAst.Base
                            if (Is-PhpObject $ovOuterObj) {
                                if ($ovOuterObj.Class -cne 'stdClass') {
                                    $ovOuterDecl = Find-PhpPropertyForScope $ovOuterObj.Class $ovOuterPropName $false
                                    if ($null -ne $ovOuterDecl -and (Test-PhpVisibilityAllowed $ovOuterDecl.Visibility $ovOuterDecl.Owner 'property' $ovOuterPropName)) {
                                        $ovOuterSt = Get-PhpObjectPropertyStorage $ovOuterObj $ovOuterDecl $ovOuterPropName
                                        $ovOuterRaw = if ($ovOuterSt.Store -is [System.Collections.Specialized.OrderedDictionary]) { $ovOuterSt.Store.Contains($ovOuterSt.Key) } else { $ovOuterSt.Store.ContainsKey($ovOuterSt.Key) }
                                        $ovOuterPres = ($ovOuterRaw -and -not (Test-PhpTypedCellUninitialized $ovOuterSt.Store[$ovOuterSt.Key] $ovOuterSt.Store $ovOuterSt.Key))
                                        if (-not $ovOuterPres) {
                                            if ([bool]$ovOuterDecl.Readonly) {
                                                Throw-PhpError 'Error' ('Cannot indirectly modify readonly property ' + (Format-PhpClassDisplayName ([string]$ovOuterDecl.Owner)) + '::$' + $ovOuterPropName) ("ALL PHP: Cannot indirectly modify readonly property '$ovOuterPropName'")
                                            }
                                            Assert-PhpSetVisibility $ovOuterDecl 'indirect'
                                        }
                                    }
                                }
                                $ovObj = Get-LValue ([pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$ovOuterObj }; Name=$ovOuterPropName; NullSafe=$false })
                            }
                        } elseif ($ovTargetAst.Base.Kind -cne 'index') {
                            $ovObj = Invoke-PhpExpr $ovTargetAst.Base
                        } else {
                            $ovObj = $null
                        }
                        $ovPropName = Resolve-PhpMemberNodeName $ovTargetAst
                        $ovHandled = $false
                        if ((Is-PhpObject $ovObj) -and $ovObj.Class -cne 'stdClass') {
                            $ovDecl = Find-PhpPropertyForScope $ovObj.Class $ovPropName $false
                            $ovMagicGet = Find-OptionalPhpMethod $ovObj.Class '__get'
                            $ovNeedOverload = $false
                            if ($null -ne $ovDecl) {
                                if (-not (Test-PhpVisibilityAllowed $ovDecl.Visibility $ovDecl.Owner 'property' $ovPropName)) {
                                    if ($null -ne $ovMagicGet) { $ovNeedOverload = $true }
                                }
                            } else {
                                $ovReady = Ensure-PhpPropertyTargetReady $ovObj $null $ovPropName 'read'
                                $ovSt = Get-PhpObjectPropertyStorage $ovReady $null $ovPropName
                                $ovPres = if ($ovSt.Store -is [System.Collections.Specialized.OrderedDictionary]) { $ovSt.Store.Contains($ovSt.Key) } else { $ovSt.Store.ContainsKey($ovSt.Key) }
                                if (-not $ovPres -and $null -ne $ovMagicGet) { $ovNeedOverload = $true }
                            }
                            if ($ovNeedOverload) {
                                $ovGuard = Enter-PhpMagicGuard '__get' $ovObj $ovPropName
                                if ($null -ne $ovGuard) {
                                    $ovHandled = $true
                                    try {
                                        if ($ovMagicGet.PSObject.Properties['ReturnByRef'] -and [bool]$ovMagicGet.ReturnByRef) {
                                            $ovCell = Invoke-PhpCallable $ovMagicGet @((To-PhpBytes $ovPropName)) $ovObj $ovMagicGet.Owner $null $true
                                            if (Is-PhpRefCell $ovCell) {
                                                [pscustomobject]@{ Kind='refcell_target'; Cell=$ovCell }
                                            } else {
                                                [pscustomobject]@{ Kind='literal'; Value=$ovCell; IsTemporary=$true }
                                            }
                                        } else {
                                            $ovVal = Invoke-PhpMethod $ovObj '__get' @($ovPropName)
                                            if (Is-PhpObject $ovVal) {
                                                [pscustomobject]@{ Kind='literal'; Value=$ovVal }
                                            } else {
                                                Write-PhpDiagnostic 8 ('Indirect modification of overloaded property ' + (Format-PhpClassDisplayName $ovObj.Class) + '::$' + $ovPropName + ' has no effect')
                                                [pscustomobject]@{ Kind='literal'; Value=$null; OverloadedNoEffect=$true }
                                            }
                                        }
                                    } finally {
                                        Exit-PhpMagicGuard '__get' $ovGuard
                                    }
                                }
                            }
                        }
                        if (-not $ovHandled) {
                            if ($ovTargetAst.Base.Kind -notin @('variable','dynamic_variable','literal') -and (Is-PhpObject $ovObj)) {
                                [pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$ovObj }; Name=$ovPropName; NameExpr=$null; NullSafe=$false }
                            } elseif ($ovTargetAst.PSObject.Properties['NameExpr'] -and $null -ne $ovTargetAst.NameExpr -and $ovTargetAst.NameExpr.Kind -cne 'variable') {
                                [pscustomobject]@{ Kind='property'; Base=$ovTargetAst.Base; Name=$ovPropName; NameExpr=$null; NullSafe=$false }
                            } else {
                                $ovTargetAst
                            }
                        }
                    } elseif ($node.Base.Kind -in @('variable','dynamic_variable','index','property','static_property')) {
                        Resolve-PhpPreEvaluatedTarget $node.Base
                    } elseif ($node.Base.Kind -ceq 'call') {
                        $refFnName = Resolve-PhpFunctionNodeName $node.Base
                        $refFnDef = if ($state.Functions.ContainsKey($refFnName)) { $state.Functions[$refFnName] } else { $null }
                        if ($null -ne $refFnDef -and $refFnDef.PSObject.Properties['ReturnByRef'] -and [bool]$refFnDef.ReturnByRef) {
                            $refFnArgs = Evaluate-PhpUserArguments $node.Base.Args $refFnDef
                            $refFnCell = Invoke-PhpCallable $refFnDef $refFnArgs $null '' $null $true
                            if (Is-PhpRefCell $refFnCell) {
                                [pscustomobject]@{ Kind='refcell_target'; Cell=$refFnCell }
                            } else {
                                [pscustomobject]@{ Kind='literal'; Value=$refFnCell }
                            }
                        } else {
                            [pscustomobject]@{ Kind='literal'; Value=(Invoke-PhpExpr $node.Base); IsTemporary=$true }
                        }
                    } elseif ($node.Base.Kind -ceq 'method') {
                        $mBaseObj = Invoke-PhpExpr $node.Base.Base
                        $mBaseName = Resolve-PhpMemberNodeName $node.Base
                        $mRefDef = if (Is-PhpObject $mBaseObj) { Find-OptionalPhpMethod $mBaseObj.Class $mBaseName } else { $null }
                        if ($null -ne $mRefDef -and $mRefDef.PSObject.Properties['ReturnByRef'] -and [bool]$mRefDef.ReturnByRef) {
                            Assert-PhpVisibility $mRefDef.Visibility $mRefDef.Owner 'method' $mRefDef.Name
                            $mRefArgs = Evaluate-PhpUserArguments $node.Base.Args $mRefDef
                            $mRecv = if ($mRefDef.Static) { $null } else { $mBaseObj }
                            $mRefCell = Invoke-PhpCallable $mRefDef $mRefArgs $mRecv $mRefDef.Owner $null $true
                            if (Is-PhpRefCell $mRefCell) {
                                [pscustomobject]@{ Kind='refcell_target'; Cell=$mRefCell }
                            } else {
                                [pscustomobject]@{ Kind='literal'; Value=$mRefCell; IsTemporary=$true }
                            }
                        } else {
                            [pscustomobject]@{ Kind='literal'; Value=(Invoke-PhpExpr ([pscustomobject]@{ Kind='method'; Base=[pscustomobject]@{ Kind='literal'; Value=$mBaseObj }; Name=$mBaseName; Args=$node.Base.Args; NullSafe=[bool]$node.Base.NullSafe; Line=$node.Base.Line })); IsTemporary=$true }
                        }
                    } elseif ($node.Base.Kind -ceq 'static_method') {
                        $smCls = Resolve-PhpClassNode $node.Base.Base
                        $smName = Resolve-PhpMemberNodeName $node.Base
                        $smDef = Find-OptionalPhpMethod $smCls $smName
                        if ($null -ne $smDef -and $smDef.PSObject.Properties['ReturnByRef'] -and [bool]$smDef.ReturnByRef) {
                            Assert-PhpVisibility $smDef.Visibility $smDef.Owner 'method' $smDef.Name
                            $smArgs = Evaluate-PhpUserArguments $node.Base.Args $smDef
                            $smRecv = $null
                            if (-not $smDef.Static -and $state.Vars.ContainsKey('this')) { $smRecv = Get-PhpVariableValue 'this' }
                            $smCell = Invoke-PhpCallable $smDef $smArgs $smRecv $smDef.Owner $null $true
                            if (Is-PhpRefCell $smCell) {
                                [pscustomobject]@{ Kind='refcell_target'; Cell=$smCell }
                            } else {
                                [pscustomobject]@{ Kind='literal'; Value=$smCell; IsTemporary=$true }
                            }
                        } else {
                            [pscustomobject]@{ Kind='literal'; Value=(Invoke-PhpExpr $node.Base); IsTemporary=$true }
                        }
                    } elseif ($node.Base.Kind -ceq 'invoke') {
                        [pscustomobject]@{ Kind='literal'; Value=(Invoke-PhpExpr $node.Base); IsTemporary=$true }
                    } else {
                        [pscustomobject]@{ Kind='literal'; Value=(Invoke-PhpExpr $node.Base) }
                    }
                    $key = if ($null -eq $node.Key) {
                        $null
                    } elseif ($node.Base.Kind -ceq 'index' -and $node.Key.Kind -ceq 'variable') {
                        $node.Key
                    } else {
                        [pscustomobject]@{ Kind='literal'; Value=(Invoke-PhpExpr $node.Key) }
                    }
                    if ($null -ne $base -and $base.PSObject.Properties['OverloadedNoEffect'] -and [bool]$base.OverloadedNoEffect) {
                        return [pscustomobject]@{ Kind='literal'; Value=$null; OverloadedNoEffect=$true }
                    }
                    return [pscustomobject]@{ Kind='index'; Base=$base; Key=$key }
                }
                'property' {
                    $base = if ($node.Base.Kind -in @('variable','dynamic_variable')) {
                        [pscustomobject]@{ Kind='literal'; Value=(Resolve-PhpPropertyWriteBase $node.Base $true) }
                    } elseif ($node.Base.Kind -in @('index','property','static_property')) {
                        Resolve-PhpPreEvaluatedTarget $node.Base
                    } else {
                        [pscustomobject]@{ Kind='literal'; Value=(Invoke-PhpExpr $node.Base) }
                    }
                    $nameExpr = $null
                    $propName = [string]$node.Name
                    if ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr) {
                        $nameExpr = if ($node.NameExpr.Kind -ceq 'variable') {
                            $node.NameExpr
                        } else {
                            [pscustomobject]@{ Kind='literal'; Value=(Invoke-PhpExpr $node.NameExpr) }
                        }
                    }
                    return [pscustomobject]@{ Kind='property'; Base=$base; Name=$propName; NameExpr=$nameExpr; NullSafe=[bool]$node.NullSafe }
                }
                'static_property' {
                    $base = if ($node.Base.Kind -ceq 'class_name') { $node.Base } else { [pscustomobject]@{ Kind='literal'; Value=(Invoke-PhpExpr $node.Base) } }
                    $nameExpr = $null
                    if ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr) {
                        $nameExpr = [pscustomobject]@{ Kind='literal'; Value=(Invoke-PhpExpr $node.NameExpr) }
                    }
                    return [pscustomobject]@{ Kind='static_property'; Base=$base; Name=$node.Name; NameExpr=$nameExpr }
                }
                'array' {
                    $newEntries = [System.Collections.Generic.List[object]]::new()
                    foreach ($item in $node.Entries) {
                        if ($item.PSObject.Properties['Skipped'] -and $item.Skipped) {
                            [void]$newEntries.Add($item)
                            continue
                        }
                        if ($item.Spread) {
                            [void]$newEntries.Add($item)
                            continue
                        }
                        $newKey = if ($null -ne $item.Key) { [pscustomobject]@{ Kind='literal'; Value=(Invoke-PhpExpr $item.Key) } } else { $null }
                        $newVal = Resolve-PhpPreEvaluatedTarget $item.Value
                        [void]$newEntries.Add([pscustomobject]@{
                            Key=$newKey; Value=$newVal
                            ByReference=($item.PSObject.Properties['ByReference'] -and [bool]$item.ByReference)
                            Spread=$false; Skipped=$false
                        })
                    }
                    return [pscustomobject]@{ Kind='array'; Entries=$newEntries.ToArray() }
                }
                default { return $node }
            }
        }
        function Resolve-PhpDestructuringRhsForByRef($rhsNode) {
            if ($null -eq $rhsNode) { return $null }
            if ($rhsNode.Kind -in @('call','method','static_method','invoke')) {
                $rhsCell = Invoke-PhpReferenceCall $rhsNode $null 'Attempting to set reference to non referenceable value' $true
                if ($rhsCell.PSObject.Properties['PendingNonRefNotice'] -and -not [string]::IsNullOrEmpty([string]$rhsCell.PendingNonRefNotice)) {
                    Write-PhpDiagnostic 8 ([string]$rhsCell.PendingNonRefNotice)
                    return (Copy-PhpValue $rhsCell.Value)
                }
                return $rhsCell.Value
            }
            if ($rhsNode.Kind -in @('variable','dynamic_variable')) {
                $rhsByRefVal = $null
                $state.QuietDepth++
                try { $rhsByRefVal = Invoke-PhpExpr $rhsNode }
                catch {
                    if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                    if ($_.Exception.Message -notlike 'ALL PHP: Undefined variable*') { throw }
                } finally { $state.QuietDepth-- }
                if ($null -eq $rhsByRefVal) { return (New-PhpArray) }
                return $rhsByRefVal
            }
            return (Invoke-PhpExpr $rhsNode)
        }
        function Invoke-PhpDynamicPropCreateDeprecationIfNeeded($storageBase, [string]$propName) {
            if (-not (Is-PhpObject $storageBase) -or $storageBase.Class -eq 'stdClass') { return }
            if (Test-PhpSxeObject $storageBase) { return }
            if ($null -ne (Find-PhpPropertyForScope $storageBase.Class $propName $false)) { return }
            if ($state.Classes[$storageBase.Class].Readonly) {
                Throw-PhpError 'Error' ('Cannot create dynamic property ' + (Format-PhpClassDisplayName $storageBase.Class) + '::$' + $propName) 'ALL PHP: Cannot create dynamic property on readonly class'
            }
            if ($state.Classes[$storageBase.Class].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Classes[$storageBase.Class].IsInternalPrelude -and
                ($storageBase.Class -in @('Closure','Generator','Fiber','WeakReference','WeakMap','WeakMapIterator','SensitiveParameterValue') -or
                 $storageBase.Class -like 'Reflection*' -or $storageBase.Class -like 'Random\*' -or $storageBase.Class -like 'Uri\*' -or $storageBase.Class -like 'BcMath\*')) {
                Throw-PhpError 'Error' ('Cannot create dynamic property ' + (Format-PhpClassDisplayName $storageBase.Class) + '::$' + $propName) 'ALL PHP: Cannot create dynamic property on internal class'
            }
            if (-not $isCli -or (Test-PhpInstanceOf $storageBase.Class 'stdClass')) { return }
            $dynPropExists = if ($storageBase.Props -is [System.Collections.Specialized.OrderedDictionary]) {
                $storageBase.Props.Contains($propName)
            } else { $storageBase.Props.ContainsKey($propName) }
            if ($dynPropExists) { return }
            $allowsDyn = $false
            foreach ($chainCls in (Get-PhpClassChain $storageBase.Class)) {
                if ($chainCls.PSObject.Properties['Attributes'] -and $null -ne $chainCls.Attributes) {
                    foreach ($ca in @($chainCls.Attributes)) {
                        if (Test-PhpNameEqual ([string]$ca.Name).TrimStart([char]92) 'AllowDynamicProperties') {
                            $allowsDyn = $true; break
                        }
                    }
                }
                if ($allowsDyn) { break }
            }
            if (-not $allowsDyn) {
                Write-PhpDiagnostic 8192 ('Creation of dynamic property ' + (Format-PhpClassDisplayName $storageBase.Class) + '::$' + $propName + ' is deprecated')
            }
        }
        function Set-LValue($node, $value, [string]$op, $AssignmentResult=$null) {
            if ($null -ne $node -and $node.PSObject.Properties['OverloadedNoEffect'] -and [bool]$node.OverloadedNoEffect) {
                return
            }
            $hasResolvedIndexBase=$false;$resolvedIndexBase=$null
            $hasPreEvaluatedIndexKey=$false;$preEvaluatedIndexKey=$null
            if ($node.Kind -eq 'index') {
                if ($op -ceq '=' -and (Is-PhpArray $value)) {
                    $value = Copy-PhpValue $value
                }
                $indexChain=[System.Collections.Generic.List[object]]::new()
                $walkNode=$node.Base
                while ($null -ne $walkNode -and $walkNode.Kind -eq 'index') {
                    [void]$indexChain.Add($walkNode)
                    $walkNode=$walkNode.Base
                }
                if ($null -ne $walkNode -and $walkNode.Kind -eq 'property' -and -not $walkNode.NullSafe) {
                    $propTargetObj = Resolve-PhpPropertyWriteBase $walkNode.Base ($op -ceq '=')
                    if (-not (Is-PhpObject $propTargetObj)) {
                        $pRootName = Resolve-PhpMemberNodeName $walkNode
                        if ($null -ne $propTargetObj -and $propTargetObj -is [pscustomobject] -and $propTargetObj.PSObject.Properties['PhpType'] -and $propTargetObj.PhpType -in @('closure','first_class_callable')) {
                            Throw-PhpError 'Error' ('Cannot create dynamic property Closure::$' + $pRootName) 'ALL PHP: Cannot create dynamic property on Closure'
                        }
                        Throw-PhpError 'Error' ('Attempt to modify property "' + $pRootName + '" on ' + (Get-PhpStrictUnionActualType $propTargetObj)) 'ALL PHP: Property modification requires object'
                    }
                    $resolvedRootVal=$null
                    $usedFastRoot=$false
                    $propTargetReal = if (Is-PhpObject $propTargetObj) {
                        $prNameTmp = Resolve-PhpMemberNodeName $walkNode
                        $prDeclTmp = if ($propTargetObj.Class -ne 'stdClass') { Find-PhpPropertyForScope $propTargetObj.Class $prNameTmp $false } else { $null }
                        Ensure-PhpPropertyTargetReady $propTargetObj $prDeclTmp $prNameTmp 'write'
                    } else { $propTargetObj }
                    if ((Is-PhpObject $propTargetObj) -and -not [object]::ReferenceEquals($propTargetReal, $propTargetObj)) {
                        $propTargetObj = $propTargetReal
                    } elseif ((Is-PhpObject $propTargetObj) -and (Test-PhpIsUninitializedLazy $propTargetObj)) {
                        # Uninitialized lazy with magic/skipped: let normal path handle
                    }
                    $isSxeXmlPropRoot = $false
                    if (Test-PhpSxeObject $propTargetObj) {
                        $propRootNameSxe = Resolve-PhpMemberNodeName $walkNode
                        if ($null -eq (Find-PhpPropertyForScope $propTargetObj.Class $propRootNameSxe $false)) {
                            $resolvedRootVal = Get-PhpSxeWriteProperty $propTargetObj $propRootNameSxe
                            $usedFastRoot = $true
                            $isSxeXmlPropRoot = $true
                        }
                    }
                    if ($isSxeXmlPropRoot) {
                        # Resolved via SimpleXMLElement XML property access
                    } elseif ((Is-PhpObject $propTargetObj) -and $propTargetObj.Class -ne 'stdClass') {
                        $propRootName = Resolve-PhpMemberNodeName $walkNode
                        $propDeclared = Find-PhpPropertyForScope $propTargetObj.Class $propRootName $false
                        if ($null -ne $propDeclared) {
                            Assert-PhpVisibility $propDeclared.Visibility $propDeclared.Owner 'property' $propRootName ([string]$propTargetObj.Class)
                            $propStorageInfo = Get-PhpObjectPropertyStorage $propTargetObj $propDeclared $propRootName
                            $propPresent = if ($propStorageInfo.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                                $propStorageInfo.Store.Contains($propStorageInfo.Key)
                            } else { $propStorageInfo.Store.ContainsKey($propStorageInfo.Key) }
                            $hasGetHook = ($propDeclared.PSObject.Properties['GetHook'] -and $null -ne $propDeclared.GetHook -and -not (Test-PhpPropertyHookActive $propTargetObj $propRootName))
                            $hasSetHook = ($propDeclared.PSObject.Properties['SetHook'] -and $null -ne $propDeclared.SetHook -and -not (Test-PhpPropertyHookActive $propTargetObj $propRootName))
                            if ($hasGetHook -or $hasSetHook) {
                                if ($hasGetHook -and $propDeclared.GetHook.PSObject.Properties['ReturnByRef'] -and [bool]$propDeclared.GetHook.ReturnByRef) {
                                    $hc = Invoke-PhpPropertyHook $propTargetObj $propDeclared 'get' $null $true
                                    if ($null -eq $hc.Value -and $op -ceq '=') { $hc.Value = New-PhpArray }
                                    $resolvedRootVal = $hc.Value
                                    $usedFastRoot = $true
                                } elseif ($hasGetHook) {
                                    $hv = Invoke-PhpPropertyHook $propTargetObj $propDeclared 'get'
                                    if ((Is-PhpObject $hv) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $hv.Class 'ArrayAccess')) {
                                        $resolvedRootVal = $hv
                                        $usedFastRoot = $true
                                    } else {
                                        Throw-PhpError 'Error' ('Indirect modification of ' + (Format-PhpClassDisplayName $propTargetObj.Class) + '::$' + $propRootName + ' is not allowed')
                                    }
                                } else {
                                    Throw-PhpError 'Error' ('Indirect modification of ' + (Format-PhpClassDisplayName $propTargetObj.Class) + '::$' + $propRootName + ' is not allowed')
                                }
                            } elseif ($propPresent -and -not (Test-PhpTypedCellUninitialized $propStorageInfo.Store[$propStorageInfo.Key] $propStorageInfo.Store $propStorageInfo.Key)) {
                                $propCur = $propStorageInfo.Store[$propStorageInfo.Key]
                                if (Is-PhpRefCell $propCur) { $propCur = $propCur.Value }
                                if (-not (Is-PhpObject $propCur)) {
                                    if ([bool]$propDeclared.Readonly) {
                                        Throw-PhpError 'Error' ('Cannot indirectly modify readonly property ' + (Format-PhpClassDisplayName ([string]$propDeclared.Owner)) + '::$' + $propRootName) ("ALL PHP: Cannot indirectly modify readonly property '$propRootName'")
                                    }
                                    Assert-PhpSetVisibility $propDeclared 'indirect'
                                }
                                if (-not $hasGetHook -and -not ($propDeclared.PSObject.Properties['SetHook'] -and $null -ne $propDeclared.SetHook)) {
                                    if ($null -eq $propCur -and $op -ceq '=') {
                                        if (Is-PhpRefCell $propStorageInfo.Store[$propStorageInfo.Key]) {
                                            Set-PhpRefCellValue $propStorageInfo.Store[$propStorageInfo.Key] (New-PhpArray) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) 'property_ref_auto_array'
                                            $propCur = $propStorageInfo.Store[$propStorageInfo.Key].Value
                                        } else {
                                            $autoArrCtx1 = [pscustomobject]@{ Display=((Format-PhpClassDisplayName ([string]$propDeclared.Owner)) + '::$' + $propRootName); Role='property_auto_array'; Policy=$null }
                                            $autoArr = Convert-PhpTypedValue (New-PhpArray) ([string]$propDeclared.TypeName) ('property ' + $propRootName) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) $autoArrCtx1
                                            $propStorageInfo.Store[$propStorageInfo.Key] = $autoArr
                                            $propCur = $autoArr
                                        }
                                    }
                                    $resolvedRootVal=$propCur
                                    $usedFastRoot=$true
                                }
                            } elseif (-not $hasGetHook) {
                                if ([bool]$propDeclared.Readonly) {
                                    Throw-PhpError 'Error' ('Cannot indirectly modify readonly property ' + (Format-PhpClassDisplayName ([string]$propDeclared.Owner)) + '::$' + $propRootName) ("ALL PHP: Cannot indirectly modify readonly property '$propRootName'")
                                }
                                Assert-PhpSetVisibility $propDeclared 'indirect'
                                if ($op -ceq '=') {
                                    if ($propPresent -and (Is-PhpRefCell $propStorageInfo.Store[$propStorageInfo.Key])) {
                                        Set-PhpRefCellValue $propStorageInfo.Store[$propStorageInfo.Key] (New-PhpArray) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) 'property_ref_auto_array'
                                        $autoArr = $propStorageInfo.Store[$propStorageInfo.Key].Value
                                    } else {
                                        $autoArrCtx2 = [pscustomobject]@{ Display=((Format-PhpClassDisplayName ([string]$propDeclared.Owner)) + '::$' + $propRootName); Role='property_auto_array'; Policy=$null }
                                        $autoArr = Convert-PhpTypedValue (New-PhpArray) ([string]$propDeclared.TypeName) ('property ' + $propRootName) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) $autoArrCtx2
                                        $propStorageInfo.Store[$propStorageInfo.Key] = $autoArr
                                    }
                                    $resolvedRootVal = $autoArr
                                    $usedFastRoot = $true
                                }
                            }
                        } else {
                            if ($state.Classes[$propTargetObj.Class].Readonly -or ($state.Classes[$propTargetObj.Class].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Classes[$propTargetObj.Class].IsInternalPrelude -and $propTargetObj.Class -notin @('ArrayObject','__PHP_Incomplete_Class'))) {
                                Throw-PhpError 'Error' ('Cannot create dynamic property ' + (Format-PhpClassDisplayName $propTargetObj.Class) + '::$' + $propRootName) 'ALL PHP: Cannot create dynamic property'
                            }
                            $hasMagicGet = ($null -ne (Find-OptionalPhpMethod $propTargetObj.Class '__get'))
                            $dynPresent = if ($propTargetObj.Props -is [System.Collections.Specialized.OrderedDictionary]) {
                                $propTargetObj.Props.Contains($propRootName)
                            } else { $propTargetObj.Props.ContainsKey($propRootName) }
                            if ($dynPresent) {
                                $curDyn = $propTargetObj.Props[$propRootName]
                                if (Is-PhpRefCell $curDyn) {
                                    if ($null -eq $curDyn.Value -and $op -ceq '=') { $curDyn.Value = New-PhpArray }
                                    $resolvedRootVal = $curDyn.Value
                                } elseif ($null -eq $curDyn -and $op -ceq '=') {
                                    $autoArr = New-PhpArray
                                    $propTargetObj.Props[$propRootName] = $autoArr
                                    $resolvedRootVal = $autoArr
                                } else {
                                    $resolvedRootVal = $curDyn
                                }
                                $usedFastRoot = $true
                            } elseif (-not $hasMagicGet -and $op -ceq '=' -and -not $state.Classes[$propTargetObj.Class].Readonly) {
                                Invoke-PhpDynamicPropCreateDeprecationIfNeeded $propTargetObj $propRootName
                                $autoArr = New-PhpArray
                                $propTargetObj.Props[$propRootName] = $autoArr
                                if ($propTargetObj.PSObject.Properties['UnsetProps'] -and $null -ne $propTargetObj.UnsetProps) {
                                    [void]$propTargetObj.UnsetProps.Remove($propRootName)
                                }
                                $resolvedRootVal = $autoArr
                                $usedFastRoot = $true
                            } else {
                                $resolvedRootVal = Get-LValue ([pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$propTargetObj }; Name=$propRootName; NullSafe=$false })
                                $usedFastRoot = $true
                            }
                        }
                    } elseif (Is-PhpObject $propTargetObj) {
                        $propRootName = Resolve-PhpMemberNodeName $walkNode
                        $stdPresent = if ($propTargetObj.Props -is [System.Collections.Specialized.OrderedDictionary]) {
                            $propTargetObj.Props.Contains($propRootName)
                        } else { $propTargetObj.Props.ContainsKey($propRootName) }
                        if ($stdPresent) {
                            $curStd = $propTargetObj.Props[$propRootName]
                            if (Is-PhpRefCell $curStd) {
                                if ($null -eq $curStd.Value -and $op -ceq '=') { $curStd.Value = New-PhpArray }
                                $resolvedRootVal = $curStd.Value
                            } elseif ($null -eq $curStd -and $op -ceq '=') {
                                $autoArr = New-PhpArray
                                $propTargetObj.Props[$propRootName] = $autoArr
                                $resolvedRootVal = $autoArr
                            } else {
                                $resolvedRootVal = $curStd
                            }
                            $usedFastRoot = $true
                        } elseif ($op -ceq '=') {
                            $autoArr = New-PhpArray
                            $propTargetObj.Props[$propRootName] = $autoArr
                            $resolvedRootVal = $autoArr
                            $usedFastRoot = $true
                        } else {
                            $resolvedRootVal = Get-LValue ([pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$propTargetObj }; Name=$propRootName; NullSafe=$false })
                            $usedFastRoot = $true
                        }
                    }
                    if ($usedFastRoot) {
                        if ($indexChain.Count -eq 0) {
                            $resolvedIndexBase = $resolvedRootVal
                            $hasResolvedIndexBase = $true
                        } elseif ($op -ceq '=') {
                            $curVal = $resolvedRootVal
                            for ($ci = $indexChain.Count - 1; $ci -ge 0; $ci--) {
                                $curStep = $indexChain[$ci]
                                if ($null -eq $curStep.Key -and -not (Is-PhpArray $curVal) -and -not (Test-PhpSxeObject $curVal) -and -not ((Is-PhpObject $curVal) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $curVal.Class 'ArrayAccess'))) {
                                    if (Is-PhpStringValue $curVal) { Throw-PhpError 'Error' '[] operator not supported for strings' }
                                    if (Is-PhpObject $curVal) { Throw-PhpError 'Error' ('Cannot use object of type ' + (Format-PhpClassDisplayName $curVal.Class) + ' as array') }
                                    Throw-PhpError 'Error' 'Cannot use a scalar value as an array'
                                }
                                $stepContainerType = 'array'
                                $aoMatchedNative = $false
                                if (Test-PhpSxeObject $curVal) {
                                    if ($null -eq $curStep.Key) {
                                        $curVal = Get-PhpSxeWriteIndex $curVal $null $true
                                    } else {
                                        $stepKey = Invoke-PhpExpr $curStep.Key
                                        $curVal = Get-PhpSxeWriteIndex $curVal $stepKey $false
                                    }
                                    continue
                                }
                                if ((Is-PhpObject $curVal) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $curVal.Class 'ArrayAccess')) {
                                    $isAoStep = (Test-PhpInstanceOf $curVal.Class 'ArrayObject')
                                    $ogMethod = Find-OptionalPhpMethod $curVal.Class 'offsetGet'
                                    if ($isAoStep -and $null -ne $curStep.Key -and ($null -eq $ogMethod -or $ogMethod.Owner -ieq 'ArrayObject')) {
                                        $stepContainerType = Format-PhpClassDisplayName $curVal.Class
                                        $curVal = $curVal.ArrayData
                                        $aoMatchedNative = $true
                                    } else {
                                    if ($null -eq $curStep.Key -and $isAoStep) {
                                        Write-PhpDiagnostic 8 ('Indirect modification of overloaded element of ' + (Format-PhpClassDisplayName $curVal.Class) + ' has no effect')
                                        if ($null -eq $ogMethod -or $ogMethod.Owner -ieq 'ArrayObject') {
                                            $curVal = New-PhpArray
                                            continue
                                        }
                                        if ($ogMethod.Params.Count -gt 0 -and -not $ogMethod.Params[0].Variadic -and $null -eq $ogMethod.Params[0].Default) {
                                            Throw-PhpError 'ArgumentCountError' ((Format-PhpClassDisplayName $ogMethod.Owner) + '::' + $ogMethod.Name + '(): Argument #1 ($' + $ogMethod.Params[0].Name + ') not passed')
                                        }
                                        $aaNext = Invoke-PhpMethod $curVal 'offsetGet' @()
                                        if (-not (Is-PhpObject $aaNext)) { $aaNext = if ($null -eq $aaNext) { New-PhpArray } else { Copy-PhpValue $aaNext } }
                                        $curVal = $aaNext
                                        continue
                                    }
                                    $stepKey = if ($null -eq $curStep.Key) { $null } else { Invoke-PhpExpr $curStep.Key }
                                    if ($null -ne $ogMethod -and $ogMethod.PSObject.Properties['ReturnByRef'] -and [bool]$ogMethod.ReturnByRef) {
                                        $stepCell = Invoke-PhpCallable $ogMethod @($stepKey) $curVal $ogMethod.Owner $null $true
                                        if ($null -eq $stepCell.Value) { $stepCell.Value = New-PhpArray }
                                        $curVal = $stepCell.Value
                                    } else {
                                        $aaNext = Invoke-PhpMethod $curVal 'offsetGet' @($stepKey)
                                        if (-not (Is-PhpObject $aaNext)) {
                                            Write-PhpDiagnostic 8 ('Indirect modification of overloaded element of ' + (Format-PhpClassDisplayName $curVal.Class) + ' has no effect')
                                            $aaNext = if ($null -eq $aaNext) { New-PhpArray } else { Copy-PhpValue $aaNext }
                                        }
                                        $curVal = $aaNext
                                    }
                                    continue
                                    }
                                }
                                if (Is-PhpArray $curVal) {
                                    $stepKey = if ($null -eq $curStep.Key) { $null } else { Invoke-PhpExpr $curStep.Key }
                                    Separate-PhpReferenceBacking $curVal
                                    $tKey = if ($null -eq $curStep.Key) { Allocate-PhpAppendKey $curVal } else { To-PhpKey $stepKey $false $stepContainerType }
                                    if ($tKey.IsInteger) { Update-PhpNextIndex $curVal ([long]$tKey.IntegerValue) }
                                    if (-not $curVal.Items.Contains($tKey)) {
                                        $nextArr = New-PhpArray
                                        $curVal.Items[$tKey] = $nextArr
                                        Add-PhpTraversalEntry $curVal $tKey
                                        $curVal = $nextArr
                                    } else {
                                        $nextItem = $curVal.Items[$tKey]
                                        if (Is-PhpRefCell $nextItem) {
                                            if ($null -eq $nextItem.Value) { $nextItem.Value = New-PhpArray }
                                            $curVal = $nextItem.Value
                                        } elseif ($null -eq $nextItem) {
                                            $nextArr = New-PhpArray
                                            $curVal.Items[$tKey] = $nextArr
                                            $curVal = $nextArr
                                        } else {
                                            $curVal = $nextItem
                                        }
                                    }
                                } else {
                                    $curVal = Get-PhpArrayItem $curVal $stepKey
                                }
                            }
                            $resolvedIndexBase = $curVal
                            $hasResolvedIndexBase = $true
                        }
                    }
                } elseif ($null -ne $walkNode -and $walkNode.Kind -eq 'static_property') {
                    $sKlass = Resolve-PhpClassNode $walkNode.Base
                    $sRootName = Resolve-PhpMemberNodeName $walkNode
                    $sPropDeclared = Find-PhpProperty $sKlass $sRootName $true
                    if ($null -ne $sPropDeclared) {
                        Ensure-PhpClassStaticsInitialized ([string]$sPropDeclared.Owner)
                        Assert-PhpVisibility $sPropDeclared.Visibility $sPropDeclared.Owner 'property' $sRootName $sKlass $true
                        $sStore = $state.Classes[$sPropDeclared.Owner].StaticValues
                        $sPres = ($sStore.ContainsKey($sRootName) -and -not (Test-PhpTypedCellUninitialized $sStore[$sRootName] $sStore $sRootName))
                        if ($sPres) {
                            $sCur = $sStore[$sRootName]
                            if (Is-PhpRefCell $sCur) { $sCur = $sCur.Value }
                            if (-not (Is-PhpObject $sCur)) {
                                Assert-PhpSetVisibility $sPropDeclared 'indirect'
                            }
                            if ($null -eq $sCur -and $op -ceq '=') {
                                if (Is-PhpRefCell $sStore[$sRootName]) {
                                    Set-PhpRefCellValue $sStore[$sRootName] (New-PhpArray) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) 'property_ref_auto_array'
                                    $sCur = $sStore[$sRootName].Value
                                } else {
                                    $sAutoCtx1 = [pscustomobject]@{ Display=((Format-PhpClassDisplayName ([string]$sPropDeclared.Owner)) + '::$' + $sRootName); Role='property_auto_array'; Policy=$null }
                                    $sAutoArr = Convert-PhpTypedValue (New-PhpArray) ([string]$sPropDeclared.TypeName) ('property ' + $sRootName) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) $sAutoCtx1
                                    $sStore[$sRootName] = $sAutoArr
                                    $sCur = $sAutoArr
                                }
                            }
                            $resolvedRootVal = $sCur
                            $usedFastRoot = $true
                        } else {
                            Assert-PhpSetVisibility $sPropDeclared 'indirect'
                            if ($op -ceq '=') {
                                if ($sStore.ContainsKey($sRootName) -and (Is-PhpRefCell $sStore[$sRootName])) {
                                    Set-PhpRefCellValue $sStore[$sRootName] (New-PhpArray) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) 'property_ref_auto_array'
                                    $sAutoArr = $sStore[$sRootName].Value
                                } else {
                                    $sAutoCtx2 = [pscustomobject]@{ Display=((Format-PhpClassDisplayName ([string]$sPropDeclared.Owner)) + '::$' + $sRootName); Role='property_auto_array'; Policy=$null }
                                    $sAutoArr = Convert-PhpTypedValue (New-PhpArray) ([string]$sPropDeclared.TypeName) ('property ' + $sRootName) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) $sAutoCtx2
                                    $sStore[$sRootName] = $sAutoArr
                                }
                                $resolvedRootVal = $sAutoArr
                                $usedFastRoot = $true
                            }
                        }
                    }
                } elseif ($indexChain.Count -gt 0 -and
                          $null -ne $walkNode -and $walkNode.Kind -in @('variable','dynamic_variable') -and
                          -not ($walkNode.Kind -eq 'variable' -and $walkNode.Name -ceq 'GLOBALS')) {
                    $wName = if ($walkNode.Kind -eq 'variable') { $walkNode.Name } else { Resolve-PhpDynamicVariableName $walkNode }
                    $wSlot = Get-PhpVariableSlot $wName
                    $wRootPresent = $wSlot.Store.ContainsKey($wSlot.Key)
                    $wRootRaw = if ($wRootPresent) { $wSlot.Store[$wSlot.Key] } else { $null }
                    $wRoot = if ($wRootPresent -and (Is-PhpRefCell $wRootRaw)) { $wRootRaw.Value } else { $wRootRaw }
                    if ($null -eq $wRoot -or ($wRoot -is [bool] -and -not $wRoot)) {
                        if ($wRoot -is [bool]) { Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated' }
                        $wAuto = New-PhpArray
                        if ($wRootPresent -and (Is-PhpRefCell $wRootRaw)) { Set-PhpRefCellValue $wRootRaw $wAuto ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) 'property_ref_auto_array' }
                        else { $wSlot.Store[$wSlot.Key] = $wAuto }
                        $wRoot = if ($wRootPresent -and (Is-PhpRefCell $wRootRaw)) { $wRootRaw.Value } else { $wAuto }
                    } elseif (Is-PhpStringValue $wRoot) {
                        $outerStrStep = $indexChain[$indexChain.Count - 1]
                        if ($null -eq $outerStrStep.Key) {
                            Throw-PhpError 'Error' '[] operator not supported for strings'
                        }
                        [void](ConvertTo-PhpStringOffset (Invoke-PhpExpr $outerStrStep.Key))
                        Throw-PhpError 'Error' 'Cannot use string offset as an array'
                    } elseif ((Is-PhpObject $wRoot) -and -not (Test-PhpSxeObject $wRoot) -and -not ($state.PreludeLoaded -and (Test-PhpInstanceOf $wRoot.Class 'ArrayAccess'))) {
                        Throw-PhpError 'Error' ('Cannot use object of type ' + (Format-PhpClassDisplayName $wRoot.Class) + ' as array')
                    } elseif (-not (Is-PhpArray $wRoot) -and -not (Is-PhpObject $wRoot)) {
                        Throw-PhpError 'Error' 'Cannot use a scalar value as an array'
                    }
                    if ((Is-PhpArray $wRoot) -or (Test-PhpSxeObject $wRoot) -or ($state.PreludeLoaded -and (Is-PhpObject $wRoot) -and (Test-PhpInstanceOf $wRoot.Class 'ArrayAccess'))) {
                        $curVal = $wRoot
                        for ($ci = $indexChain.Count - 1; $ci -ge 0; $ci--) {
                            $curStep = $indexChain[$ci]
                            $stepContainerType = 'array'
                            if (Test-PhpSxeObject $curVal) {
                                if ($null -eq $curStep.Key) {
                                    $curVal = Get-PhpSxeWriteIndex $curVal $null $true
                                } else {
                                    $stepKey = Invoke-PhpExpr $curStep.Key
                                    $curVal = Get-PhpSxeWriteIndex $curVal $stepKey $false
                                }
                                continue
                            }
                            if ((Is-PhpObject $curVal) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $curVal.Class 'ArrayAccess')) {
                                if ($curVal.Class -ieq 'WeakMap' -and $null -eq $curStep.Key) {
                                    Throw-PhpError 'Error' 'Cannot append to WeakMap'
                                }
                                $isAoStep = (Test-PhpInstanceOf $curVal.Class 'ArrayObject')
                                $ogMethod = Find-OptionalPhpMethod $curVal.Class 'offsetGet'
                                if ($isAoStep -and $null -ne $curStep.Key -and ($null -eq $ogMethod -or $ogMethod.Owner -ieq 'ArrayObject')) {
                                    $stepContainerType = Format-PhpClassDisplayName $curVal.Class
                                    $curVal = $curVal.ArrayData
                                } else {
                                if ($null -eq $curStep.Key -and $isAoStep) {
                                    Write-PhpDiagnostic 8 ('Indirect modification of overloaded element of ' + (Format-PhpClassDisplayName $curVal.Class) + ' has no effect')
                                    if ($null -eq $ogMethod -or $ogMethod.Owner -ieq 'ArrayObject') {
                                        $curVal = New-PhpArray
                                        continue
                                    }
                                    if ($ogMethod.Params.Count -gt 0 -and -not $ogMethod.Params[0].Variadic -and $null -eq $ogMethod.Params[0].Default) {
                                        Throw-PhpError 'ArgumentCountError' ((Format-PhpClassDisplayName $ogMethod.Owner) + '::' + $ogMethod.Name + '(): Argument #1 ($' + $ogMethod.Params[0].Name + ') not passed')
                                    }
                                    $aaNext = Invoke-PhpMethod $curVal 'offsetGet' @()
                                    if (-not (Is-PhpObject $aaNext)) { $aaNext = if ($null -eq $aaNext) { New-PhpArray } else { Copy-PhpValue $aaNext } }
                                    $curVal = $aaNext
                                    continue
                                }
                                $stepKey = if ($null -eq $curStep.Key) { $null } else { Invoke-PhpExpr $curStep.Key }
                                if ($null -ne $ogMethod -and $ogMethod.PSObject.Properties['ReturnByRef'] -and [bool]$ogMethod.ReturnByRef) {
                                    $prevAutoVivStep = ($state.ContainsKey('WeakMapAutoVivify') -and [bool]$state['WeakMapAutoVivify'])
                                    if ($curVal.Class -ieq 'WeakMap') { $state['WeakMapAutoVivify'] = $true }
                                    try {
                                        $stepCell = Invoke-PhpCallable $ogMethod @($stepKey) $curVal $ogMethod.Owner $null $true
                                    } finally {
                                        if ($curVal.Class -ieq 'WeakMap') { $state['WeakMapAutoVivify'] = $prevAutoVivStep }
                                    }
                                    if ($null -eq $stepCell.Value) { $stepCell.Value = New-PhpArray }
                                    $curVal = $stepCell.Value
                                } else {
                                    $aaNext = Invoke-PhpMethod $curVal 'offsetGet' @($stepKey)
                                    if (-not (Is-PhpObject $aaNext)) {
                                        Write-PhpDiagnostic 8 ('Indirect modification of overloaded element of ' + (Format-PhpClassDisplayName $curVal.Class) + ' has no effect')
                                        $aaNext = if ($null -eq $aaNext) { New-PhpArray } else { Copy-PhpValue $aaNext }
                                    }
                                    $curVal = $aaNext
                                }
                                continue
                                }
                            }
                            if (Is-PhpArray $curVal) {
                                $stepKey = if ($null -eq $curStep.Key) { $null } else { Invoke-PhpExpr $curStep.Key }
                                Separate-PhpReferenceBacking $curVal
                                $tKey = if ($null -eq $curStep.Key) { Allocate-PhpAppendKey $curVal } else { To-PhpKey $stepKey $false $stepContainerType }
                                if ($tKey.IsInteger) { Update-PhpNextIndex $curVal ([long]$tKey.IntegerValue) }
                                if (-not $curVal.Items.Contains($tKey)) {
                                    $nextArr = New-PhpArray
                                    $curVal.Items[$tKey] = $nextArr
                                    Add-PhpTraversalEntry $curVal $tKey
                                    $curVal = $nextArr
                                } else {
                                    $nextItem = $curVal.Items[$tKey]
                                    if (Is-PhpRefCell $nextItem) {
                                        if ($null -eq $nextItem.Value) { $nextItem.Value = New-PhpArray }
                                        elseif ($nextItem.Value -is [bool] -and -not $nextItem.Value -and ($isCli -or $PhpDiagnostics)) {
                                            Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated'
                                            if ($null -ne $state.ErrorHandler) {
                                                $wSlotChk1 = Get-PhpVariableSlot $wName
                                                $wRawChk1 = if ($wSlotChk1.Store.ContainsKey($wSlotChk1.Key)) { $wSlotChk1.Store[$wSlotChk1.Key] } else { $null }
                                                $wValChk1 = if (Is-PhpRefCell $wRawChk1) { $wRawChk1.Value } else { $wRawChk1 }
                                                if (-not [object]::ReferenceEquals($wValChk1, $wRoot)) { return }
                                            }
                                            $nextItem.Value = New-PhpArray
                                        }
                                        $curVal = $nextItem.Value
                                    } elseif ($null -eq $nextItem) {
                                        $nextArr = New-PhpArray
                                        $curVal.Items[$tKey] = $nextArr
                                        $curVal = $nextArr
                                    } elseif ($nextItem -is [bool] -and -not $nextItem -and ($isCli -or $PhpDiagnostics)) {
                                        Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated'
                                        if ($null -ne $state.ErrorHandler) {
                                            $wSlotChk2 = Get-PhpVariableSlot $wName
                                            $wRawChk2 = if ($wSlotChk2.Store.ContainsKey($wSlotChk2.Key)) { $wSlotChk2.Store[$wSlotChk2.Key] } else { $null }
                                            $wValChk2 = if (Is-PhpRefCell $wRawChk2) { $wRawChk2.Value } else { $wRawChk2 }
                                            if (-not [object]::ReferenceEquals($wValChk2, $wRoot)) { return }
                                        }
                                        $nextArr = New-PhpArray
                                        $curVal.Items[$tKey] = $nextArr
                                        $curVal = $nextArr
                                    } else {
                                        $curVal = $nextItem
                                    }
                                }
                            } else {
                                if ($null -eq $curStep.Key) {
                                    if (Is-PhpStringValue $curVal) { Throw-PhpError 'Error' '[] operator not supported for strings' }
                                    if (Is-PhpObject $curVal) { Throw-PhpError 'Error' ('Cannot use object of type ' + (Format-PhpClassDisplayName $curVal.Class) + ' as array') }
                                    Throw-PhpError 'Error' 'Cannot use a scalar value as an array'
                                }
                                $stepKey = Invoke-PhpExpr $curStep.Key
                                $curVal = Get-PhpArrayItem $curVal $stepKey
                            }
                        }
                        $resolvedIndexBase = $curVal
                        $hasResolvedIndexBase = $true
                    }
                }
            }
            if ($node.Kind -eq 'array') {
                if ($op -cne '=') {
                    throw 'ALL PHP: Destructuring requires array and plain assignment'
                }
                if (-not (Is-PhpArray $value)) {
                    if (-not ($isCli -or $PhpDiagnostics)) {
                        throw 'ALL PHP: Destructuring requires array and plain assignment'
                    }
                    if ($null -ne $value -and $value -is [pscustomobject] -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -in @('closure','first_class_callable')) {
                        Throw-PhpError 'Error' 'Cannot use object of type Closure as array' 'ALL PHP: Destructuring requires array and plain assignment'
                    }
                    if ((Is-PhpObject $value) -and -not ($value.PSObject.Properties['IsPhpResource'] -and [bool]$value.IsPhpResource)) {
                        Ensure-PhpPrelude
                        if (-not (Test-PhpInstanceOf $value.Class 'ArrayAccess')) {
                            Throw-PhpError 'Error' ('Cannot use object of type ' + (Format-PhpClassDisplayName ([string]$value.Class)) + ' as array') 'ALL PHP: Destructuring requires array and plain assignment'
                        }
                        $ogMethod = Find-OptionalPhpMethod $value.Class 'offsetGet'
                        $ogReturnsByRef = ($null -ne $ogMethod -and $ogMethod.PSObject.Properties['ReturnByRef'] -and [bool]$ogMethod.ReturnByRef)
                        $numeric = [long]0
                        foreach ($item in $node.Entries) {
                            if ($item.PSObject.Properties['Skipped'] -and $item.Skipped) { $numeric++; continue }
                            if ($item.Spread) {
                                Throw-PhpStrictCompileError 'Spread operator is not supported in assignments' ([long]$state.Line) 'ALL PHP: Cannot unpack into a destructuring target'
                            }
                            $key = $numeric
                            if ($null -ne $item.Key) { $key = Invoke-PhpExpr $item.Key } else { $numeric++ }
                            if ($item.PSObject.Properties['ByReference'] -and $item.ByReference) {
                                if ($ogReturnsByRef) {
                                    $ogCell = Invoke-PhpCallable $ogMethod @($key) $value $ogMethod.Owner $null $true
                                    [void](Set-PhpReferenceTarget $item.Value $ogCell)
                                } else {
                                    $part = Invoke-PhpMethod $value 'offsetGet' @($key)
                                    Write-PhpDiagnostic 8 ('Indirect modification of overloaded element of ' + (Format-PhpClassDisplayName ([string]$value.Class)) + ' has no effect')
                                    $tmpCell = [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $part) }
                                    [void](Set-PhpReferenceTarget $item.Value $tmpCell)
                                }
                                continue
                            }
                            if ($item.Value.Kind -ceq 'array' -and (Test-PhpDestructuringHasByRef $item.Value)) {
                                if ($ogReturnsByRef) {
                                    $ogCell = Invoke-PhpCallable $ogMethod @($key) $value $ogMethod.Owner $null $true
                                    if ($null -eq $ogCell.Value) { $ogCell.Value = New-PhpArray }
                                    Set-LValue $item.Value $ogCell.Value '='
                                } else {
                                    $part = Invoke-PhpMethod $value 'offsetGet' @($key)
                                    Write-PhpDiagnostic 8 ('Indirect modification of overloaded element of ' + (Format-PhpClassDisplayName ([string]$value.Class)) + ' has no effect')
                                    Set-LValue $item.Value (Copy-PhpValue $part) '='
                                }
                                continue
                            }
                            $part = if ($ogReturnsByRef) {
                                $ogValCell = Invoke-PhpCallable $ogMethod @($key) $value $ogMethod.Owner $null $true
                                if (Is-PhpRefCell $ogValCell) { $ogValCell.Value } else { $ogValCell }
                            } else {
                                Invoke-PhpMethod $value 'offsetGet' @($key)
                            }
                            Set-LValue $item.Value $part '='
                        }
                        return
                    }
                    $numeric = [long]0
                    $valTypeName = if ($null -ne $value) { Get-PhpBuiltinTypeName $value } else { '' }
                    foreach ($item in $node.Entries) {
                        if ($item.PSObject.Properties['Skipped'] -and $item.Skipped) { $numeric++; continue }
                        if ($item.Spread) {
                            Throw-PhpStrictCompileError 'Spread operator is not supported in assignments' ([long]$state.Line) 'ALL PHP: Cannot unpack into a destructuring target'
                        }
                        if ($null -ne $item.Key) { [void](Invoke-PhpExpr $item.Key) } else { $numeric++ }
                        if ((Is-PhpStringValue $value) -and (
                            ($item.PSObject.Properties['ByReference'] -and [bool]$item.ByReference) -or
                            ($item.Value.Kind -ceq 'array' -and (Test-PhpDestructuringHasByRef $item.Value))
                        )) {
                            Throw-PhpError 'Error' 'Cannot create references to/from string offsets'
                        }
                        if ($null -ne $value) {
                            Write-PhpDiagnostic 2 ('Cannot use ' + $valTypeName + ' as array')
                        }
                        Set-LValue $item.Value $null '='
                    }
                    return
                }
                $numeric = [long]0
                foreach ($item in $node.Entries) {
                    if ($item.PSObject.Properties['Skipped'] -and $item.Skipped) {
                        $numeric++
                        continue
                    }
                    if ($item.Spread) {
                        Throw-PhpStrictCompileError 'Spread operator is not supported in assignments' ([long]$state.Line) 'ALL PHP: Cannot unpack into a destructuring target'
                    }
                    $key=$numeric
                    if ($null -ne $item.Key) { $key=Invoke-PhpExpr $item.Key }
                    else { $numeric++ }
                    if ($item.Value.Kind -notin @('variable','dynamic_variable','index','property','static_property','array')) {
                        throw 'ALL PHP: Invalid destructuring target'
                    }
                    if ($item.PSObject.Properties['ByReference'] -and $item.ByReference) {
                        if ($item.Value.Kind -eq 'array') {
                            throw 'ALL PHP: Cannot assign reference to list'
                        }
                        Separate-PhpReferenceBacking $value
                        $tKey = To-PhpKey $key
                        if ($tKey.IsInteger) { Update-PhpNextIndex $value ([long]$tKey.IntegerValue) }
                        if ($value.Items.Contains($tKey)) {
                            $existing = $value.Items[$tKey]
                            if (Is-PhpRefCell $existing) { $cell = $existing }
                            else {
                                $cell = [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $existing) }
                                $value.Items[$tKey] = $cell
                            }
                        } else {
                            $cell = [pscustomobject]@{ PhpType='refcell'; Value=$null }
                            $value.Items[$tKey] = $cell
                        }
                        $value.ReferenceCellsKnownAbsent = $false
                        Add-PhpTraversalEntry $value $tKey
                        [void](Set-PhpReferenceTarget $item.Value $cell)
                        continue
                    }
                    if ($item.Value.Kind -ceq 'array' -and (Test-PhpDestructuringHasByRef $item.Value)) {
                        Separate-PhpReferenceBacking $value
                        $tKey = To-PhpKey $key
                        if ($tKey.IsInteger) { Update-PhpNextIndex $value ([long]$tKey.IntegerValue) }
                        $subVal = $null
                        if ($value.Items.Contains($tKey)) {
                            $subSlot = $value.Items[$tKey]
                            if (Is-PhpRefCell $subSlot) {
                                if ($null -eq $subSlot.Value -or ($subSlot.Value -is [bool] -and -not $subSlot.Value)) {
                                    $subSlot.Value = New-PhpArray
                                }
                                $subVal = $subSlot.Value
                            } else {
                                if ($null -eq $subSlot -or ($subSlot -is [bool] -and -not $subSlot)) {
                                    $subSlot = New-PhpArray
                                    $value.Items[$tKey] = $subSlot
                                }
                                $subVal = $subSlot
                            }
                        } else {
                            $subVal = New-PhpArray
                            $value.Items[$tKey] = $subVal
                            Add-PhpTraversalEntry $value $tKey
                        }
                        Set-LValue $item.Value $subVal '='
                        continue
                    }
                    $found=$false
                    $part=$null
                    try { $part=Get-PhpArrayItem $value $key; $found=$true }
                    catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        if ($_.Exception.Message -notlike 'ALL PHP: Undefined array key*') { throw }
                    }
                    if (-not $found) { $part=$null }
                    Set-LValue $item.Value $part '='
                }
                return
            }
            if ($node.Kind -eq 'property' -and $node.NullSafe) {
                throw 'ALL PHP: Cannot use nullsafe access as assignment target'
            }
            if ($op -cne '=') {
                if ($node.Kind -ceq 'static_property') {
                    $sKlass = Resolve-PhpClassNode $node.Base
                    $sPropName = Resolve-PhpMemberNodeName $node
                    $sProp = Find-PhpProperty $sKlass $sPropName $true
                    if ($null -ne $sProp) {
                        Ensure-PhpClassStaticsInitialized ([string]$sProp.Owner)
                        Assert-PhpVisibility $sProp.Visibility $sProp.Owner 'property' $sPropName $sKlass $true
                        Assert-PhpSetVisibility $sProp 'indirect'
                    }
                    $node = [pscustomobject]@{ Kind='static_property'; Base=[pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes $sKlass) }; Name=$sPropName }
                } elseif ($node.Kind -ceq 'property') {
                    $pBase = Resolve-PhpPropertyWriteBase $node.Base $false
                    Assert-PhpNotIncompleteObject $pBase 'modify a property on'
                    $pName = Resolve-PhpMemberNodeName $node
                    if (-not (Is-PhpObject $pBase)) {
                        if ($null -ne $pBase -and $pBase -is [pscustomobject] -and $pBase.PSObject.Properties['PhpType'] -and $pBase.PhpType -in @('closure','first_class_callable')) {
                            Throw-PhpError 'Error' ('Cannot create dynamic property Closure::$' + $pName) 'ALL PHP: Cannot create dynamic property on Closure'
                        }
                        Throw-PhpError 'Error' ('Attempt to assign property "' + $pName + '" on ' + (Get-PhpStrictUnionActualType $pBase)) 'ALL PHP: Property assignment requires object'
                    }
                    if ((Test-PhpSxeObject $pBase) -and [string]::IsNullOrEmpty($pName)) {
                        Throw-PhpError 'ValueError' 'Cannot create element with an empty name'
                    }
                    $opDynEmitted = $false
                    if ((Is-PhpObject $pBase) -and $pBase.Class -ne 'stdClass' -and $null -eq (Find-PhpPropertyForScope $pBase.Class $pName $false) -and $null -eq (Find-OptionalPhpMethod $pBase.Class '__get') -and $null -eq (Find-OptionalPhpMethod $pBase.Class '__set')) {
                        Invoke-PhpDynamicPropCreateDeprecationIfNeeded $pBase $pName
                        $opDynEmitted = $true
                    }
                    $node = [pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$pBase }; Name=$pName; NullSafe=[bool]$node.NullSafe; DynamicDeprecationEmitted=$opDynEmitted }
                }
                $handledPrevious = $false
                $previous = $null
                if ($node.Kind -ceq 'index') {
                    if ($node.Base.Kind -eq 'variable' -and $node.Base.Name -ceq 'GLOBALS') {
                        if ($null -eq $node.Key) { throw 'ALL PHP: Cannot append to $GLOBALS' }
                        $gKey = Get-PhpHostText (To-PhpBytes (Invoke-PhpExpr $node.Key))
                        $preEvaluatedIndexKey = $gKey; $hasPreEvaluatedIndexKey = $true
                        if ($state.Globals.ContainsKey($gKey)) {
                            $previous = $state.Globals[$gKey]
                            if (Is-PhpRefCell $previous) { $previous = $previous.Value }
                        } else {
                            if ($PhpDiagnostics -or $isCli) { Write-PhpDiagnostic 2 ('Undefined global variable $' + $gKey) }
                            $previous = $null
                        }
                        $handledPrevious = $true
                    } else {
                        if (-not $hasResolvedIndexBase -and $null -ne $node.Key -and (Test-PhpHasTemporaryValueRoot $node.Base)) {
                            $tmpCompound = Resolve-PhpTempIndexChainForRW $node.Base
                            if ($tmpCompound.Handled) {
                                $resolvedIndexBase = $tmpCompound.BaseValue
                                $hasResolvedIndexBase = $true
                                $node = [pscustomobject]@{
                                    Kind='index'
                                    Base=[pscustomobject]@{ Kind='literal'; Value=$tmpCompound.BaseValue; IsTemporary=$true }
                                    Key=$node.Key
                                }
                            }
                        }
                        if (-not $hasResolvedIndexBase) {
                            $resolvedIndexBase=Invoke-PhpExpr $node.Base;$hasResolvedIndexBase=$true
                        }
                        if ($node.Base.Kind -in @('variable','dynamic_variable','property','static_property','refcell_target') -and
                            ($null -eq $resolvedIndexBase -or (($isCli -or $PhpDiagnostics) -and $resolvedIndexBase -is [bool] -and -not $resolvedIndexBase))) {
                            if ($resolvedIndexBase -is [bool]) {
                                Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated'
                            }
                            $avNewArr = New-PhpArray
                            if ($node.Base.Kind -ceq 'refcell_target') {
                                Set-PhpRefCellValue $node.Base.Cell $avNewArr ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) 'property_ref_auto_array'
                                $resolvedIndexBase = $node.Base.Cell.Value
                            } else {
                                Set-LValue $node.Base $avNewArr '='
                                if ($node.Base.Kind -in @('variable','dynamic_variable')) {
                                    $avName = if ($node.Base.Kind -ceq 'variable') { $node.Base.Name } else { Resolve-PhpDynamicVariableName $node.Base }
                                    $avSlot = Get-PhpVariableSlot $avName
                                    if ($avSlot.Store.ContainsKey($avSlot.Key)) {
                                        $avRaw = $avSlot.Store[$avSlot.Key]
                                        $resolvedIndexBase = if (Is-PhpRefCell $avRaw) { $avRaw.Value } else { $avRaw }
                                    }
                                } else {
                                    $resolvedIndexBase = Invoke-PhpExpr $node.Base
                                }
                            }
                        }
                        if (Is-PhpStringValue $resolvedIndexBase) {
                            if ($null -eq $node.Key) { Throw-PhpError 'Error' '[] operator not supported for strings' }
                            [void](ConvertTo-PhpStringOffset (Invoke-PhpExpr $node.Key))
                            Throw-PhpError 'Error' 'Cannot use assign-op operators with string offsets'
                        }
                        if ($null -ne $resolvedIndexBase -and -not (Is-PhpArray $resolvedIndexBase) -and -not (Is-PhpObject $resolvedIndexBase) -and -not ($resolvedIndexBase -is [bool] -and -not $resolvedIndexBase)) {
                            Throw-PhpError 'Error' 'Cannot use a scalar value as an array' 'ALL PHP: Index assignment requires array'
                        }
                        if ((Test-PhpSxeObject $resolvedIndexBase) -and $null -ne $node.Key) {
                            $arrKeyVal = Invoke-PhpExpr $node.Key
                            $preEvaluatedIndexKey = $arrKeyVal; $hasPreEvaluatedIndexKey = $true
                            $previous = Get-PhpSxeIndexValue $resolvedIndexBase $arrKeyVal
                            $handledPrevious = $true
                        } elseif ((Is-PhpObject $resolvedIndexBase) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $resolvedIndexBase.Class 'ArrayAccess')) {
                            $aaKey = if ($null -eq $node.Key) { $null } else { Invoke-PhpExpr $node.Key }
                            $preEvaluatedIndexKey = $aaKey; $hasPreEvaluatedIndexKey = $true
                            $previous = Invoke-PhpMethod $resolvedIndexBase 'offsetGet' @($aaKey)
                            $handledPrevious = $true
                        } elseif ($null -eq $node.Key) {
                            if (Is-PhpArray $resolvedIndexBase) {
                                $appKey = Allocate-PhpAppendKey $resolvedIndexBase
                                $preEvaluatedIndexKey = Get-PhpKeyValue $appKey
                                $hasPreEvaluatedIndexKey = $true
                                $previous = $null
                                $handledPrevious = $true
                            } elseif ($null -eq $resolvedIndexBase -or ($resolvedIndexBase -is [bool] -and -not $resolvedIndexBase)) {
                                $previous = $null
                                $handledPrevious = $true
                            } else {
                                Throw-PhpRuntimeFatalError 'Cannot use [] for reading' 'ALL PHP: Cannot read an empty [] index'
                            }
                        } else {
                            $arrKeyVal = Invoke-PhpExpr $node.Key
                            if ($null -eq $resolvedIndexBase -or ($resolvedIndexBase -is [bool] -and -not $resolvedIndexBase)) {
                                $resolvedPhpKey = To-PhpKey $arrKeyVal
                                $preEvaluatedIndexKey = $resolvedPhpKey; $hasPreEvaluatedIndexKey = $true
                                $previous = Get-PhpArrayItem (New-PhpArray) $resolvedPhpKey
                            } elseif (Is-PhpArray $resolvedIndexBase) {
                                $resolvedPhpKey = To-PhpKey $arrKeyVal
                                $preEvaluatedIndexKey = $resolvedPhpKey; $hasPreEvaluatedIndexKey = $true
                                $wasMissingDimKey = (-not $resolvedIndexBase.Items.Contains($resolvedPhpKey))
                                $previous = Get-PhpArrayItem $resolvedIndexBase $resolvedPhpKey
                                if ($wasMissingDimKey -and $resolvedIndexBase.Items.Contains($resolvedPhpKey)) {
                                    if ($null -ne $AssignmentResult) {
                                        $AssignmentResult | Add-Member -NotePropertyName HasValue -NotePropertyValue $true -Force
                                        $AssignmentResult | Add-Member -NotePropertyName Value -NotePropertyValue $null -Force
                                    }
                                    return
                                }
                            } else {
                                $preEvaluatedIndexKey = $arrKeyVal; $hasPreEvaluatedIndexKey = $true
                                $previous = Get-PhpArrayItem $resolvedIndexBase $arrKeyVal
                            }
                            $handledPrevious = $true
                        }
                    }
                }
                if (-not $handledPrevious) {
                    $previous = Get-LValue $node
                }
                switch ($op) {
                    '+=' {
                        if ((Is-PhpArray $previous) -and (Is-PhpArray $value)) {
                            $union = Copy-PhpValue $previous
                            foreach ($key in $value.Items.Keys) {
                                if (-not $union.Items.Contains($key)) {
                                    Set-PhpArrayItem $union (Get-PhpKeyValue $key) $value.Items[$key] $false
                                }
                            }
                            $value = $union
                        } elseif ((Test-PhpBcMathNumber $previous) -or (Test-PhpBcMathNumber $value)) {
                            $value = Invoke-PhpBcMathBinaryOp $previous $value '+'
                        } elseif ((Test-PhpGmpObject $previous) -or (Test-PhpGmpObject $value)) {
                            $value = Invoke-PhpGmpBinaryOp $previous $value '+'
                        } else {
                            $nums = Convert-PhpBinaryNumericOperands $previous $value '+'
                            $value = Php-Add $nums[0] $nums[1]
                        }
                    }
                    '-=' {
                        if ((Test-PhpBcMathNumber $previous) -or (Test-PhpBcMathNumber $value)) { $value = Invoke-PhpBcMathBinaryOp $previous $value '-' }
                        elseif ((Test-PhpGmpObject $previous) -or (Test-PhpGmpObject $value)) { $value = Invoke-PhpGmpBinaryOp $previous $value '-' }
                        else { $nums = Convert-PhpBinaryNumericOperands $previous $value '-'; $value = Php-Sub $nums[0] $nums[1] }
                    }
                    '.=' {
                        $prevB = To-PhpBytes $previous
                        $addB = To-PhpBytes $value
                        $value = $prevB.Concat($addB)
                        if ($state.MemoryLimitBytes -ge 0 -and $addB.Length -gt 0) {
                            Add-PhpMemoryAllocation $addB.Length
                        }
                    }
                    '*=' {
                        if ((Test-PhpBcMathNumber $previous) -or (Test-PhpBcMathNumber $value)) { $value = Invoke-PhpBcMathBinaryOp $previous $value '*' }
                        elseif ((Test-PhpGmpObject $previous) -or (Test-PhpGmpObject $value)) { $value = Invoke-PhpGmpBinaryOp $previous $value '*' }
                        else { $nums = Convert-PhpBinaryNumericOperands $previous $value '*'; $value = Php-Mul $nums[0] $nums[1] }
                    }
                    '/=' {
                        if ((Test-PhpBcMathNumber $previous) -or (Test-PhpBcMathNumber $value)) { $value = Invoke-PhpBcMathBinaryOp $previous $value '/' }
                        elseif ((Test-PhpGmpObject $previous) -or (Test-PhpGmpObject $value)) { $value = Invoke-PhpGmpBinaryOp $previous $value '/' }
                        else { $nums = Convert-PhpBinaryNumericOperands $previous $value '/'; $value = Php-Div $nums[0] $nums[1] }
                    }
                    '%=' {
                        if ((Test-PhpBcMathNumber $previous) -or (Test-PhpBcMathNumber $value)) { $value = Invoke-PhpBcMathBinaryOp $previous $value '%' }
                        elseif ((Test-PhpGmpObject $previous) -or (Test-PhpGmpObject $value)) { $value = Invoke-PhpGmpBinaryOp $previous $value '%' }
                        else { Assert-PhpBinaryNumericOperands $previous $value '%'; $value = Php-Mod $previous $value }
                    }
                    '&=' {
                        if ((Test-PhpGmpObject $previous) -or (Test-PhpGmpObject $value)) { $value = Invoke-PhpGmpBinaryOp $previous $value '&' }
                        elseif ((Is-PhpStringValue $previous) -and (Is-PhpStringValue $value)) { $value=(To-PhpBytes $previous).Bitwise((To-PhpBytes $value),[char]'&') }
                        else { Assert-PhpBinaryNumericOperands $previous $value '&'; $value = [long]((ConvertTo-PhpModOperandInt $previous) -band (ConvertTo-PhpModOperandInt $value)) }
                    }
                    '|=' {
                        if ((Test-PhpGmpObject $previous) -or (Test-PhpGmpObject $value)) { $value = Invoke-PhpGmpBinaryOp $previous $value '|' }
                        elseif ((Is-PhpStringValue $previous) -and (Is-PhpStringValue $value)) { $value=(To-PhpBytes $previous).Bitwise((To-PhpBytes $value),[char]'|') }
                        else { Assert-PhpBinaryNumericOperands $previous $value '|'; $value = [long]((ConvertTo-PhpModOperandInt $previous) -bor (ConvertTo-PhpModOperandInt $value)) }
                    }
                    '^=' {
                        if ((Test-PhpGmpObject $previous) -or (Test-PhpGmpObject $value)) { $value = Invoke-PhpGmpBinaryOp $previous $value '^' }
                        elseif ((Is-PhpStringValue $previous) -and (Is-PhpStringValue $value)) { $value=(To-PhpBytes $previous).Bitwise((To-PhpBytes $value),[char]'^') }
                        else { Assert-PhpBinaryNumericOperands $previous $value '^'; $value = [long]((ConvertTo-PhpModOperandInt $previous) -bxor (ConvertTo-PhpModOperandInt $value)) }
                    }
                    '<<=' {
                        if ((Test-PhpGmpObject $previous) -or (Test-PhpGmpObject $value)) { $value = Invoke-PhpGmpBinaryOp $previous $value '<<' }
                        else { Assert-PhpBinaryNumericOperands $previous $value '<<'; $value = Php-Shift $previous $value $true }
                    }
                    '>>=' {
                        if ((Test-PhpGmpObject $previous) -or (Test-PhpGmpObject $value)) { $value = Invoke-PhpGmpBinaryOp $previous $value '>>' }
                        else { Assert-PhpBinaryNumericOperands $previous $value '>>'; $value = Php-Shift $previous $value $false }
                    }
                    '**=' {
                        if ((Test-PhpBcMathNumber $previous) -or (Test-PhpBcMathNumber $value)) { $value = Invoke-PhpBcMathBinaryOp $previous $value '**' }
                        elseif ((Test-PhpGmpObject $previous) -or (Test-PhpGmpObject $value)) { $value = Invoke-PhpGmpBinaryOp $previous $value '**' }
                        else { $nums = Convert-PhpBinaryNumericOperands $previous $value '**'; $value = Php-Pow $nums[0] $nums[1] }
                    }
                }
                if ($null -ne $AssignmentResult) {
                    $AssignmentResult | Add-Member -NotePropertyName HasValue -NotePropertyValue $true -Force
                    $AssignmentResult.Value = $value
                }
            }
            if ($node.Kind -eq 'dynamic_variable') {
                $dvName = Resolve-PhpDynamicVariableName $node
                if ((Test-PhpRawNameEqual $dvName 'this')) {
                    Throw-PhpError 'Error' 'Cannot re-assign $this' 'ALL PHP: Cannot re-assign $this'
                }
                Set-PhpVariableValue $dvName $value
                if ($null -ne $AssignmentResult) {
                    $vSlotRes = Get-PhpVariableSlot $dvName
                    if ($null -ne $vSlotRes -and $vSlotRes.Store.ContainsKey($vSlotRes.Key) -and (Is-PhpRefCell $vSlotRes.Store[$vSlotRes.Key])) {
                        $AssignmentResult | Add-Member -NotePropertyName HasValue -NotePropertyValue $true -Force
                        $AssignmentResult | Add-Member -NotePropertyName Value -NotePropertyValue $vSlotRes.Store[$vSlotRes.Key].Value -Force
                    }
                }
                return
            }
            if ($node.Kind -eq 'variable') {
                if ($node.Name -ceq 'this') {
                    Throw-PhpStrictCompileError 'Cannot re-assign $this' ([long]$state.Line) 'ALL PHP: Cannot re-assign $this'
                }
                Set-PhpVariableValue $node.Name $value
                if ($null -ne $AssignmentResult) {
                    $vSlotRes = Get-PhpVariableSlot $node.Name
                    if ($null -ne $vSlotRes -and $vSlotRes.Store.ContainsKey($vSlotRes.Key) -and (Is-PhpRefCell $vSlotRes.Store[$vSlotRes.Key])) {
                        $AssignmentResult | Add-Member -NotePropertyName HasValue -NotePropertyValue $true -Force
                        $AssignmentResult | Add-Member -NotePropertyName Value -NotePropertyValue $vSlotRes.Store[$vSlotRes.Key].Value -Force
                    }
                }
                return
            }
            if ($node.Kind -eq 'static_property') {
                Set-PhpStaticProperty $node $value $AssignmentResult
                return
            }
            if ($node.Kind -eq 'index') {
                if ((-not $hasResolvedIndexBase -or $null -eq $resolvedIndexBase) -and
                    $node.Base.Kind -ceq 'dynamic_variable' -and
                    $null -ne $node.Base.NameExpr -and
                    $node.Base.NameExpr.Kind -ceq 'variable' -and
                    $null -ne $node.Key -and
                    -not $hasPreEvaluatedIndexKey) {
                    $preEvaluatedIndexKey = Invoke-PhpExpr $node.Key
                    $hasPreEvaluatedIndexKey = $true
                }
                if ($node.Base.Kind -eq 'variable' -and $node.Base.Name -ceq 'GLOBALS') {
                    if ($null -eq $node.Key) { throw 'ALL PHP: Cannot append to $GLOBALS' }
                    $gKey = if ($hasPreEvaluatedIndexKey) { [string]$preEvaluatedIndexKey } else { Get-PhpHostText (To-PhpBytes (Invoke-PhpExpr $node.Key)) }
                    if ($state.Globals.ContainsKey($gKey) -and (Is-PhpRefCell $state.Globals[$gKey])) {
                        $state.Globals[$gKey].Value = Copy-PhpValue $value
                    } else {
                        $state.Globals[$gKey] = Copy-PhpValue $value
                    }
                    return
                }
                if ((-not $hasResolvedIndexBase -or $null -eq $resolvedIndexBase) -and $node.Base.Kind -in @('variable','dynamic_variable')) {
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
                        Set-PhpVariableValue $baseName (New-PhpArray) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) 'property_ref_auto_array'
                    }
                }
                $base = if ($hasResolvedIndexBase) {
                    $resolvedIndexBase
                } elseif ($node.Base.Kind -ceq 'index' -and (Test-PhpHasTemporaryValueRoot $node.Base)) {
                    $parentTmpVal = $null
                    $state.QuietDepth++
                    try { $parentTmpVal = Invoke-PhpExpr $node.Base.Base }
                    catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        if ($_.Exception.Message -notlike 'ALL PHP: Undefined *') { throw }
                    }
                    finally { $state.QuietDepth-- }
                    if (Is-PhpStringValue $parentTmpVal) {
                        if ($null -eq $node.Base.Key) { Throw-PhpError 'Error' '[] operator not supported for strings' }
                        [void](ConvertTo-PhpStringOffset (Invoke-PhpExpr $node.Base.Key))
                        Throw-PhpError 'Error' 'Cannot use string offset as an array'
                    }
                    $stepTmpKey = if ($null -eq $node.Base.Key) {
                        Throw-PhpRuntimeFatalError 'Cannot use [] for reading' 'ALL PHP: Cannot read an empty [] index'
                    } else { Invoke-PhpExpr $node.Base.Key }
                    $qTmpBase = $null
                    $state.QuietDepth++
                    try { $qTmpBase = Get-PhpArrayItem $parentTmpVal $stepTmpKey }
                    catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        if ($_.Exception.Message -notlike 'ALL PHP: Undefined *') { throw }
                    }
                    finally { $state.QuietDepth-- }
                    $qTmpBase
                } elseif ($node.Base.Kind -in @('index','property','static_property')) {
                    $qBase = $null
                    $state.QuietDepth++
                    try { $qBase = Invoke-PhpExpr $node.Base }
                    catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        if ($_.Exception.Message -notlike 'ALL PHP: Undefined *') { throw }
                    }
                    finally { $state.QuietDepth-- }
                    $qBase
                } else {
                    Invoke-PhpExpr $node.Base
                }
                $append = ($null -eq $node.Key -and -not $hasPreEvaluatedIndexKey)
                $key = $null
                if ($hasPreEvaluatedIndexKey) { $key = $preEvaluatedIndexKey }
                elseif (-not $append) { $key = Invoke-PhpExpr $node.Key }
                if ($null -eq $base -and (Test-PhpHasTemporaryValueRoot $node.Base)) {
                    return
                }
                if ($node.Base.Kind -in @('variable','dynamic_variable','index','property','static_property','refcell_target') -and
                    ($null -eq $base -or (($isCli -or $PhpDiagnostics) -and $base -is [bool] -and -not $base))) {
                    if ($base -is [bool]) {
                        Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated'
                    }
                    $newArr = New-PhpArray
                    $storedArr = $null
                    if ($node.Base.Kind -ceq 'refcell_target') {
                        Set-PhpRefCellValue $node.Base.Cell $newArr ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) 'property_ref_auto_array'
                        $storedArr = $node.Base.Cell.Value
                    } else {
                        Set-LValue $node.Base $newArr '='
                        if ($node.Base.Kind -in @('variable','dynamic_variable')) {
                            $bName = if ($node.Base.Kind -ceq 'variable') { $node.Base.Name } else { Resolve-PhpDynamicVariableName $node.Base }
                            $bSlot = Get-PhpVariableSlot $bName
                            if ($bSlot.Store.ContainsKey($bSlot.Key)) {
                                $bRaw = $bSlot.Store[$bSlot.Key]
                                $storedArr = if (Is-PhpRefCell $bRaw) { $bRaw.Value } else { $bRaw }
                            }
                        } else {
                            $storedArr = Invoke-PhpExpr $node.Base
                        }
                    }
                    if (Is-PhpArray $storedArr) {
                        Set-PhpArrayItem $storedArr $key $value $append
                        if ($null -ne $AssignmentResult -and -not $append) {
                            $prevAssignResQ = $state.QuietDepth; $state.QuietDepth++
                            try { $tkRes = To-PhpKey $key $true 'array' $true } finally { $state.QuietDepth = $prevAssignResQ }
                            if ($storedArr.Items.Contains($tkRes) -and (Is-PhpRefCell $storedArr.Items[$tkRes])) {
                                $AssignmentResult | Add-Member -NotePropertyName HasValue -NotePropertyValue $true -Force
                                $AssignmentResult | Add-Member -NotePropertyName Value -NotePropertyValue $storedArr.Items[$tkRes].Value -Force
                            }
                        }
                    }
                    return
                }
                if (Is-PhpStringValue $base) {
                    if ($append) { Throw-PhpError 'Error' '[] operator not supported for strings' }
                    $offset=ConvertTo-PhpStringOffset $key
                    if ($null -ne $state.ErrorHandler) {
                        $strWalkRoot = $node.Base
                        while ($null -ne $strWalkRoot -and $strWalkRoot.PSObject.Properties['Kind'] -and $strWalkRoot.Kind -ceq 'index') {
                            $strWalkRoot = $strWalkRoot.Base
                        }
                        if ($null -ne $strWalkRoot -and $strWalkRoot.PSObject.Properties['Kind'] -and $strWalkRoot.Kind -in @('variable','dynamic_variable')) {
                            $strRootName = if ($strWalkRoot.Kind -ceq 'variable') { $strWalkRoot.Name } else { Resolve-PhpDynamicVariableName $strWalkRoot }
                            $strRootSlot = Get-PhpVariableSlot $strRootName
                            $strRootNow = if ($strRootSlot.Store.ContainsKey($strRootSlot.Key)) { $r = $strRootSlot.Store[$strRootSlot.Key]; if (Is-PhpRefCell $r) { $r.Value } else { $r } } else { $null }
                            if ($node.Base.Kind -ceq 'index') {
                                if (-not (Is-PhpArray $strRootNow) -and -not ((Is-PhpObject $strRootNow) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $strRootNow.Class 'ArrayAccess'))) {
                                    return
                                }
                            } elseif (-not (Is-PhpStringValue $strRootNow)) {
                                return
                            } else {
                                $base = $strRootNow
                            }
                        }
                    }
                    $original=To-PhpBytes $base
                    $replacement=To-PhpBytes $value
                    $written=$original.WithOffset($offset,$replacement)
                    if ($written.ErrorClass.Length -gt 0) { Throw-PhpError $written.ErrorClass $written.Message }
                    if ($written.WarningLevel -gt 0) { Write-PhpDiagnostic $written.WarningLevel $written.Message }
                    Set-LValue $node.Base $written.Value '='
                    if ($null -ne $AssignmentResult) {
                        $AssignmentResult.IsStringOffset=$true
                        if($offset -lt 0 -and $offset -lt (-$original.Length)){$AssignmentResult.Value=$null}
                        else{$AssignmentResult.Value=$replacement.Slice(0,[long]1)}
                    }
                    return
                }
                if (Test-PhpSxeObject $base) {
                    Set-PhpSxeIndexValue $base $key $value $append
                    return
                }
                if ((Is-PhpObject $base) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $base.Class 'ArrayAccess')) {
                    if ($base.Class -ieq 'WeakMap' -and $append) {
                        Throw-PhpError 'Error' 'Cannot append to WeakMap'
                    }
                    [void](Invoke-PhpMethod $base 'offsetSet' @($key, (Copy-PhpValue $value)))
                    return
                }
                if ($node.Base.Kind -in @('call','method','static_method','invoke') -or
                    ($node.Base.Kind -ceq 'literal' -and $node.Base.PSObject.Properties['IsTemporary'] -and [bool]$node.Base.IsTemporary) -or
                    (Test-PhpHasTemporaryValueRoot $node.Base)) {
                    if ($null -eq $base) { return }
                    if (Is-PhpArray $base) {
                        $tmpDerefed = Copy-PhpValue $base
                        Set-PhpArrayItem $tmpDerefed $key $value $append
                        return
                    }
                }
                Set-PhpArrayItem $base $key $value $append
                if ($null -ne $AssignmentResult -and -not $append -and (Is-PhpArray $base)) {
                    $prevAssignResQ2 = $state.QuietDepth; $state.QuietDepth++
                    try { $tkRes = To-PhpKey $key $true 'array' $true } finally { $state.QuietDepth = $prevAssignResQ2 }
                    if ($base.Items.Contains($tkRes) -and (Is-PhpRefCell $base.Items[$tkRes])) {
                        $AssignmentResult | Add-Member -NotePropertyName HasValue -NotePropertyValue $true -Force
                        $AssignmentResult | Add-Member -NotePropertyName Value -NotePropertyValue $base.Items[$tkRes].Value -Force
                    }
                }
                return
            }
            if ($node.Kind -eq 'property') {
                $base = Resolve-PhpPropertyWriteBase $node.Base ($op -ceq '=')
                if (-not (Is-PhpObject $base)) {
                    $pName = Resolve-PhpMemberNodeName $node
                    if ($null -ne $base -and $base -is [pscustomobject] -and $base.PSObject.Properties['PhpType'] -and $base.PhpType -in @('closure','first_class_callable')) {
                        Throw-PhpError 'Error' ('Cannot create dynamic property Closure::$' + $pName) 'ALL PHP: Cannot create dynamic property on Closure'
                    }
                    Throw-PhpError 'Error' ('Attempt to assign property "' + $pName + '" on ' + (Get-PhpStrictUnionActualType $base)) 'ALL PHP: Property assignment requires object'
                }
                Assert-PhpNotIncompleteObject $base 'modify a property on'
                $propName = Resolve-PhpMemberNodeName $node
                if ($base.PSObject.Properties['EnumCase']) {
                    $isRoEnumProp = ($propName -ceq 'name' -or ($state.Classes.ContainsKey($base.Class) -and $null -ne $state.Classes[$base.Class].BackingType -and $propName -ceq 'value'))
                    if ($isRoEnumProp) {
                        Throw-PhpError 'Error' ('Cannot modify readonly property ' + (Format-PhpClassDisplayName $base.Class) + '::$' + $propName) 'ALL PHP: Cannot modify enum case property'
                    }
                    Throw-PhpError 'Error' ('Cannot create dynamic property ' + (Format-PhpClassDisplayName $base.Class) + '::$' + $propName) 'ALL PHP: Cannot modify enum case property'
                }
                $declared=$null
                if ($base.Class -ne 'stdClass') {
                    $declared = Find-PhpPropertyForScope $base.Class $propName $false
                    if ($null -ne $declared -and -not (Test-PhpVisibilityAllowed $declared.Visibility $declared.Owner 'property' $propName)) {
                        $magic = Find-OptionalPhpMethod $base.Class '__set'
                        $guardKey = if ($null -ne $magic) { Enter-PhpMagicGuard '__set' $base $propName } else { $null }
                        if ($null -ne $guardKey) {
                            try {
                                [void](Invoke-PhpMethod $base '__set' @($propName, (Copy-PhpValue $value)))
                                return
                            } finally { Exit-PhpMagicGuard '__set' $guardKey }
                        }
                        Assert-PhpVisibility $declared.Visibility $declared.Owner 'property' $propName ([string]$base.Class)
                    }
                }
                if ($null -ne $declared -and $declared.PSObject.Properties['SetHook'] -and
                    $null -ne $declared.SetHook -and
                    -not (Test-PhpPropertyHookActive $base $propName)) {
                    Assert-PhpSetVisibility $declared 'modify'
                    [void](Invoke-PhpPropertyHook $base $declared 'set' $value)
                    return
                }
                if ($null -ne $declared -and $declared.PSObject.Properties['GetHook'] -and
                    $null -ne $declared.GetHook -and $null -eq $declared.SetHook -and
                    -not $declared.HookBacked -and
                    -not (Test-PhpPropertyHookActive $base $propName)) {
                    if ($declared.Owner -ceq 'XMLReader') {
                        Throw-PhpError 'Error' ('Cannot modify readonly property ' + (Format-PhpClassDisplayName $declared.Owner) + '::$' + $propName) ("ALL PHP: get-only property '$propName'")
                    }
                    Throw-PhpError 'Error' ('Property ' + (Format-PhpClassDisplayName $base.Class) + '::$' + $propName + ' is read-only') ("ALL PHP: get-only property '$propName'")
                }
                if ($null -eq $declared -and (Test-PhpSxeObject $base)) {
                    if ([string]::IsNullOrEmpty($propName)) {
                        Throw-PhpError 'ValueError' 'Cannot create element with an empty name'
                    }
                    $isResSxe = ($null -ne $value -and $value -is [pscustomobject] -and (($value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'resource') -or ($value.PSObject.Properties['IsPhpResource'] -and [bool]$value.IsPhpResource)))
                    if ($isResSxe -or (Is-PhpArray $value) -or ((Is-PhpObject $value) -and -not (Test-PhpSxeObject $value) -and $null -eq (Find-OptionalPhpMethod $value.Class '__toString'))) {
                        $cTypeName = if ($isResSxe) { 'resource' } elseif (Is-PhpObject $value) { Format-PhpClassDisplayName ([string]$value.Class) } elseif (Is-PhpArray $value) { 'array' } else { Get-PhpBuiltinTypeName $value }
                        Throw-PhpError 'TypeError' ("It's not possible to assign a complex type to properties, $cTypeName given")
                    }
                    $sxW = Get-PhpSxeState $base
                    if ($null -eq $sxW -or $sxW.Kind -eq [AllPhp.SimpleXmlRuntime.SxeNodeKind]::Uninitialized) {
                        Throw-PhpError 'Error' 'SimpleXMLElement is not properly initialized'
                    }
                    $wTxt = if ($null -eq $value) { '' } else { Get-PhpHostText (To-PhpBytes $value) }
                    $sxW.SetProperty($propName, $wTxt)
                    return
                }
                $storageBase = Ensure-PhpPropertyTargetReady $base $declared $propName 'write'
                if ($null -eq $declared -and $storageBase.Class -ne 'stdClass' -and -not (Test-PhpNameEqual $storageBase.Class $base.Class)) {
                    $declared = Find-PhpPropertyForScope $storageBase.Class $propName $false
                }
                $storageInfo = Get-PhpObjectPropertyStorage $storageBase $declared $propName
                $rawCellPresent=if ($storageInfo.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                    $storageInfo.Store.Contains($storageInfo.Key)
                } else { $storageInfo.Store.ContainsKey($storageInfo.Key) }
                $present = ($rawCellPresent -and -not (Test-PhpTypedCellUninitialized $storageInfo.Store[$storageInfo.Key] $storageInfo.Store $storageInfo.Key))
                if ($present -and (Test-PhpIsUninitializedLazy $storageBase) -and $null -ne $storageBase.LazyState.LazyProps -and $storageBase.LazyState.LazyProps.Contains($storageInfo.Key)) { $present = $false }
                $unsetTrackKey = if ($null -ne $declared -and $declared.Visibility -eq 'private') { $declared.Owner + '::' + $propName } else { $propName }
                $wasExplicitlyUnset = ($storageBase.PSObject.Properties['UnsetProps'] -and $null -ne $storageBase.UnsetProps -and $storageBase.UnsetProps.Contains($unsetTrackKey))
                if (-not $present -and ($null -eq $declared -or $wasExplicitlyUnset -or -not (Test-PhpVisibilityAllowed $declared.Visibility $declared.Owner 'property' $propName))) {
                    $magic=Find-OptionalPhpMethod $base.Class '__set'
                    if ($null -ne $magic) {
                        $guardKey = Enter-PhpMagicGuard '__set' $base $propName
                        if ($null -ne $guardKey) {
                            try {
                                [void](Invoke-PhpMethod $base '__set' @($propName, (Copy-PhpValue $value)))
                                return
                            } finally { Exit-PhpMagicGuard '__set' $guardKey }
                        }
                    }
                }
                if ($propName.Length -gt 0 -and $propName[0] -ceq [char]0) {
                    Throw-PhpError 'Error' 'Cannot access property starting with "\0"'
                }
                if ($null -ne $declared) {
                    $consumeCloneUnlockSet = $null
                    if ([bool]$declared.Readonly) {
                        $cloneRoSet = $null
                        if ($storageBase.PSObject.Properties['CloneReadonlyUnlocked']) {
                            $cloneRoSet = $storageBase.CloneReadonlyUnlocked
                        }
                        if ($null -ne $cloneRoSet -and $cloneRoSet.Contains($unsetTrackKey)) {
                            $consumeCloneUnlockSet = $cloneRoSet
                        } else {
                            if ($present) {
                                Throw-PhpError 'Error' ('Cannot modify readonly property ' + (Format-PhpClassDisplayName ([string]$declared.Owner)) + '::$' + $propName) "ALL PHP: Cannot modify readonly property '$propName'"
                            }
                            $roCanInit = if ($isCli -or $PhpDiagnostics) {
                                Test-PhpSetVisibilityAllowed $declared
                            } else {
                                ($null -ne $state.ClassContext -and (Test-PhpNameEqual $state.ClassContext $declared.Owner))
                            }
                            if (-not $roCanInit) {
                                if ($isCli -or $PhpDiagnostics) {
                                    Assert-PhpSetVisibility $declared 'modify'
                                }
                                throw "ALL PHP: Cannot initialize readonly property '$propName' outside its declaring class"
                            }
                        }
                    }
                    Assert-PhpSetVisibility $declared 'modify'
                    $rawOrigPropVal = $value
                    $value=Convert-PhpTypedValue $value ([string]$declared.TypeName) ('property ' + $propName) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) (New-PhpPropertyTypedContext $declared)
                    if ((Is-PhpObject $rawOrigPropVal) -and -not (Test-PhpObjectHasExternalRoots $storageBase)) {
                        Throw-PhpError 'Error' ('Object was released while assigning to property ' + (Format-PhpClassDisplayName ([string]$declared.Owner)) + '::$' + $propName) 'ALL PHP: Object was released while assigning to property'
                    }
                    if ($null -ne $consumeCloneUnlockSet) {
                        [void]$consumeCloneUnlockSet.Remove($unsetTrackKey)
                    }
                } elseif ($storageBase.Class -ne 'stdClass') {
                    if ($state.Classes[$storageBase.Class].Readonly) {
                        Throw-PhpError 'Error' ('Cannot create dynamic property ' + (Format-PhpClassDisplayName $storageBase.Class) + '::$' + $propName) 'ALL PHP: Cannot create dynamic property on readonly class'
                    }
                    if ($state.Classes[$storageBase.Class].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Classes[$storageBase.Class].IsInternalPrelude -and
                        ($storageBase.Class -in @('Closure','Generator','Fiber','WeakReference','WeakMap','WeakMapIterator','SensitiveParameterValue') -or
                         $storageBase.Class -like 'Reflection*' -or $storageBase.Class -like 'Random\*' -or $storageBase.Class -like 'Uri\*' -or $storageBase.Class -like 'BcMath\*')) {
                        Throw-PhpError 'Error' ('Cannot create dynamic property ' + (Format-PhpClassDisplayName $storageBase.Class) + '::$' + $propName) 'ALL PHP: Cannot create dynamic property on internal class'
                    }
                    $staticShadowWrite = Find-PhpPropertyForScope $storageBase.Class $propName $true
                    if ($null -ne $staticShadowWrite) {
                        Assert-PhpVisibility $staticShadowWrite.Visibility $staticShadowWrite.Owner 'property' $propName
                        Write-PhpDiagnostic 8 ('Accessing static property ' + (Format-PhpClassDisplayName $storageBase.Class) + '::$' + $propName + ' as non static')
                    }
                    if (-not $present -and $isCli -and -not (Test-PhpInstanceOf $storageBase.Class 'stdClass') -and -not ($node.PSObject.Properties['DynamicDeprecationEmitted'] -and [bool]$node.DynamicDeprecationEmitted)) {
                        $allowsDyn = $false
                        foreach ($chainCls in (Get-PhpClassChain $storageBase.Class)) {
                            if ($chainCls.PSObject.Properties['Attributes'] -and $null -ne $chainCls.Attributes) {
                                foreach ($ca in @($chainCls.Attributes)) {
                                    if (Test-PhpNameEqual ([string]$ca.Name).TrimStart([char]92) 'AllowDynamicProperties') {
                                        $allowsDyn = $true; break
                                    }
                                }
                            }
                            if ($allowsDyn) { break }
                        }
                        if (-not $allowsDyn) {
                            Write-PhpDiagnostic 8192 ('Creation of dynamic property ' + (Format-PhpClassDisplayName $storageBase.Class) + '::$' + $propName + ' is deprecated')
                            if ($null -ne $state.ErrorHandler -and -not (Test-PhpObjectHasExternalRoots $storageBase)) {
                                Throw-PhpError 'Error' ('Cannot create dynamic property ' + (Format-PhpClassDisplayName $storageBase.Class) + '::$' + $propName) 'ALL PHP: Cannot create dynamic property on released object'
                            }
                        }
                    }
                }
                $prevPropVal = $null
                if ($rawCellPresent -and -not (Is-PhpRefCell $storageInfo.Store[$storageInfo.Key])) {
                    $prevPropVal = $storageInfo.Store[$storageInfo.Key]
                }
                if ($rawCellPresent -and (Is-PhpRefCell $storageInfo.Store[$storageInfo.Key])) {
                    Set-PhpRefCellValue $storageInfo.Store[$storageInfo.Key] $value ([bool](Get-PhpDirectCallPolicy).ArgumentStrict)
                } else { $storageInfo.Store[$storageInfo.Key] = Copy-PhpValue $value }
                if ($null -ne $AssignmentResult) {
                    $AssignmentResult | Add-Member -NotePropertyName HasValue -NotePropertyValue $true -Force
                    $AssignmentResult.Value = $value
                }
                if ($storageBase.PSObject.Properties['UnsetProps'] -and $null -ne $storageBase.UnsetProps) {
                    [void]$storageBase.UnsetProps.Remove($unsetTrackKey)
                }
                if ($null -ne $declared -and $storageBase.PSObject.Properties['LazyState'] -and $null -ne $storageBase.LazyState -and [bool]$storageBase.LazyState.Initializing -and $null -ne $storageBase.LazyState.LazyProps) {
                    $lKey = Get-PhpLazySlotKeyForDeclared $storageBase.Class $declared
                    [void]$storageBase.LazyState.LazyProps.Remove($lKey)
                }
                if ($null -ne $prevPropVal -and $prevPropVal -is [pscustomobject] -and -not [object]::ReferenceEquals($prevPropVal, $value)) {
                    Try-PhpDestructUnsetValue $prevPropVal
                }
                return
            }
            throw 'ALL PHP: Invalid assignment target'
        }
        function Get-PhpClosureDisplayName($closureObj, $definition) {
            if (-not $isCli) { return '{closure}' }
            if ($null -ne $closureObj -and $closureObj.PSObject.Properties['DisplayName'] -and -not [string]::IsNullOrEmpty([string]$closureObj.DisplayName)) {
                return [string]$closureObj.DisplayName
            }
            $src = if ($null -ne $definition -and $definition.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$definition.SourcePath)) {
                [string]$definition.SourcePath
            } else {
                [string]$state.ScriptName
            }
            $ln = if ($null -ne $definition -and $definition.PSObject.Properties['DefinitionLine'] -and $null -ne $definition.DefinitionLine) {
                [long]$definition.DefinitionLine
            } else {
                [long]$state.Line
            }
            return ('{closure:' + $src + ':' + $ln + '}')
        }
        function Test-PhpAstUsesThis($definition) {
            if ($null -eq $definition) { return $false }
            $stack = [System.Collections.Generic.Stack[object]]::new()
            if ($definition.PSObject.Properties['Body'] -and $null -ne $definition.Body) { $stack.Push($definition.Body) }
            if ($definition.PSObject.Properties['Expr'] -and $null -ne $definition.Expr) { $stack.Push($definition.Expr) }
            while ($stack.Count -gt 0) {
                $cur = $stack.Pop()
                if ($null -eq $cur) { continue }
                if ($cur -is [System.Collections.IEnumerable] -and -not ($cur -is [string]) -and -not ($cur -is [pscustomobject])) {
                    $items = @($cur)
                    for ($i = $items.Count - 1; $i -ge 0; $i--) { $stack.Push($items[$i]) }
                    continue
                }
                if ($cur -isnot [pscustomobject] -or -not $cur.PSObject.Properties['Kind']) { continue }
                $k = [string]$cur.Kind
                if ($k -in @('class','interface','trait','enum','functiondef')) { continue }
                if ($k -ceq 'closure' -and $cur.PSObject.Properties['Static'] -and [bool]$cur.Static) { continue }
                if ($k -ceq 'variable' -and $cur.PSObject.Properties['Name'] -and [string]$cur.Name -ceq 'this') { return $true }
                foreach ($prop in $cur.PSObject.Properties) {
                    if ($prop.Name -in @('Kind','Line','DefinitionLine','SourcePath','Name','Op','Type','Attributes','StrictSourceUnit')) { continue }
                    $pv = $prop.Value
                    if ($null -ne $pv -and ($pv -is [pscustomobject] -or ($pv -is [System.Collections.IEnumerable] -and -not ($pv -is [string])))) {
                        $stack.Push($pv)
                    }
                }
            }
            return $false
        }
        function Test-PhpClassIsInternal([string]$clsName) {
            if ($clsName -ieq 'stdClass') { return $true }
            if ($state.Classes.ContainsKey($clsName) -and $state.Classes[$clsName].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Classes[$clsName].IsInternalPrelude) { return $true }
            return $false
        }
        function Invoke-PhpClosureRebind($base, $newThis, [bool]$hasNewScope, $newScopeArg, [string]$callerName) {
            $thisArgNum = if ($callerName -ceq 'Closure::bind') { 2 } else { 1 }
            $scopeArgNum = if ($callerName -ceq 'Closure::bind') { 3 } else { 2 }
            $newThisIsObj = (Is-PhpObject $newThis) -or ($null -ne $newThis -and $newThis -is [pscustomobject] -and $newThis.PSObject.Properties['PhpType'] -and $newThis.PhpType -in @('closure','first_class_callable'))
            if ($null -ne $newThis -and -not $newThisIsObj) {
                Throw-PhpError 'TypeError' ($callerName + '(): Argument #' + $thisArgNum + ' ($newThis) must be of type ?object, ' + (Get-PhpBuiltinTypeName $newThis) + ' given')
            }
            $keepScope = $false
            $targetScope = $null
            if ($hasNewScope) {
                if ($null -eq $newScopeArg) {
                    $targetScope = $null
                } elseif (Is-PhpObject $newScopeArg) {
                    $targetScope = [string]$newScopeArg.Class
                } elseif ($null -ne $newScopeArg -and $newScopeArg -is [pscustomobject] -and $newScopeArg.PSObject.Properties['PhpType'] -and $newScopeArg.PhpType -in @('closure','first_class_callable')) {
                    $targetScope = 'Closure'
                } elseif (Is-PhpStringValue $newScopeArg) {
                    $nsText = (Get-PhpHostText $newScopeArg).TrimStart('\')
                    if ($nsText -ieq 'static') {
                        $keepScope = $true
                    } else {
                        if ($phpPreludeTriggers.Contains($nsText)) { Ensure-PhpPrelude }
                        if ($nsText -ine 'stdClass' -and -not $state.Classes.ContainsKey($nsText)) {
                            [void](Invoke-PhpAutoload $nsText)
                        }
                        if ($nsText -ine 'stdClass' -and -not $state.Classes.ContainsKey($nsText)) {
                            Write-PhpDiagnostic 2 ('Class "' + $nsText + '" not found')
                            return $null
                        }
                        $targetScope = if ($nsText -ieq 'stdClass') { 'stdClass' } else { [string]$state.Classes[$nsText].Name }
                    }
                } else {
                    Throw-PhpError 'TypeError' ($callerName + '(): Argument #' + $scopeArgNum + ' ($newScope) must be of type object|string|null, ' + (Get-PhpBuiltinTypeName $newScopeArg) + ' given')
                }
            } else {
                $keepScope = $true
            }
            if ($base.PhpType -ceq 'first_class_callable') {
                if ($base.Mode -ceq 'function') {
                    if (-not $keepScope -and -not [string]::IsNullOrEmpty([string]$targetScope)) {
                        if (Test-PhpClassIsInternal ([string]$targetScope)) {
                            Write-PhpDiagnostic 2 ('Cannot bind closure to scope of internal class ' + $targetScope + ', this will be an error in PHP 9')
                            return $null
                        }
                        Write-PhpDiagnostic 2 'Cannot rebind scope of closure created from function, this will be an error in PHP 9'
                        return $null
                    }
                    $copyFn = [pscustomobject]@{
                        PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='function'; Name=$base.Name
                        ScopeClass=''; CalledClass=''
                    }
                    return (Register-PhpTrackedCallable $copyFn)
                }
                if ($base.Mode -ceq 'static') {
                    if ($null -ne $newThis) {
                        Write-PhpDiagnostic 2 'Cannot bind an instance to a static closure, this will be an error in PHP 9'
                        return $null
                    }
                    $origScope = if ($base.PSObject.Properties['ScopeClass']) { [string]$base.ScopeClass } else { '' }
                    if (-not $keepScope -and -not (Test-PhpNameEqual ([string]$targetScope) $origScope)) {
                        Write-PhpDiagnostic 2 'Cannot rebind scope of closure created from method, this will be an error in PHP 9'
                        return $null
                    }
                    $copySt = [pscustomobject]@{
                        PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='static'
                        Class=$base.Class; Name=$base.Name; ScopeClass=$origScope
                        CalledClass=$(if ($base.PSObject.Properties['CalledClass']) { $base.CalledClass } else { $origScope })
                        MethodDef=$(if ($base.PSObject.Properties['MethodDef']) { $base.MethodDef } else { $null })
                        UseMagicStatic=$(if ($base.PSObject.Properties['UseMagicStatic']) { [bool]$base.UseMagicStatic } else { $false })
                        IsTraitStatic=$(if ($base.PSObject.Properties['IsTraitStatic']) { [bool]$base.IsTraitStatic } else { $false })
                    }
                    return (Register-PhpTrackedCallable $copySt)
                }
                if ($null -eq $newThis) {
                    Write-PhpDiagnostic 2 'Cannot unbind $this of method, this will be an error in PHP 9'
                    return $null
                }
                $origScope = if ($base.PSObject.Properties['ScopeClass']) { [string]$base.ScopeClass } else { '' }
                $isMagic = ($base.PSObject.Properties['UseMagicCall'] -and [bool]$base.UseMagicCall)
                if (-not $keepScope -and -not $isMagic -and -not (Test-PhpNameEqual ([string]$targetScope) $origScope)) {
                    Write-PhpDiagnostic 2 'Cannot rebind scope of closure created from method, this will be an error in PHP 9'
                    return $null
                }
                $newThisCls = if (Is-PhpObject $newThis) { [string]$newThis.Class } else { 'Closure' }
                if ($origScope.Length -gt 0 -and -not $isMagic -and -not (Test-PhpInstanceOf $newThisCls $origScope)) {
                    Write-PhpDiagnostic 2 ('Cannot bind method ' + (Format-PhpClassDisplayName $origScope) + '::' + [string]$base.Name + '() to object of class ' + (Format-PhpClassDisplayName $newThisCls) + ', this will be an error in PHP 9')
                    return $null
                }
                $effScope = if ($isMagic -and -not $keepScope -and -not [string]::IsNullOrEmpty([string]$targetScope)) { [string]$targetScope } elseif ($isMagic -and $origScope.Length -gt 0 -and -not (Test-PhpInstanceOf $newThisCls $origScope)) { $newThisCls } else { $origScope }
                $copyMeth = [pscustomobject]@{
                    PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='method'
                    BoundThis=$newThis; Name=$base.Name
                    ScopeClass=$effScope; CalledClass=$newThisCls
                    MethodDef=$(if ($base.PSObject.Properties['MethodDef']) { $base.MethodDef } else { $null })
                    UseMagicCall=$isMagic
                }
                return (Register-PhpTrackedCallable $copyMeth)
            }
            $isStaticClos = ($null -ne $base.Definition -and [bool]$base.Definition.Static)
            if ($isStaticClos -and $null -ne $newThis) {
                Write-PhpDiagnostic 2 'Cannot bind an instance to a static closure, this will be an error in PHP 9'
                return $null
            }
            $resolvedScope = if ($keepScope) { $base.ClassContext } else { $targetScope }
            if (-not [string]::IsNullOrEmpty([string]$resolvedScope) -and ([string]$resolvedScope) -ine 'Closure' -and (Test-PhpClassIsInternal ([string]$resolvedScope))) {
                Write-PhpDiagnostic 2 ('Cannot bind closure to scope of internal class ' + $resolvedScope + ', this will be an error in PHP 9')
                return $null
            }
            if (-not $isStaticClos -and $null -eq $newThis -and $null -ne $base.BoundThis -and (Test-PhpAstUsesThis $base.Definition)) {
                Write-PhpDiagnostic 2 'Cannot unbind $this of closure using $this, this will be an error in PHP 9'
                return $null
            }
            if (-not $isStaticClos -and $null -ne $newThis -and [string]::IsNullOrEmpty([string]$resolvedScope)) {
                $resolvedScope = 'Closure'
            }
            $newCalled = if ($null -ne $newThis) {
                if (Is-PhpObject $newThis) { [string]$newThis.Class } else { 'Closure' }
            } else { [string]$resolvedScope }
            return (Register-PhpTrackedCallable ([pscustomobject]@{
                PhpType='closure'; Id=(New-PhpObjectId); Definition=$base.Definition
                DisplayName=$(if ($base.PSObject.Properties['DisplayName']) { $base.DisplayName } else { $null })
                Captures=$base.Captures; BoundThis=$newThis
                ClassContext=$resolvedScope; TraitContext=$base.TraitContext
                CalledClass=$newCalled
            }))
        }
        function Invoke-PhpDeprecatedAttributeEmit($attributes, $definitionUnit, [string]$subjectLabel, [string]$scopeClass = '', [string]$guardKey = '') {
            if ($null -eq $attributes -or @($attributes).Count -eq 0) { return }
            if ($state.ParsingInternalPrelude) { return }
            $depGuard = $null
            if ($guardKey.Length -gt 0) {
                if (-not $state.ContainsKey('ActiveDeprecatedConstGuard') -or $null -eq $state['ActiveDeprecatedConstGuard']) {
                    $state['ActiveDeprecatedConstGuard'] = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                }
                $depGuard = $state['ActiveDeprecatedConstGuard']
                if ($depGuard.Contains($guardKey)) { return }
            }
            foreach ($attr in @($attributes)) {
                $an = ([string]$attr.Name).TrimStart([char]92)
                if (-not (Test-PhpNameEqual $an 'Deprecated')) { continue }
                Ensure-PhpPrelude
                $addedGuard = $false
                if ($null -ne $depGuard -and $guardKey.Length -gt 0) {
                    $addedGuard = $depGuard.Add($guardKey)
                }
                $savedUnit = $state.ActiveSourceUnit
                $savedPolicy = $state.BuiltinCallPolicy
                $savedCtx = $state.ClassContext
                $savedConstExpr = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
                try {
                    if ($null -ne $definitionUnit) { $state.ActiveSourceUnit = $definitionUnit; $state.BuiltinCallPolicy = $null }
                    $state.ClassContext = $scopeClass
                    $state['InConstExpr'] = $true
                    $depObj = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='Deprecated'; Args=@($attr.Args) })
                } finally {
                    $state.ActiveSourceUnit = $savedUnit
                    $state.BuiltinCallPolicy = $savedPolicy
                    $state.ClassContext = $savedCtx
                    $state['InConstExpr'] = $savedConstExpr
                    if ($addedGuard) { [void]$depGuard.Remove($guardKey) }
                }
                $depMsg = $subjectLabel + ' is deprecated'
                if ($depObj.Props.ContainsKey('since') -and $null -ne $depObj.Props['since']) {
                    $sTxt = Get-PhpHostText $depObj.Props['since']
                    if ($sTxt.Length -gt 0) { $depMsg += ' since ' + $sTxt }
                }
                if ($depObj.Props.ContainsKey('message') -and $null -ne $depObj.Props['message']) {
                    $mTxt = Get-PhpHostText $depObj.Props['message']
                    if ($mTxt.Length -gt 0) { $depMsg += ', ' + $mTxt }
                }
                $depCode = if ($null -ne $definitionUnit -and [object]::ReferenceEquals($definitionUnit, $state.InternalSourceUnit)) { [long]8192 } else { [long]16384 }
                Write-PhpDiagnostic $depCode $depMsg
                break
            }
        }
        function Invoke-PhpDirectTraitUseDeprecations($declaration, [long]$fallbackLine = 0) {
            if ($null -eq $declaration -or -not $declaration.PSObject.Properties['TraitUses']) { return }
            foreach ($tu in @($declaration.TraitUses)) {
                $tNames = @($tu.Names)
                $tLines = if ($tu.PSObject.Properties['NameLines'] -and $null -ne $tu.NameLines) { @($tu.NameLines) } else { @() }
                for ($ti = 0; $ti -lt $tNames.Count; $ti++) {
                    $tn = [string]$tNames[$ti]
                    if (-not $state.Traits.ContainsKey($tn)) { continue }
                    $trObj = $state.Traits[$tn]
                    if (-not ($trObj.PSObject.Properties['Attributes'] -and $null -ne $trObj.Attributes -and @($trObj.Attributes).Count -gt 0 -and (Test-PhpHasAttrName $trObj.Attributes 'Deprecated'))) { continue }
                    $tuLine = if ($ti -lt $tLines.Count -and $null -ne $tLines[$ti] -and [long]$tLines[$ti] -gt 0) { [long]$tLines[$ti] } else { $fallbackLine }
                    $prevTuLine = $state.Line
                    if ($tuLine -gt 0) { $state.Line = $tuLine }
                    try {
                        $trUnit = if ($trObj.PSObject.Properties['IsInternalPrelude'] -and [bool]$trObj.IsInternalPrelude) {
                            $state.InternalSourceUnit
                        } elseif ($trObj.PSObject.Properties['StrictSourceUnit']) {
                            $trObj.StrictSourceUnit
                        } else {
                            $null
                        }
                        $depSubject = 'Trait ' + (Format-PhpClassDisplayName ([string]$trObj.Name)) + ' used by ' + (Format-PhpClassDisplayName ([string]$declaration.Name))
                        Invoke-PhpDeprecatedAttributeEmit $trObj.Attributes $trUnit $depSubject '' ''
                    } finally {
                        $state.Line = $prevTuLine
                    }
                }
            }
        }
        function Invoke-PhpCallableAttributesCheck($definition, $definitionUnit, [string]$calledOwner, $closure, [bool]$discardResult, [string]$overrideNoDiscardLabel = '') {
            if ($null -eq $definition -or -not $definition.PSObject.Properties['Attributes'] -or $null -eq $definition.Attributes -or $definition.Attributes.Count -eq 0) {
                return
            }
            if ($state.ParsingInternalPrelude) { return }
            $hasDeprecated = $false
            $hasNoDiscard = $false
            foreach ($attr in @($definition.Attributes)) {
                $an = ([string]$attr.Name).TrimStart([char]92)
                if (Test-PhpNameEqual $an 'Deprecated') { $hasDeprecated = $true }
                elseif (Test-PhpNameEqual $an 'NoDiscard') { $hasNoDiscard = $true }
            }
            if (-not $hasDeprecated -and (-not $hasNoDiscard -or -not $discardResult)) { return }
            Ensure-PhpPrelude
            $callableLabel = if ($null -ne $closure) {
                'function ' + (Get-PhpClosureDisplayName $closure $definition) + '()'
            } elseif ($calledOwner.Length -gt 0) {
                'method ' + (Format-PhpClassDisplayName $calledOwner) + '::' + [string]$definition.Name + '()'
            } else {
                'function ' + [string]$definition.Name + '()'
            }
            if ($hasDeprecated) {
                $depPrefix = if ($overrideNoDiscardLabel.Length -gt 0) {
                    $overrideNoDiscardLabel.Substring(0, 1).ToUpperInvariant() + $overrideNoDiscardLabel.Substring(1)
                } elseif ($calledOwner.Length -gt 0) {
                    'Method ' + (Format-PhpClassDisplayName $calledOwner) + '::' + [string]$definition.Name + '()'
                } elseif ($null -ne $closure) {
                    'Function ' + (Get-PhpClosureDisplayName $closure $definition) + '()'
                } else {
                    'Function ' + [string]$definition.Name + '()'
                }
                $depScopeClass = if ($definition.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$definition.Owner)) { [string]$definition.Owner } else { $calledOwner }
                Invoke-PhpDeprecatedAttributeEmit $definition.Attributes $definitionUnit $depPrefix $depScopeClass ''
            }
            if ($hasNoDiscard -and $discardResult) {
                foreach ($attr in @($definition.Attributes)) {
                    $an = ([string]$attr.Name).TrimStart([char]92)
                    if (Test-PhpNameEqual $an 'NoDiscard') {
                        $savedUnit = $state.ActiveSourceUnit
                        $savedPolicy = $state.BuiltinCallPolicy
                        try {
                            if ($null -ne $definitionUnit) { $state.ActiveSourceUnit = $definitionUnit; $state.BuiltinCallPolicy = $null }
                            $ndObj = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='NoDiscard'; Args=@($attr.Args) })
                        } finally {
                            $state.ActiveSourceUnit = $savedUnit
                            $state.BuiltinCallPolicy = $savedPolicy
                        }
                        $effLabel = if ($overrideNoDiscardLabel.Length -gt 0) { $overrideNoDiscardLabel } else { $callableLabel }
                        $ndMsg = 'The return value of ' + $effLabel + ' should either be used or intentionally ignored by casting it as (void)'
                        if ($ndObj.Props.ContainsKey('message') -and $null -ne $ndObj.Props['message']) {
                            $mTxt = Get-PhpHostText $ndObj.Props['message']
                            if ($mTxt.Length -gt 0) { $ndMsg += ', ' + $mTxt }
                        }
                        Write-PhpDiagnostic 512 $ndMsg
                        break
                    }
                }
            }
        }
        function Invoke-PhpCallable($definition, $callArgs, $object, [string]$owner = '', $closure = $null, [bool]$referenceContext = $false, $callPolicy=$null, [string]$nonRefNotice = 'Only variables should be assigned by reference', [bool]$deferNonRefNotice = $false, [string]$calledOwnerOverride = '', [string]$noDiscardLabelOverride = '') {
            if ($null -ne $state -and $state.ContainsKey('PendingOomBytes') -and [long]$state['PendingOomBytes'] -gt 0) {
                Test-PhpPendingOom
            }
            $discardThisCall = [bool]$state['DiscardPendingCall']
            $state['DiscardPendingCall'] = $false
            if ($definition.Abstract) { throw 'ALL PHP: Cannot invoke an abstract method' }
            $effCallLimit = 2048
            $effStackReportBytes = [long]8388608
            if ($state.Ini.ContainsKey('zend.max_allowed_stack_size')) {
                $reqStackBytes = Parse-PhpQuantity ([string]$state.Ini['zend.max_allowed_stack_size'])
                if ($reqStackBytes -gt 0) {
                    $effStackReportBytes = [Math]::Max([long]32768, $reqStackBytes - 32768)
                    $effCallLimit = if ($reqStackBytes -le 524288) { 80 } else { 300 }
                }
            }
            if ($state.CallDepth -ge $effCallLimit) {
                if ($isCli -or $PhpDiagnostics) {
                    Throw-PhpError 'Error' ('Maximum call stack size of ' + $effStackReportBytes + ' bytes (zend.max_allowed_stack_size - zend.reserved_stack_size) reached. Infinite recursion?')
                }
                throw 'ALL PHP: Call depth limit reached (2048)'
            }
            if($null-eq$callPolicy){$callPolicy=Get-PhpDirectCallPolicy}
            $definitionUnit=Get-PhpDefinitionUnit $definition
            $effectiveCalledOwner = if ($calledOwnerOverride.Length -gt 0) { $calledOwnerOverride } else { $owner }
            if ($definition.PSObject.Properties['Attributes'] -and $null -ne $definition.Attributes -and $definition.Attributes.Count -gt 0) {
                Invoke-PhpCallableAttributesCheck $definition $definitionUnit $effectiveCalledOwner $closure ($discardThisCall -and -not $referenceContext) $noDiscardLabelOverride
            }
            if ($definition.PSObject.Properties['IsGenerator'] -and [bool]$definition.IsGenerator -and
                $null -eq $closure -and [string]::IsNullOrEmpty($owner) -and -not $referenceContext -and $null -eq $object) {
                $gParams = $definition.Params
                $gPCount = if ($null -ne $gParams) { $gParams.Count } else { 0 }
                $gACount = if ($null -ne $callArgs) { $callArgs.Count } else { 0 }
                if ($gPCount -eq 0 -and $gACount -eq 0) {
                    return (New-PhpGeneratorObject $definition $null $null '' $null $callPolicy @() @())
                }
                if ($gPCount -eq 1 -and $gACount -eq 1) {
                    $gp0 = $gParams[0]
                    $ga0 = $callArgs[0]
                    if (-not $gp0.Variadic -and -not $gp0.ByRef -and [string]::IsNullOrEmpty([string]$gp0.TypeName) -and
                        -not ($ga0 -is [pscustomobject] -and $ga0.PSObject.Properties['PhpType'] -and ($ga0.PhpType -ceq 'named_argument' -or $ga0.PhpType -ceq 'refargument'))) {
                        $fastInitVars = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        $p0Name = [string]$gp0.Name
                        $fastVal = if ($ga0 -is [pscustomobject]) { Copy-PhpValue $ga0 } else { $ga0 }
                        $fastInitVars[$p0Name] = $fastVal
                        return (New-PhpGeneratorObject $definition $fastInitVars $null '' $null $callPolicy @($fastVal) @($p0Name))
                    }
                }
            }
            $oldSourceUnit=$state.ActiveSourceUnit
            $oldBuiltinPolicy=$state.BuiltinCallPolicy
            $oldBuiltinFrameInCall=$state.ActiveBuiltinFrame
            $state.ActiveBuiltinFrame=$null
            $oldFileContext=$null
            $oldVars = $state.Vars
            $oldFlow = $state.Flow
            $oldGlobals = $state.GlobalBindings
            $oldStatics = $state.StaticBindings
            $oldCallable = $state.CurrentCallable
            $oldStaticScope = $state['CurrentStaticScope']
            $oldContext = $state.ClassContext
            $oldCalledClass = $state['CalledClass']
            $oldTraitContext = $state.TraitContext
            $oldFnName = $state.CurrentFunctionName
            $oldMethodName = $state.CurrentMethodName
            $oldPropName = $state.CurrentPropertyName
            $oldReturnByRef=$state.ReturnByRef
            $oldInConstExpr = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
            $functionReturnsByRef=($definition.PSObject.Properties['ReturnByRef'] -and $definition.ReturnByRef)
            if ($referenceContext -and -not $functionReturnsByRef -and -not $isCli -and -not $PhpDiagnostics) {
                throw 'ALL PHP: Function does not return by reference'
            }
            $state.ReturnByRef=$functionReturnsByRef
            [void]$state.ReferenceOwnerFrames.Add([pscustomobject]@{Vars=$oldVars;Globals=$oldGlobals;Statics=$oldStatics;Flow=$oldFlow})
            $referenceFrameRoot=$state.ReferenceTemporaryRoots.Count
            if($null-ne$closure){[void]$state.ReferenceTemporaryRoots.Add($closure)}
            if($null-ne$object){[void]$state.ReferenceTemporaryRoots.Add($object)}
            $callableSucceeded = $false
            $callableRet = $null
            $state.Vars = [System.Collections.Generic.Dictionary[string,object]]::new(
                [System.StringComparer]::Ordinal)
            $state.Flow = @{ Returned=$false; ReturnedWithExpr=$false; Value=$null; RefCell=$null; LoopControl=$null; LoopDepth=0; CallableDefinition=$definition; CallableUnit=$definitionUnit }
            $state.GlobalBindings = [System.Collections.Generic.HashSet[string]]::new(
                [System.StringComparer]::Ordinal)
            $state.StaticBindings = [System.Collections.Generic.HashSet[string]]::new(
                [System.StringComparer]::Ordinal)
            $state.ClassContext = if ($owner.Length -gt 0) { $owner } else { $null }
            $state['CalledClass'] = if ($effectiveCalledOwner.Length -gt 0) {
                $effectiveCalledOwner
            } elseif ($null -ne $object) {
                [string]$object.Class
            } elseif ($null -ne $closure) {
                if ($null -ne $closure.BoundThis -and (Is-PhpObject $closure.BoundThis)) { [string]$closure.BoundThis.Class }
                elseif ($closure.PSObject.Properties['CalledClass'] -and -not [string]::IsNullOrEmpty([string]$closure.CalledClass)) { [string]$closure.CalledClass }
                else { $closure.ClassContext }
            } else {
                $state.ClassContext
            }
            $closureDispName = if ($null -ne $closure) { Get-PhpClosureDisplayName $closure $definition } else { '{closure}' }
            if ($null -ne $closure) {
                $state.TraitContext = if ($closure.PSObject.Properties['TraitContext']) { [string]$closure.TraitContext } else { '' }
                $state.CurrentFunctionName = $closureDispName
                $state.CurrentMethodName = $closureDispName
                $state.CurrentPropertyName = ''
            } elseif ($owner.Length -gt 0) {
                $callTraitOwner = if ($definition.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$definition.TraitOwner)) { [string]$definition.TraitOwner } else { '' }
                $origMName = if ($definition.PSObject.Properties['OrigMethodName'] -and -not [string]::IsNullOrEmpty([string]$definition.OrigMethodName)) { [string]$definition.OrigMethodName } else { [string]$definition.Name }
                $state.TraitContext = $callTraitOwner
                $state.CurrentFunctionName = [string]$definition.Name
                $state.CurrentMethodName = if ($callTraitOwner.Length -gt 0) { $callTraitOwner + '::' + $origMName } else { $owner + '::' + $definition.Name }
                $state.CurrentPropertyName = if ($definition.PSObject.Properties['PropertyHookName'] -and -not [string]::IsNullOrEmpty([string]$definition.PropertyHookName)) { [string]$definition.PropertyHookName } else { '' }
            } else {
                $state.TraitContext = ''
                $state.CurrentFunctionName = [string]$definition.Name
                $state.CurrentMethodName = [string]$definition.Name
                $state.CurrentPropertyName = if ($definition.PSObject.Properties['PropertyHookName'] -and -not [string]::IsNullOrEmpty([string]$definition.PropertyHookName)) { [string]$definition.PropertyHookName } else { '' }
            }
            $state.CurrentCallable = if ($null -ne $closure) { $closureDispName } elseif ($owner.Length -gt 0) { $owner + '::' + $definition.Name } else { $definition.Name }
            $state['CurrentStaticScope'] = if ($null -ne $closure) { '{closure#' + [string]$closure.Id + '}' } else { $state.CurrentCallable }
            $state.CallDepth++
            $oldLine = $state.Line
            $oldQuiet = $state.QuietDepth
            $state.QuietDepth = 0
            $frameName = [string]$definition.Name
            if ($owner.Length -gt 0) {
                $dispFrameOwner = Format-PhpClassDisplayName $owner
                if ($null -ne $object) { $frameName = $dispFrameOwner + '->' + $definition.Name }
                else { $frameName = $dispFrameOwner + '::' + $definition.Name }
            }
            if ($null -ne $closure) {
                if ($null -ne $closure.BoundThis -and ((Is-PhpObject $closure.BoundThis) -or ($closure.BoundThis.PSObject.Properties['PhpType'] -and $closure.BoundThis.PhpType -in @('closure','first_class_callable')))) {
                    $cScope = if ([string]::IsNullOrEmpty([string]$closure.ClassContext) -or $closure.ClassContext -ceq 'Closure') {
                        'Closure'
                    } elseif (Is-PhpObject $closure.BoundThis) {
                        [string]$closure.ClassContext
                    } else { 'Closure' }
                    $frameName = (Format-PhpClassDisplayName $cScope) + '->' + $closureDispName
                } elseif (-not [string]::IsNullOrEmpty([string]$closure.ClassContext)) {
                    $frameName = (Format-PhpClassDisplayName ([string]$closure.ClassContext)) + '::' + $closureDispName
                } else {
                    $frameName = $closureDispName
                }
            } elseif ($frameName.Length -eq 0 -or $frameName -ceq '(closure)') {
                $frameName = $closureDispName
            }
            $frameArgs = @()
            if ($null -ne $callArgs) { $frameArgs = @($callArgs) }
            $isInternalCbFrame = [bool]$state.NextCallbackInternalFrame
            $state.NextCallbackInternalFrame = $false
            $topFrame = [pscustomobject]@{
                Name=$frameName; Line=$state.Line; SourcePath=$state.ScriptName; Args=$frameArgs
                IsUserFrame=$true; IsInternalCallback=$isInternalCbFrame; PassedArgs=@(); ParamNames=@()
                ParamDefs=@($definition.Params); Object=$object; LocalVars=$state.Vars
            }
            [void]$state.CallStack.Add($topFrame)
            $pushedCallFrame = $true
            $pushedClosureStack = $false
            if ($null -ne $closure) {
                [void]$state.ActiveClosureStack.Add($closure)
                $pushedClosureStack = $true
            }
            $frameMemBytes = [long]0
            $frameArgMemCharge = [long]0
            try {
                if ($state.MemoryLimitBytes -ge 0) {
                    $frameMemBytes = if ($state.CallDepth -ge 32) { [long]262144 } else { [long]8192 }
                    Add-PhpMemoryAllocation $frameMemBytes
                    if ($null -ne $callArgs -and $callArgs.Count -ge 64) {
                        $frameArgMemCharge = [long]$callArgs.Count * [long]128
                        Add-PhpMemoryAllocation $frameArgMemCharge
                    }
                }
                if (-not [object]::ReferenceEquals($state.ActiveSourceUnit, $definitionUnit) -or ($null -ne $definitionUnit -and -not [object]::ReferenceEquals($definitionUnit, $state.InternalSourceUnit) -and $state.ScriptName -cne [string]$definitionUnit.SourcePath)) {
                    $oldFileContext=Enter-PhpSourceUnitContext $definitionUnit
                    $state.ActiveSourceUnit=$definitionUnit
                }
                $state.BuiltinCallPolicy=$null
                $state['InConstExpr'] = $false
                if ($null -ne $closure) {
                    $state.ClassContext=$closure.ClassContext
                    $state.TraitContext = if ($closure.PSObject.Properties['TraitContext']) { [string]$closure.TraitContext } else { '' }
                    $state.CurrentFunctionName = $closureDispName
                    $state.CurrentMethodName = $closureDispName
                    $state.CurrentPropertyName = ''
                    foreach ($capturedName in $closure.Captures.Keys) {
                        $captured=$closure.Captures[$capturedName]
                        if (Is-PhpRefCell $captured) {
                            $state.Vars[$capturedName]=$captured
                        } else {
                            $state.Vars[$capturedName]=Copy-PhpValue $captured
                        }
                    }
                }
                $defParams = $definition.Params
                $argCount = if ($null -eq $callArgs) { 0 } else { $callArgs.Count }
                $canFastBind = ($argCount -eq $defParams.Count)
                if ($canFastBind) {
                    foreach ($fp in $defParams) {
                        if ($fp.Variadic -or $fp.ByRef -or ($fp.PSObject.Properties['TypeName'] -and -not [string]::IsNullOrEmpty($fp.TypeName))) {
                            $canFastBind = $false; break
                        }
                    }
                }
                if ($canFastBind -and $argCount -gt 0) {
                    foreach ($fa in $callArgs) {
                        if ($fa -is [pscustomobject] -and $fa.PSObject.Properties['PhpType'] -and ($fa.PhpType -ceq 'named_argument' -or $fa.PhpType -ceq 'refargument')) {
                            $canFastBind = $false; break
                        }
                    }
                }
                if ($canFastBind) {
                    $fastParamNames = [string[]]::new($argCount)
                    for ($fi = 0; $fi -lt $argCount; $fi++) {
                        $pName = [string]$defParams[$fi].Name
                        $fastParamNames[$fi] = $pName
                        $faVal = $callArgs[$fi]
                        if ($faVal -is [pscustomobject]) {
                            $state.Vars[$pName] = Copy-PhpValue $faVal
                        } else {
                            $state.Vars[$pName] = $faVal
                        }
                    }
                    $topFrame | Add-Member -NotePropertyName RawCallArgs -NotePropertyValue $callArgs -Force
                    $topFrame | Add-Member -NotePropertyName ExtraArgs -NotePropertyValue @() -Force
                    $topFrame.PassedArgs = $null
                    $topFrame.ParamNames = $fastParamNames
                } else {
                $bound = [System.Collections.Generic.Dictionary[string,object]]::new(
                    [System.StringComparer]::Ordinal)
                $position = 0
                $namedStarted = $false
                $extra = [System.Collections.Generic.List[object]]::new()
                $extraNamedSeen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                foreach ($arg in $callArgs) {
                    if ($null -ne $arg -and $arg.PSObject.Properties['PhpType'] -and
                        $arg.PhpType -ceq 'named_argument') {
                        $namedStarted = $true
                        $known = $false
                        foreach ($param in $definition.Params) {
                            if ((Test-PhpRawNameEqual $param.Name $arg.Name)) { $known=$true; break }
                        }
                        if (-not $known) {
                            $variadicParam=$null
                            foreach ($candidate in $definition.Params) {
                                if ($candidate.Variadic) { $variadicParam=$candidate; break }
                            }
                            if ($null -eq $variadicParam) {
                                if ($pushedCallFrame -and $state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1); $pushedCallFrame = $false }
                                if ($null -ne $oldFileContext) { Exit-PhpSourceUnitContext $oldFileContext; $oldFileContext = $null }
                                $state.ActiveSourceUnit = $oldSourceUnit
                                $state.CurrentCallable = $oldCallable
                                $state['CurrentStaticScope'] = $oldStaticScope
                                $state.Line = $oldLine
                                Throw-PhpError 'Error' ('Unknown named parameter $' + $arg.Name) "ALL PHP: Unknown named parameter '$($arg.Name)'"
                            }
                            if (-not $extraNamedSeen.Add([string]$arg.Name)) {
                                if ($pushedCallFrame -and $state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1); $pushedCallFrame = $false }
                                if ($null -ne $oldFileContext) { Exit-PhpSourceUnitContext $oldFileContext; $oldFileContext = $null }
                                $state.ActiveSourceUnit = $oldSourceUnit
                                $state.CurrentCallable = $oldCallable
                                $state['CurrentStaticScope'] = $oldStaticScope
                                $state.Line = $oldLine
                                Throw-PhpError 'Error' ('Named parameter $' + $arg.Name + ' overwrites previous argument') 'ALL PHP: Named parameter overwrites previous argument'
                            }
                            [void]$extra.Add($arg)
                            continue
                        }
                        if ($bound.ContainsKey($arg.Name)) {
                            if ($pushedCallFrame -and $state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1); $pushedCallFrame = $false }
                            if ($null -ne $oldFileContext) { Exit-PhpSourceUnitContext $oldFileContext; $oldFileContext = $null }
                            $state.ActiveSourceUnit = $oldSourceUnit
                            $state.CurrentCallable = $oldCallable
                            $state['CurrentStaticScope'] = $oldStaticScope
                            $state.Line = $oldLine
                            Throw-PhpError 'Error' ('Named parameter $' + $arg.Name + ' overwrites previous argument') 'ALL PHP: Named parameter overwrites previous argument'
                        }
                        $bound[$arg.Name] = Copy-PhpValue $arg.Value
                    } else {
                        if ($namedStarted) {
                            if ($pushedCallFrame -and $state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1); $pushedCallFrame = $false }
                            if ($null -ne $oldFileContext) { Exit-PhpSourceUnitContext $oldFileContext; $oldFileContext = $null }
                            $state.ActiveSourceUnit = $oldSourceUnit
                            $state.CurrentCallable = $oldCallable
                            $state['CurrentStaticScope'] = $oldStaticScope
                            $state.Line = $oldLine
                            Throw-PhpError 'Error' 'Cannot use positional argument after named argument' 'ALL PHP: Positional argument after named argument'
                        }
                        $argCp = if ($arg -is [pscustomobject]) { Copy-PhpValue $arg } else { $arg }
                        if ($position -lt $definition.Params.Count) {
                            $param = $definition.Params[$position]
                            if ($param.Variadic) { [void]$extra.Add($argCp) }
                            else { $bound[$param.Name] = $argCp; $position++ }
                        } else { [void]$extra.Add($argCp) }
                    }
                }
                $maxBoundNonVarIdx = -1
                $nonVarScan = 0
                foreach ($pScanNv in $definition.Params) {
                    if ($pScanNv.Variadic) { continue }
                    if ($bound.ContainsKey($pScanNv.Name)) { $maxBoundNonVarIdx = $nonVarScan }
                    $nonVarScan++
                }
                if ($maxBoundNonVarIdx -ge 0 -or $extra.Count -gt 0) {
                    $frameSlotArgs = [System.Collections.Generic.List[object]]::new()
                    $nonVarScan = 0
                    foreach ($pScanNv in $definition.Params) {
                        if ($pScanNv.Variadic) { continue }
                        if ($nonVarScan -le $maxBoundNonVarIdx) {
                            if ($bound.ContainsKey($pScanNv.Name)) {
                                [void]$frameSlotArgs.Add($bound[$pScanNv.Name])
                            } else {
                                [void]$frameSlotArgs.Add($null)
                            }
                        }
                        $nonVarScan++
                    }
                    foreach ($exItem in $extra) { [void]$frameSlotArgs.Add($exItem) }
                    $topFrame.Args = $frameSlotArgs.ToArray()
                }
                $referenceBindingRoot=$state.ReferenceTemporaryRoots.Count
                foreach($referenceArgument in $callArgs){ if ($referenceArgument -is [pscustomobject]) { Add-PhpReferenceArgumentRoot $referenceArgument } }
                $byRefCheckOrdinal = 0
                foreach ($pByRefChk in $definition.Params) {
                    $byRefCheckOrdinal++
                    if (-not $pByRefChk.Variadic -and $pByRefChk.ByRef -and $bound.ContainsKey($pByRefChk.Name)) {
                        $bProvided = $bound[$pByRefChk.Name]
                        if (-not ($null -ne $bProvided -and $bProvided.PSObject.Properties['PhpType'] -and $bProvided.PhpType -ceq 'refargument')) {
                            Remove-PhpReferenceTemporaryRoots $referenceBindingRoot
                            if ($pushedCallFrame -and $state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1); $pushedCallFrame = $false }
                            if ($null -ne $oldFileContext) { $state.ScriptName = $oldFileContext.ScriptName }
                            $state.Line = $oldLine
                            $byRefDispFn = if ($null -ne $closure) { $closureDispName } elseif ($owner.Length -gt 0) { (Format-PhpClassDisplayName $owner) + '::' + $definition.Name } else { Get-PhpTypedDisplayName $definition }
                            Throw-PhpError 'Error' ($byRefDispFn + '(): Argument #' + $byRefCheckOrdinal + ' ($' + $pByRefChk.Name + ') could not be passed by reference') "ALL PHP: must be a variable passed by reference (argument '$($pByRefChk.Name)')"
                        }
                    }
                }
                $paramOrdinal = 0
                $nonVarSlotIdx = -1
                foreach ($param in $definition.Params) {
                    $paramOrdinal++
                    if (-not $param.Variadic) { $nonVarSlotIdx++ }
                    if ($param.Variadic) {
                        $varargs = New-PhpArray
                        $varStorage = $varargs.TraversalStorage
                        $extraOffset = 0
                        foreach ($extraArg in $extra) {
                            $extraOffset++
                            $element=$extraArg
                            $key=$null
                            if ($null -ne $extraArg -and $extraArg.PSObject.Properties['PhpType'] -and
                                $extraArg.PhpType -ceq 'named_argument') {
                                $key=$extraArg.Name
                                $element=$extraArg.Value
                            }
                            $isReferenceArgument=($null -ne $element -and
                                $element.PSObject.Properties['PhpType'] -and
                                $element.PhpType -ceq 'refargument')
                            if ($param.ByRef) {
                                if (-not $isReferenceArgument) {
                                    $argLabel = if ($null -ne $key) { ' ($' + $key + ')' } else { '' }
                                    if ($pushedCallFrame -and $state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1); $pushedCallFrame = $false }
                                    if ($null -ne $oldFileContext) { $state.ScriptName = $oldFileContext.ScriptName }
                                    $state.Line = $oldLine
                                    Throw-PhpError 'Error' ((Get-PhpTypedDisplayName $definition) + '(): Argument #' + ($paramOrdinal + $extraOffset - 1) + $argLabel + ' could not be passed by reference') "ALL PHP: must be a variable passed by reference (argument '$($param.Name)')"
                                }
                                $element=$element.Cell
                                Set-PhpArrayItem $varargs $key $element ($null -eq $key)
                            } else {
                                if ($isReferenceArgument) { $element=$element.Value }
                                if ($null -eq $key -and -not ($element -is [pscustomobject])) {
                                    $kInt = if ($varargs.NextIndex -eq [long]::MinValue) { [long]0 } else { [long]$varargs.NextIndex }
                                    $kObj = [AllPhp.ByteValues.PhpKey]::FromInteger($kInt)
                                    $varargs.Items[$kObj] = if ($element -is [string]) { [AllPhp.ByteValues.PhpBytes]::FromUtf8($element) } else { $element }
                                    if ($null -ne $varStorage) {
                                        $tEntry = [pscustomobject]@{Identity=[object]::new();Key=$kObj;Live=$true}
                                        [void]$varStorage.Entries.Add($tEntry); $varStorage.Live[$kObj] = $tEntry
                                    }
                                    $varargs.NextIndex = if ($kInt -eq [long]::MaxValue) { [long]::MaxValue } else { [long]($kInt + 1) }
                                } elseif ($null -ne $key -and -not ($element -is [pscustomobject])) {
                                    $kObj = [AllPhp.ByteValues.PhpKey]::FromString([AllPhp.ByteValues.PhpBytes]::FromUtf8([string]$key))
                                    $varargs.Items[$kObj] = if ($element -is [string]) { [AllPhp.ByteValues.PhpBytes]::FromUtf8($element) } else { $element }
                                    if ($null -ne $varStorage) {
                                        $tEntry = [pscustomobject]@{Identity=[object]::new();Key=$kObj;Live=$true}
                                        [void]$varStorage.Entries.Add($tEntry); $varStorage.Live[$kObj] = $tEntry
                                    }
                                } else {
                                    Set-PhpArrayItem $varargs $key $element ($null -eq $key)
                                }
                            }
                        }
                        if ($bound.ContainsKey($param.Name)) {
                            $named=$bound[$param.Name]
                            if ($param.ByRef -and ($null -eq $named -or
                                $named.PhpType -cne 'refargument')) {
                                if ($pushedCallFrame -and $state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1); $pushedCallFrame = $false }
                                if ($null -ne $oldFileContext) { $state.ScriptName = $oldFileContext.ScriptName }
                                $state.Line = $oldLine
                                Throw-PhpError 'Error' ((Get-PhpTypedDisplayName $definition) + '(): Argument #' + $paramOrdinal + ' ($' + $param.Name + ') could not be passed by reference') "ALL PHP: must be a variable passed by reference (argument '$($param.Name)')"
                            }
                            if ($param.ByRef) { $named=$named.Cell }
                            Set-PhpArrayItem $varargs $param.Name $named $false
                        }
                        $state.Vars[$param.Name] = $varargs
                    } elseif ($bound.ContainsKey($param.Name)) {
                        $provided=$bound[$param.Name]
                        $isReferenceArgument=($null -ne $provided -and
                            $provided.PSObject.Properties['PhpType'] -and
                            $provided.PhpType -ceq 'refargument')
                        if ($param.ByRef) {
                            if (-not $isReferenceArgument) {
                                if ($pushedCallFrame -and $state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1); $pushedCallFrame = $false }
                                if ($null -ne $oldFileContext) { $state.ScriptName = $oldFileContext.ScriptName }
                                $state.Line = $oldLine
                                Throw-PhpError 'Error' ((Get-PhpTypedDisplayName $definition) + '(): Argument #' + $paramOrdinal + ' ($' + $param.Name + ') could not be passed by reference') "ALL PHP: must be a variable passed by reference (argument '$($param.Name)')"
                            }
                            $state.Vars[$param.Name]=$provided.Cell
                        } else {
                            if ($isReferenceArgument) { $provided=$provided.Value }
                            $state.Vars[$param.Name] = Copy-PhpValue $provided
                        }
                        if ($param.PSObject.Properties['TypeName'] -and -not [string]::IsNullOrEmpty($param.TypeName)) {
                            $item = $state.Vars[$param.Name]
                            $cell = $null
                            if (Is-PhpRefCell $item) { $cell = $item; $item = $item.Value }
                            $checked = Convert-PhpTypedValue $item $param.TypeName ('argument $' + $param.Name) ([bool]$callPolicy.ArgumentStrict) (New-PhpTypedContext $definition 'argument' $paramOrdinal $param.Name $callPolicy)
                            if ($null -ne $cell) { $cell.Value = $checked }
                            else { $state.Vars[$param.Name] = $checked }
                        }
                    } elseif ($null -ne $param.Default -and -not ($param.PSObject.Properties['DefaultIgnoredBeforeRequired'] -and [bool]$param.DefaultIgnoredBeforeRequired)) {
                        $prevArgConst = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
                        $state['InConstExpr'] = $true
                        try {
                            $defVal = Copy-PhpValue (Invoke-PhpExpr $param.Default)
                        } finally {
                            $state['InConstExpr'] = $prevArgConst
                        }
                        if ($param.PSObject.Properties['TypeName'] -and -not [string]::IsNullOrEmpty($param.TypeName)) {
                            $defVal = Convert-PhpTypedValue $defVal $param.TypeName ('argument $' + $param.Name) ([bool]$callPolicy.ArgumentStrict) (New-PhpTypedContext $definition 'argument' $paramOrdinal $param.Name $callPolicy)
                        }
                        if ($nonVarSlotIdx -ge 0 -and $nonVarSlotIdx -le $maxBoundNonVarIdx -and $topFrame.Args.Count -gt $nonVarSlotIdx) {
                            $topFrame.Args[$nonVarSlotIdx] = $defVal
                        }
                        $state.Vars[$param.Name] = $defVal
                    } else {
                        Remove-PhpReferenceTemporaryRoots $referenceBindingRoot
                        if ($isCli -or $PhpDiagnostics) {
                            if ($namedStarted) {
                                $missDispFn = if ($null -ne $closure) { $closureDispName } elseif ($owner.Length -gt 0) { (Format-PhpClassDisplayName $owner) + '::' + $definition.Name } else { Get-PhpTypedDisplayName $definition }
                                $acMsg = $missDispFn + '(): Argument #' + $paramOrdinal + ' ($' + $param.Name + ') not passed'
                            } else {
                                $minReq = 0; $hasOpt = $false
                                foreach ($cp in $definition.Params) {
                                    $cpIsOpt = ($cp.Variadic -or ($null -ne $cp.Default -and -not ($cp.PSObject.Properties['DefaultIgnoredBeforeRequired'] -and [bool]$cp.DefaultIgnoredBeforeRequired)))
                                    if ($cpIsOpt) { $hasOpt = $true }
                                    elseif (-not $hasOpt) { $minReq++ }
                                }
                                $passedCnt = if ($null -ne $callArgs) { $callArgs.Count } else { 0 }
                                $expectQual = if ($hasOpt -or ($definition.Params.Count -gt $minReq)) { 'at least ' + $minReq } else { 'exactly ' + $definition.Params.Count }
                                $fnKindPrefix = 'function ' + $(if ($owner.Length -gt 0) { (Format-PhpClassDisplayName $owner) + '::' + $definition.Name } else { Get-PhpTypedDisplayName $definition }) + '()'
                                $callerPathStr = if ($null -ne $callPolicy -and $callPolicy.PSObject.Properties['CallerPath'] -and -not [string]::IsNullOrEmpty([string]$callPolicy.CallerPath)) { [string]$callPolicy.CallerPath } else { [string]$state.ScriptName }
                                $callerLineNum = if ($null -ne $callPolicy -and $callPolicy.PSObject.Properties['CallerLine']) { [long]$callPolicy.CallerLine } else { [long]$oldLine }
                                $acMsg = 'Too few arguments to ' + $fnKindPrefix + ', ' + $passedCnt + ' passed in ' + $callerPathStr + ' on line ' + $callerLineNum + ' and ' + $expectQual + ' expected'
                            }
                            Ensure-PhpPrelude
                            $acObj = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name='ArgumentCountError'; Args=@([pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes $acMsg) }) })
                            if ($null -ne $definitionUnit -and -not [object]::ReferenceEquals($definitionUnit, $state.InternalSourceUnit)) {
                                $acObj.Props['file'] = To-PhpBytes ([string]$definitionUnit.SourcePath)
                                $acObj.Props['line'] = if ($definition.PSObject.Properties['DefinitionLine'] -and $null -ne $definition.DefinitionLine) { [long]$definition.DefinitionLine } else { [long]$oldLine }
                                $acObj | Add-Member -NotePropertyName DefinedSite -NotePropertyValue $true -Force
                            }
                            Throw-PhpObject $acObj ("ALL PHP: Too few arguments for $($definition.Name)")
                        }
                        throw "ALL PHP: Too few arguments for $($definition.Name)"
                    }
                }
                Remove-PhpReferenceTemporaryRoots $referenceBindingRoot
                # Enforce declared parameter types on variadic parameters after binding.
                $parameterNumber=0
                foreach ($param in $definition.Params) {
                    $parameterNumber++
                    if (-not $param.Variadic) { continue }
                    if (-not $param.PSObject.Properties['TypeName'] -or
                        [string]::IsNullOrEmpty($param.TypeName)) { continue }
                    $name=[string]$param.Name
                    $argsArray=$state.Vars[$name]
                    $variadicArgumentNumber=$parameterNumber
                    foreach ($key in @($argsArray.Items.Keys)) {
                        $item=$argsArray.Items[$key]
                        $cell=$null
                        if (Is-PhpRefCell $item) { $cell=$item; $item=$item.Value }
                        $checked=Convert-PhpTypedValue $item $param.TypeName ('argument $' + $name) ([bool]$callPolicy.ArgumentStrict) (New-PhpTypedContext $definition 'argument' $variadicArgumentNumber '' $callPolicy)
                        if ($null -ne $cell) { $cell.Value=$checked }
                        else { Separate-PhpReferenceBacking $argsArray;$argsArray.Items[$key]=$checked }
                        if($key.IsInteger){$variadicArgumentNumber++}
                    }
                }
                $nonVariadicParams = [System.Collections.Generic.List[string]]::new()
                foreach ($param in $definition.Params) {
                    if (-not $param.Variadic) { [void]$nonVariadicParams.Add([string]$param.Name) }
                }
                $topFrame | Add-Member -NotePropertyName RawCallArgs -NotePropertyValue $callArgs -Force
                $topFrame | Add-Member -NotePropertyName ExtraArgs -NotePropertyValue $extra -Force
                $topFrame.PassedArgs = $null
                $topFrame.ParamNames = $nonVariadicParams.ToArray()
                }
                if ($null -ne $object) {
                    $state.Vars['this'] = $object
                    if ($definition.Name -ieq '__construct') {
                        foreach ($parameter in $definition.Params) {
                            if (-not $parameter.Promoted) { continue }
                            $target=[pscustomobject]@{
                                Kind='property'
                                Base=[pscustomobject]@{ Kind='variable'; Name='this' }
                                Name=$parameter.Name; NullSafe=$false
                            }
                            if ($parameter.ByRef) {
                                [void](Set-PhpReferenceTarget $target (Get-PhpVariableCell $parameter.Name))
                            } else {
                                Set-LValue $target (Get-PhpVariableValue $parameter.Name) '='
                            }
                        }
                    }
                }
                $returnType=''
                if ($definition.PSObject.Properties['ReturnType']) {
                    $returnType=[string]$definition.ReturnType
                }
                if ($definition.PSObject.Properties['IsGenerator'] -and $definition.IsGenerator) {
                    [void](Resolve-PhpFramePassedArgs $topFrame)
                    $genResObj = New-PhpGeneratorObject $definition $state.Vars $object $owner $closure $callPolicy $topFrame.PassedArgs $topFrame.ParamNames
                    if ($referenceContext) {
                        if (-not $deferNonRefNotice) {
                            $state.Line = $oldLine
                            Write-PhpDiagnostic 8 $nonRefNotice
                        }
                        $callableRet = [pscustomobject]@{
                            PhpType='refcell'; Value=$genResObj
                            PendingNonRefNotice=$(if ($deferNonRefNotice) { $nonRefNotice } else { '' })
                            PendingNonRefNoticeLine=$oldLine
                        }
                    } else {
                        $callableRet = $genResObj
                    }
                    $callableSucceeded = $true
                } elseif ($null -ne $definition.Expr) {
                    if ($state.ReturnByRef) {
                        $expr=$definition.Expr
                        if ($expr.Kind -in @('variable','dynamic_variable','index','property','static_property')) {
                            $cell=Get-PhpLValueCell $expr
                        } elseif ($expr.Kind -in @('call','method','static_method','invoke')) {
                            $cell=Invoke-PhpReferenceCall $expr $null 'Only variable references should be returned by reference'
                        } elseif ($expr.Kind -ceq 'internal_dispatch') {
                            $dispExprRes = Invoke-PhpInternalDispatch $expr.Args
                            $cell = if (Is-PhpRefCell $dispExprRes) { $dispExprRes } else { [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $dispExprRes) } }
                        } elseif ($isCli -or $PhpDiagnostics) {
                            Write-PhpDiagnostic 8 'Only variable references should be returned by reference'
                            $cell=[pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue (Invoke-PhpExpr $expr)) }
                        } else {
                            throw 'ALL PHP: Reference return requires a writable value'
                        }
                        $cell.Value=Convert-PhpTypedValue $cell.Value $returnType 'return value' ([bool]$definitionUnit.StrictTypes) (New-PhpTypedContext $definition 'return')
                        $callableRet = if ($referenceContext) { $cell } else { $cell.Value }
                        $callableSucceeded = $true
                    } else {
                    $result=Invoke-PhpExpr $definition.Expr
                    if ($returnType -eq 'void') {
                        throw 'ALL PHP: void function cannot return a value'
                    }
                    if ($returnType -eq 'never') {
                        $neverKind = if ($owner.Length -gt 0) { 'method' } else { 'function' }
                        Throw-PhpError 'TypeError' ((Get-PhpTypedDisplayName $definition)+'(): never-returning '+$neverKind+' must not implicitly return') 'ALL PHP: never function returned a value'
                    }
                    $typedExprVal = Convert-PhpTypedValue $result $returnType 'return value' ([bool]$definitionUnit.StrictTypes) (New-PhpTypedContext $definition 'return')
                    if ($referenceContext) {
                        if (-not $deferNonRefNotice) {
                            $state.Line = $oldLine
                            Write-PhpDiagnostic 8 $nonRefNotice
                        }
                        $callableRet = [pscustomobject]@{
                            PhpType='refcell'; Value=(Copy-PhpValue $typedExprVal)
                            PendingNonRefNotice=$(if ($deferNonRefNotice) { $nonRefNotice } else { '' })
                        }
                        $callableSucceeded = $true
                    } else {
                    $callableRet = $typedExprVal
                    $callableSucceeded = $true
                    }
                    }
                } else {
                $didTailTrampoline = $false
                if ($canFastBind -and $null -eq $closure -and [string]::IsNullOrEmpty($owner) -and -not $referenceContext -and
                    [string]::IsNullOrEmpty($returnType) -and -not $state.ReturnByRef -and
                    $null -ne $definition.Body -and $definition.Body.Kind -ceq 'block' -and $null -ne $definition.Body.Body -and $definition.Body.Body.Count -eq 1 -and
                    $definition.Body.Body[0].Kind -ceq 'if' -and ($null -eq $definition.Body.Body[0].No)) {
                    $trampIf = $definition.Body.Body[0]
                    if ($null -ne $trampIf.Yes -and $trampIf.Yes.Kind -ceq 'block' -and $null -ne $trampIf.Yes.Body -and $trampIf.Yes.Body.Count -ge 1) {
                        $trampThenStmts = $trampIf.Yes.Body
                        $trampLastStmt = $trampThenStmts[$trampThenStmts.Count - 1]
                        if ($trampLastStmt.Kind -ceq 'exprstmt' -and $null -ne $trampLastStmt.Expr -and $trampLastStmt.Expr.Kind -ceq 'call' -and
                            -not [string]::IsNullOrEmpty([string]$trampLastStmt.Expr.Name) -and
                            (Test-PhpNameEqual ([string]$trampLastStmt.Expr.Name) ([string]$definition.Name)) -and
                            $trampLastStmt.Expr.Args.Count -eq $defParams.Count) {
                            $trampArgsOk = $true
                            foreach ($taNode in $trampLastStmt.Expr.Args) {
                                if ($null -ne $taNode -and $taNode.Kind -in @('named_argument','spread_argument')) {
                                    $trampArgsOk = $false; break
                                }
                            }
                            if ($trampArgsOk) {
                                $didTailTrampoline = $true
                                $tailDepth = [long]0
                                $maxVirtualDepth = if ($state.Ini.ContainsKey('zend.max_allowed_stack_size')) { [long]80 } else { [long]8192 }
                                while ($true) {
                                    if (-not (Is-Truthy (Invoke-PhpExpr $trampIf.Test))) { break }
                                    for ($ti = 0; $ti -lt ($trampThenStmts.Count - 1); $ti++) {
                                        Invoke-PhpStatement $trampThenStmts[$ti]
                                        if ($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel'] -or $null -ne $state.Flow.LoopControl) { break }
                                    }
                                    if ($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel'] -or $null -ne $state.Flow.LoopControl) { break }
                                    $nextArgVals = [object[]]::new($argCount)
                                    for ($fi = 0; $fi -lt $argCount; $fi++) {
                                        $nextArgVals[$fi] = Invoke-PhpExpr $trampLastStmt.Expr.Args[$fi]
                                    }
                                    $tailDepth++
                                    if (($state.CallDepth + $tailDepth) -ge $maxVirtualDepth) {
                                        if ($isCli -or $PhpDiagnostics) {
                                            Throw-PhpError 'Error' 'Maximum call stack size of 8388608 bytes (zend.max_allowed_stack_size - zend.reserved_stack_size) reached. Infinite recursion?'
                                        }
                                        throw 'ALL PHP: Call depth limit reached (2048)'
                                    }
                                    if (($tailDepth -band 255) -eq 0) {
                                        Check-PhpExecutionTimeout
                                        if ($null -ne $state -and $state.ContainsKey('PendingOomBytes') -and [long]$state['PendingOomBytes'] -gt 0) {
                                            Test-PhpPendingOom
                                        }
                                    }
                                    $state.Vars.Clear()
                                    for ($fi = 0; $fi -lt $argCount; $fi++) {
                                        $nv = $nextArgVals[$fi]
                                        $state.Vars[$defParams[$fi].Name] = if ($nv -is [pscustomobject]) { Copy-PhpValue $nv } else { $nv }
                                    }
                                }
                            }
                        }
                    }
                }
                if (-not $didTailTrampoline -and $canFastBind -and $null -eq $closure -and [string]::IsNullOrEmpty($owner) -and -not $referenceContext -and
                    [string]::IsNullOrEmpty($returnType) -and -not $state.ReturnByRef -and
                    $null -ne $definition.Body -and $definition.Body.Kind -ceq 'block' -and $null -ne $definition.Body.Body) {
                    $linIf = $null
                    $linBaseNode = $null
                    $linRecNode = $null
                    if ($definition.Body.Body.Count -eq 1 -and $definition.Body.Body[0].Kind -ceq 'if' -and
                        $null -ne $definition.Body.Body[0].Yes -and $null -ne $definition.Body.Body[0].No) {
                        $linIf = $definition.Body.Body[0]
                        $linBaseNode = $linIf.Yes
                        $linRecNode = $linIf.No
                    } elseif ($definition.Body.Body.Count -eq 2 -and $definition.Body.Body[0].Kind -ceq 'if' -and
                        $null -ne $definition.Body.Body[0].Yes -and $null -eq $definition.Body.Body[0].No) {
                        $linIf = $definition.Body.Body[0]
                        $linBaseNode = $linIf.Yes
                        $linRecNode = $definition.Body.Body[1]
                    }
                    if ($null -ne $linIf) {
                        $linBaseStmt = if ($linBaseNode.Kind -ceq 'block' -and $null -ne $linBaseNode.Body -and $linBaseNode.Body.Count -eq 1) { $linBaseNode.Body[0] } else { $linBaseNode }
                        $linRecStmt = if ($linRecNode.Kind -ceq 'block' -and $null -ne $linRecNode.Body -and $linRecNode.Body.Count -eq 1) { $linRecNode.Body[0] } else { $linRecNode }
                        if ($null -ne $linBaseStmt -and $linBaseStmt.Kind -ceq 'return' -and
                            (-not ($null -ne $linBaseStmt.Expr -and $linBaseStmt.Expr.Kind -ceq 'call')) -and
                            $null -ne $linRecStmt -and $linRecStmt.Kind -ceq 'return' -and
                            $null -ne $linRecStmt.Expr -and $linRecStmt.Expr.Kind -ceq 'call' -and
                            (-not [string]::IsNullOrEmpty([string]$linRecStmt.Expr.Name)) -and
                            (-not ($linRecStmt.Expr.PSObject.Properties['Callable'] -and $null -ne $linRecStmt.Expr.Callable)) -and
                            $linRecStmt.Expr.Args.Count -eq 2) {
                            $outerCall = $linRecStmt.Expr
                            $oa0 = $outerCall.Args[0]; $oa1 = $outerCall.Args[1]
                            $oa0Bad = ($null -eq $oa0 -or $oa0.Kind -in @('named_argument','spread_argument'))
                            $oa1Bad = ($null -eq $oa1 -or $oa1.Kind -in @('named_argument','spread_argument'))
                            if (-not $oa0Bad -and -not $oa1Bad) {
                                $oa0Rec = ($oa0.Kind -ceq 'call' -and -not [string]::IsNullOrEmpty([string]$oa0.Name) -and (Test-PhpNameEqual ([string]$oa0.Name) ([string]$definition.Name)) -and $oa0.Args.Count -eq $defParams.Count)
                                $oa1Rec = ($oa1.Kind -ceq 'call' -and -not [string]::IsNullOrEmpty([string]$oa1.Name) -and (Test-PhpNameEqual ([string]$oa1.Name) ([string]$definition.Name)) -and $oa1.Args.Count -eq $defParams.Count)
                                if (($oa0Rec -xor $oa1Rec)) {
                                    $linRecIdx = if ($oa0Rec) { 0 } else { 1 }
                                    $linOtherIdx = if ($oa0Rec) { 1 } else { 0 }
                                    $linRecCall = $outerCall.Args[$linRecIdx]
                                    $linOtherArg = $outerCall.Args[$linOtherIdx]
                                    $linArgsOk = ($linOtherArg.Kind -in @('variable','literal','constant','unary'))
                                    if ($linArgsOk) {
                                        foreach ($lra in $linRecCall.Args) {
                                            if ($null -ne $lra -and $lra.Kind -in @('named_argument','spread_argument')) { $linArgsOk = $false; break }
                                        }
                                    }
                                    if ($linArgsOk) {
                                        $didTailTrampoline = $true
                                        $linStack = [System.Collections.Generic.Stack[object]]::new()
                                        $maxLinDepth = if ($state.Ini.ContainsKey('zend.max_allowed_stack_size')) { [long]80 } else { [long]8192 }
                                        while (-not (Is-Truthy (Invoke-PhpExpr $linIf.Test))) {
                                            if (($state.CallDepth + $linStack.Count + 1) -ge $maxLinDepth) {
                                                if ($isCli -or $PhpDiagnostics) {
                                                    Throw-PhpError 'Error' 'Maximum call stack size of 8388608 bytes (zend.max_allowed_stack_size - zend.reserved_stack_size) reached. Infinite recursion?'
                                                }
                                                throw 'ALL PHP: Call depth limit reached (2048)'
                                            }
                                            $ovCur = Invoke-PhpExpr $linOtherArg
                                            $linStack.Push($ovCur)
                                            $nextLinArgs = [object[]]::new($argCount)
                                            for ($li = 0; $li -lt $argCount; $li++) {
                                                $nextLinArgs[$li] = Invoke-PhpExpr $linRecCall.Args[$li]
                                            }
                                            if (($linStack.Count -band 255) -eq 0) {
                                                Check-PhpExecutionTimeout
                                                if ($null -ne $state -and $state.ContainsKey('PendingOomBytes') -and [long]$state['PendingOomBytes'] -gt 0) {
                                                    Test-PhpPendingOom
                                                }
                                            }
                                            $state.Vars.Clear()
                                            for ($li = 0; $li -lt $argCount; $li++) {
                                                $lnv = $nextLinArgs[$li]
                                                $state.Vars[$defParams[$li].Name] = if ($lnv -is [pscustomobject]) { Copy-PhpValue $lnv } else { $lnv }
                                            }
                                        }
                                        $linAcc = if ($null -ne $linBaseStmt.Expr) { Invoke-PhpExpr $linBaseStmt.Expr } else { $null }
                                        while ($linStack.Count -gt 0) {
                                            $popOther = $linStack.Pop()
                                            $sCallArgs = [object[]]::new(2)
                                            $sCallArgs[$linOtherIdx] = [pscustomobject]@{ Kind = 'literal'; Value = $popOther }
                                            $sCallArgs[$linRecIdx] = [pscustomobject]@{ Kind = 'literal'; Value = $linAcc }
                                            $sCallNode = [pscustomobject]@{ Kind = 'call'; Name = $outerCall.Name; Args = $sCallArgs; Line = $linRecStmt.Line }
                                            $linAcc = Invoke-PhpExpr $sCallNode
                                        }
                                        $state.Flow.Returned = $true
                                        $state.Flow.Value = $linAcc
                                        $state.Flow.ReturnedWithExpr = ($null -ne $linBaseStmt.Expr -or $true)
                                    }
                                }
                            }
                        }
                    }
                }
                if (-not $didTailTrampoline) {
                    Invoke-PhpStatement $definition.Body
                }
                if ($returnType -eq 'never') {
                    $neverKind = if ($owner.Length -gt 0) { 'method' } else { 'function' }
                    Throw-PhpError 'TypeError' ((Get-PhpTypedDisplayName $definition)+'(): never-returning '+$neverKind+' must not implicitly return') 'ALL PHP: never function returned'
                }
                if ($returnType -eq 'void' -and $state.Flow.ReturnedWithExpr) {
                    throw 'ALL PHP: void function cannot return a value'
                }
                try {
                    if (-not [string]::IsNullOrEmpty($returnType) -and $returnType -ine 'void' -and -not $state.Flow.ReturnedWithExpr) {
                        $dispRetType = Get-PhpDeclaredTypeDisplay $returnType
                        Throw-PhpError 'TypeError' ((Get-PhpTypedDisplayName $definition)+'(): Return value must be of type '+$dispRetType+', none returned') 'ALL PHP: Function did not return a value'
                    }
                    if ($referenceContext) {
                        if (-not $functionReturnsByRef) {
                            if (-not $deferNonRefNotice) {
                                $state.Line = $oldLine
                                Write-PhpDiagnostic 8 $nonRefNotice
                            }
                            $typedVal = if (-not [string]::IsNullOrEmpty($returnType)) {
                                Convert-PhpTypedValue $state.Flow.Value $returnType 'return value' ([bool]$definitionUnit.StrictTypes) (New-PhpTypedContext $definition 'return')
                            } else {
                                $state.Flow.Value
                            }
                            $callableRet = [pscustomobject]@{
                                PhpType='refcell'; Value=(Copy-PhpValue $typedVal)
                                PendingNonRefNotice=$(if ($deferNonRefNotice) { $nonRefNotice } else { '' })
                            }
                            $callableSucceeded = $true
                        } elseif (-not (Is-PhpRefCell $state.Flow.RefCell)) {
                            if ($isCli -or $PhpDiagnostics) {
                                Write-PhpDiagnostic 8 'Only variable references should be returned by reference'
                                $callableRet = [pscustomobject]@{ PhpType='refcell'; Value=$null }
                                $callableSucceeded = $true
                            } else {
                                throw 'ALL PHP: Function did not return a reference'
                            }
                        } else {
                            if (-not [string]::IsNullOrEmpty($returnType)) {
                                $state.Flow.RefCell.Value=Convert-PhpTypedValue $state.Flow.RefCell.Value $returnType 'return value' ([bool]$definitionUnit.StrictTypes) (New-PhpTypedContext $definition 'return')
                            }
                            if ($state.Flow.RefCell.PSObject.Properties['PendingNonRefNotice'] -and -not [string]::IsNullOrEmpty([string]$state.Flow.RefCell.PendingNonRefNotice)) {
                                $prevNrLine = $state.Line
                                if ($state.Flow.RefCell.PSObject.Properties['PendingNonRefNoticeLine'] -and $null -ne $state.Flow.RefCell.PendingNonRefNoticeLine) {
                                    $state.Line = [long]$state.Flow.RefCell.PendingNonRefNoticeLine
                                }
                                try { Write-PhpDiagnostic 8 ([string]$state.Flow.RefCell.PendingNonRefNotice) } finally { $state.Line = $prevNrLine }
                                $state.Flow.RefCell.PendingNonRefNotice = ''
                            }
                            $callableRet = $state.Flow.RefCell
                            $callableSucceeded = $true
                        }
                    } else {
                    $retRawVal = if ($functionReturnsByRef -and (Is-PhpRefCell $state.Flow.RefCell)) { $state.Flow.RefCell.Value } else { $state.Flow.Value }
                    $retAlreadyVerified = ($state.Flow.ContainsKey('ReturnTypeVerified') -and [bool]$state.Flow['ReturnTypeVerified'])
                    $callableRet = if (-not [string]::IsNullOrEmpty($returnType) -and -not $retAlreadyVerified) {
                        Convert-PhpTypedValue $retRawVal $returnType 'return value' ([bool]$definitionUnit.StrictTypes) (New-PhpTypedContext $definition 'return')
                    } else {
                        $retRawVal
                    }
                    if ($functionReturnsByRef -and -not $state.Flow.ReturnedWithExpr -and ($isCli -or $PhpDiagnostics)) {
                        Write-PhpDiagnostic 8 'Only variable references should be returned by reference'
                    }
                    if ($functionReturnsByRef -and (Is-PhpRefCell $state.Flow.RefCell)) {
                        if (-not [string]::IsNullOrEmpty($returnType)) {
                            $state.Flow.RefCell.Value = $callableRet
                        }
                        if ($state.Flow.RefCell.PSObject.Properties['PendingNonRefNotice'] -and -not [string]::IsNullOrEmpty([string]$state.Flow.RefCell.PendingNonRefNotice)) {
                            $prevNrLine2 = $state.Line
                            if ($state.Flow.RefCell.PSObject.Properties['PendingNonRefNoticeLine'] -and $null -ne $state.Flow.RefCell.PendingNonRefNoticeLine) {
                                $state.Line = [long]$state.Flow.RefCell.PendingNonRefNoticeLine
                            }
                            try { Write-PhpDiagnostic 8 ([string]$state.Flow.RefCell.PendingNonRefNotice) } finally { $state.Line = $prevNrLine2 }
                            $state.Flow.RefCell.PendingNonRefNotice = ''
                        }
                    }
                    $callableSucceeded = $true
                    }
                } catch {
                    if (-not ($isCli -and (Test-PhpCliExit $_)) -and -not (Test-PhpGeneratorYield $_) -and -not (Test-PhpGeneratorYieldFrom $_) -and -not (Test-PhpFiberForceClose $_) -and -not (Test-PhpGeneratorForceClose $_)) {
                        $rtEx = Get-PhpThrown $_
                        if ($null -ne $rtEx -and $state.Flow.ContainsKey('OverriddenPendingException') -and $null -ne $state.Flow['OverriddenPendingException']) {
                            Link-PhpExceptionPrevious $rtEx $state.Flow['OverriddenPendingException']
                        }
                    }
                    throw
                }
                }
            } catch {
                $caughtErrInCall = $_
                throw
            } finally {
                if ($callableSucceeded) { $caughtErrInCall = $null }
                $frameLocalVars = $state.Vars
                $frameLocalGlobals = $state.GlobalBindings
                $frameLocalStatics = $state.StaticBindings
                if ($pushedClosureStack -and $state.ActiveClosureStack.Count -gt 0) {
                    $state.ActiveClosureStack.RemoveAt($state.ActiveClosureStack.Count - 1)
                }
                Remove-PhpReferenceTemporaryRoots $referenceFrameRoot
                $state.ReferenceOwnerFrames.RemoveAt($state.ReferenceOwnerFrames.Count-1)
                $state.CallDepth--
                $state.Line = $oldLine
                $state.QuietDepth = $oldQuiet
                if ($pushedCallFrame -and $state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                $state['LastCallableReturnedWithExpr'] = ($null -ne $state.Flow -and [bool]$state.Flow['ReturnedWithExpr'])
                $state.Vars = $oldVars
                $state.Flow = $oldFlow
                $state.GlobalBindings = $oldGlobals
                $state.StaticBindings = $oldStatics
                $state.CurrentCallable = $oldCallable
                $state['CurrentStaticScope'] = $oldStaticScope
                $state.ClassContext = $oldContext
                $state['CalledClass'] = $oldCalledClass
                $state.TraitContext = $oldTraitContext
                $state.CurrentFunctionName = $oldFnName
                $state.CurrentMethodName = $oldMethodName
                $state.CurrentPropertyName = $oldPropName
                $state.ReturnByRef = $oldReturnByRef
                $state['InConstExpr'] = $oldInConstExpr
                if($null-ne$oldFileContext){Exit-PhpSourceUnitContext $oldFileContext}
                $state.ActiveSourceUnit=$oldSourceUnit
                $state.BuiltinCallPolicy=$oldBuiltinPolicy
                $state.ActiveBuiltinFrame=$oldBuiltinFrameInCall
                if ($frameMemBytes -gt 0) { Free-PhpMemoryAllocation $frameMemBytes }
                if ($frameArgMemCharge -gt 0) { Free-PhpMemoryAllocation $frameArgMemCharge }
                $hasGcSensitive = ([bool]$state['HasDestructibleTracked'] -or $state.ActiveWeakMaps.Count -gt 0 -or $state.WeakRefSingletons.Count -gt 0)
                if ($null -ne $frameLocalVars) {
                    $objVarKeys = [System.Collections.Generic.List[string]]::new()
                    $hasDroppedObjectRef = $false
                    foreach ($fkv in $frameLocalVars.GetEnumerator()) {
                        if ($fkv.Key -ceq 'this') { continue }
                        if ($null -ne $frameLocalGlobals -and $frameLocalGlobals.Contains($fkv.Key)) { continue }
                        if ($null -ne $frameLocalStatics -and $frameLocalStatics.Contains($fkv.Key)) { continue }
                        if ($fkv.Value -is [pscustomobject]) {
                            Add-PhpGcRootReleaseCount $fkv.Value
                            [void]$objVarKeys.Add([string]$fkv.Key)
                            if (-not $hasDroppedObjectRef -and $fkv.Value.PSObject.Properties['PhpType'] -and ($fkv.Value.PhpType -ceq 'object' -or $fkv.Value.PhpType -ceq 'closure' -or $fkv.Value.PhpType -ceq 'first_class_callable' -or $fkv.Value.PhpType -ceq 'refcell')) {
                                $hasDroppedObjectRef = $true
                            }
                        }
                    }
                    $stepUnwindOrigEx = $null
                    $allowStepFrameReclaim = $callableSucceeded
                    $inShutdownUnwind = ($state.ContainsKey('InShutdownDestructors') -and [bool]$state['InShutdownDestructors'])
                    if (-not $allowStepFrameReclaim -and -not $inShutdownUnwind -and $null -ne $caughtErrInCall -and -not (Test-PhpGeneratorYield $caughtErrInCall) -and -not (Test-PhpGeneratorYieldFrom $caughtErrInCall) -and -not ($isCli -and (Test-PhpCliExit $caughtErrInCall))) {
                        $stepUnwindOrigEx = Get-PhpThrown $caughtErrInCall
                        if ($null -ne $stepUnwindOrigEx -or (Test-PhpFiberForceClose $caughtErrInCall) -or (Test-PhpGeneratorForceClose $caughtErrInCall)) {
                            $allowStepFrameReclaim = $true
                        }
                    }
                    if ($allowStepFrameReclaim -and ($hasGcSensitive -or $hasDroppedObjectRef) -and $objVarKeys.Count -gt 1 -and $state.TrackedObjects.Count -gt 0 -and $state.TrackedObjects.Count -le 64 -and -not [bool]$state.DestructorsRan) {
                        $stepDtorExList = [System.Collections.Generic.List[object]]::new()
                        $savedVarsInStep = $state.Vars
                        $stepCallerFrame = [pscustomobject]@{ Vars=$savedVarsInStep; Globals=$state.GlobalBindings; Statics=$state.StaticBindings; Flow=$state.Flow }
                        [void]$state.ReferenceOwnerFrames.Add($stepCallerFrame)
                        $state.Vars = $frameLocalVars
                        try {
                            foreach ($ovk in $objVarKeys) {
                                [void]$frameLocalVars.Remove($ovk)
                                try {
                                    Reclaim-PhpUnreachableObjects $callableRet $object $false $false
                                } catch {
                                    $stepCurEx = $_
                                    if (-not ($isCli -and (Test-PhpCliExit $stepCurEx))) {
                                        $curThrown = Get-PhpThrown $stepCurEx
                                        if ($stepDtorExList.Count -gt 0) {
                                            $prevThrown = Get-PhpThrown $stepDtorExList[$stepDtorExList.Count - 1]
                                            Link-PhpExceptionPrevious $curThrown $prevThrown
                                        } elseif ($null -ne $stepUnwindOrigEx) {
                                            Link-PhpExceptionPrevious $curThrown $stepUnwindOrigEx
                                        }
                                    }
                                    [void]$stepDtorExList.Add($stepCurEx)
                                }
                            }
                        } finally {
                            if ($state.ReferenceOwnerFrames.Count -gt 0) {
                                [void]$state.ReferenceOwnerFrames.RemoveAt($state.ReferenceOwnerFrames.Count - 1)
                            }
                            $state.Vars = $savedVarsInStep
                        }
                        if ($stepDtorExList.Count -gt 0) {
                            $frameLocalVars = $null
                            foreach ($sEx in $stepDtorExList) {
                                if ($isCli -and (Test-PhpCliExit $sEx)) { throw $sEx }
                            }
                            throw $stepDtorExList[$stepDtorExList.Count - 1]
                        }
                    }
                    $frameLocalVars = $null
                }
                if ($callableSucceeded -and $state.TrackedObjects.Count -gt 0 -and -not [bool]$state.DestructorsRan) {
                    $forceFrameReclaim = ($null -ne $objVarKeys -and $objVarKeys.Count -ge 1 -and $hasDroppedObjectRef -and $state.TrackedObjects.Count -le 64)
                    if ($forceFrameReclaim -or [bool]$state['HasDestructibleTracked'] -or $state.ActiveWeakMaps.Count -gt 0 -or $state.WeakRefSingletons.Count -gt 0 -or [long]$state['ObjAllocCount'] -ne [long]$state['LastAutoReclaimAlloc'] -or [long]$state['LastGcCollected'] -ne 0 -or ([bool]$state.GcEnabled -and [long]$state['GcRootBufferCount'] -ge 10000)) {
                        Reclaim-PhpUnreachableObjects $callableRet $object $false (-not $forceFrameReclaim)
                    }
                } elseif (-not $callableSucceeded -and -not $inShutdownUnwind -and $null -ne $caughtErrInCall -and $state.TrackedObjects.Count -gt 0 -and -not [bool]$state.DestructorsRan -and -not (Test-PhpGeneratorYield $caughtErrInCall) -and -not (Test-PhpGeneratorYieldFrom $caughtErrInCall) -and -not ($isCli -and (Test-PhpCliExit $caughtErrInCall))) {
                    $origEx = Get-PhpThrown $caughtErrInCall
                    $isFcUnwind = (Test-PhpFiberForceClose $caughtErrInCall) -or (Test-PhpGeneratorForceClose $caughtErrInCall)
                    if ($null -ne $origEx -or $isFcUnwind) {
                        try {
                            Reclaim-PhpUnreachableObjects $callableRet $object $false $true
                        } catch {
                            $dtorEx = Get-PhpThrown $_
                            Link-PhpExceptionPrevious $dtorEx $origEx
                            throw
                        }
                    }
                }
            }
            if ($callableSucceeded -and $null -ne $state -and $state.ContainsKey('PendingOomBytes') -and [long]$state['PendingOomBytes'] -gt 0) {
                Test-PhpPendingOom
            }
            return $callableRet
        }
        function KeyString-ToValue($encoded) {
            return (Get-PhpKeyValue $encoded)
        }
        function Invoke-PhpCliExit($callArgs) {
            if ($callArgs.Count -gt 1) {
                Throw-PhpError 'ArgumentCountError' ('exit() expects at most 1 argument, ' + $callArgs.Count + ' given')
            }
            $status = [long]0
            if ($callArgs.Count -eq 1) {
                $argument = $callArgs[0]
                if ($null -ne $argument -and $argument.PSObject.Properties['PhpType'] -and
                    $argument.PhpType -ceq 'named_argument') {
                    if ($argument.Name -cne 'status') { Throw-PhpError 'Error' ('Unknown named parameter $' + $argument.Name) }
                    $argument = $argument.Value
                }
                if (Is-PhpRefCell $argument) { $argument = $argument.Value }
                if((Get-PhpBuiltinCallPolicy).ArgumentStrict-and$argument-isnot[long]-and-not(Is-PhpStringValue $argument)){
                    Throw-PhpError 'TypeError' ('exit(): Argument #1 ($status) must be of type string|int, '+(Get-PhpStrictUnionActualType $argument)+' given')
                }
                if ($argument -is [long]) { $status = $argument }
                elseif (Is-PhpStringValue $argument) { Write-PhpBytes $argument }
                elseif ($argument -is [bool]) { if ($argument) { $status = [long]1 } }
                elseif ($null -eq $argument) {
                    Write-PhpDiagnostic 8192 'exit(): Passing null to parameter #1 ($status) of type string|int is deprecated'
                }
                elseif ($argument -is [double]) {
                    if ([double]::IsNaN($argument)) {
                        Write-PhpDiagnostic 2 'unexpected NAN value was coerced to string'
                        Write-PhpBytes 'NAN'
                    } elseif ([double]::IsInfinity($argument) -or
                        $argument -lt -9223372036854775808.0 -or $argument -ge 9223372036854775808.0) {
                        Write-PhpBytes $argument
                    } else {
                        $status = To-PhpInt $argument
                        if ([double]$status -ne $argument) {
                            Write-PhpDiagnostic 8192 ('Implicit conversion from float ' + (To-PhpText $argument) + ' to int loses precision')
                        }
                    }
                }
                elseif ($null -ne $argument -and $argument -is [pscustomobject] -and (($argument.PSObject.Properties['PhpType'] -and $argument.PhpType -ceq 'resource') -or ($argument.PSObject.Properties['IsPhpResource'] -and [bool]$argument.IsPhpResource))) {
                    Throw-PhpError 'TypeError' 'exit(): Argument #1 ($status) must be of type string|int, resource given'
                }
                elseif ((Is-PhpObject $argument) -and $null -ne (Find-OptionalPhpMethod $argument.Class '__toString')) {
                    Write-PhpBytes $argument
                } else {
                    $type = if ($null -ne $argument -and $argument -is [pscustomobject] -and (($argument.PSObject.Properties['PhpType'] -and $argument.PhpType -ceq 'resource') -or ($argument.PSObject.Properties['IsPhpResource'] -and [bool]$argument.IsPhpResource))) { 'resource' } elseif (Is-PhpArray $argument) { 'array' } elseif (Is-PhpObject $argument) { Format-PhpClassDisplayName ([string]$argument.Class) } elseif ($argument -is [bool]) { if ($argument) { 'true' } else { 'false' } } else { $argument.GetType().Name }
                    Throw-PhpError 'TypeError' ('exit(): Argument #1 ($status) must be of type string|int, ' + $type + ' given')
                }
            }
            # PHP's Windows process status is the low unsigned32 bits of zend_long.
            # The worker supplies the same bits to Environment.Exit; no reference
            # status is guessed or substituted in the worker.
            $CliContext['ExitCode'] = [long]($status -band [long]4294967295)
            $CliContext['Terminated'] = $true
            $CliContext['TerminationReason'] = 'exit'
            $signal = [System.Exception]::new('ALL PHP: private CLI exit control signal')
            $signal.Data['AllPhpCliExit'] = $cliExitToken
            throw $signal
        }
        function Initialize-PhpBase64Runtime {
            if ([AllPhp.ByteCodecs.PhpBase64]::ContractVersion -ne 1) { throw 'ALL PHP: Base64 helper contract differs' }
        }
        function Test-PhpBase64StrictArguments {
            if($state.ContainsKey('BuiltinCallPolicy')-and$null-ne$state.BuiltinCallPolicy){return [bool]$state.BuiltinCallPolicy.ArgumentStrict}
            if($state.ContainsKey('ActiveSourceUnit')-and$null-ne$state.ActiveSourceUnit){return [bool]$state.ActiveSourceUnit.StrictTypes}
            return $false
        }
        function ConvertTo-PhpBase64Arguments($arguments,[string]$function) {
            $hasNames=$false
            foreach($argument in $arguments){
                if($null-ne$argument-and$argument.PSObject.Properties['PhpType']-and$argument.PhpType-ceq'named_argument'){$hasNames=$true;break}
            }
            if(-not$hasNames){return ,@($arguments)}
            [string[]]$names=@('string')
            if($function-ceq'base64_decode'){$names=@('string','strict')}
            $bound=[object[]]::new($names.Count);$present=[bool[]]::new($names.Count)
            $extras=[Collections.Generic.List[object]]::new();$position=0;$namedStarted=$false
            foreach($argument in $arguments){
                if($null-ne$argument-and$argument.PSObject.Properties['PhpType']-and$argument.PhpType-ceq'named_argument'){
                    $namedStarted=$true;$index=-1
                    for($i=0;$i-lt$names.Count;$i++){if($argument.Name-ceq$names[$i]){$index=$i;break}}
                    if($index-lt0){Throw-PhpError 'Error' ('Unknown named parameter $'+$argument.Name)}
                    if($present[$index]){Throw-PhpError 'Error' ('Named parameter $'+$argument.Name+' overwrites previous argument')}
                    $bound[$index]=$argument.Value;$present[$index]=$true
                }else{
                    if($namedStarted){Throw-PhpError 'Error' 'Cannot use positional argument after named argument' 'ALL PHP: Positional argument after named argument'}
                    if($position-lt$names.Count){$bound[$position]=$argument;$present[$position]=$true}
                    else{[void]$extras.Add($argument)}
                    $position++
                }
            }
            if(-not$present[0]){Throw-PhpError 'ArgumentCountError' ($function+'(): Argument #1 ($string) not passed')}
            $result=[Collections.Generic.List[object]]::new();[void]$result.Add($bound[0])
            if($names.Count-eq2-and$present[1]){[void]$result.Add($bound[1])}
            foreach($extra in $extras){[void]$result.Add($extra)}
            return ,($result.ToArray())
        }
        function Get-PhpBase64ActualType($value) {
            if(Is-PhpRefCell $value){$value=$value.Value}
            if($value-is[bool]){if($value){return 'true'};return 'false'}
            return (Get-PhpBuiltinTypeName $value)
        }
        function ConvertTo-PhpBase64Input($value,[string]$function) {
            if(Is-PhpRefCell $value){$value=$value.Value}
            if(Is-PhpStringValue $value){return (To-PhpBytes $value)}
            if(Test-PhpBase64StrictArguments){
                Throw-PhpError 'TypeError' ($function+'(): Argument #1 ($string) must be of type string, '+(Get-PhpBase64ActualType $value)+' given')
            }
            return (ConvertTo-PhpBuiltinBytes $value $function 1 'string')
        }
        function ConvertTo-PhpBase64StrictFlag($value) {
            if(Is-PhpRefCell $value){$value=$value.Value}
            if($value-is[bool]){return $value}
            if(Test-PhpBase64StrictArguments){
                Throw-PhpError 'TypeError' ('base64_decode(): Argument #2 ($strict) must be of type bool, '+(Get-PhpBase64ActualType $value)+' given')
            }
            if($null-eq$value){
                Write-PhpDiagnostic 8192 'base64_decode(): Passing null to parameter #2 ($strict) of type bool is deprecated'
                return $false
            }
            if((Is-PhpStringValue $value)-or(Is-PhpNum $value)){return (Is-Truthy $value)}
            Throw-PhpError 'TypeError' ('base64_decode(): Argument #2 ($strict) must be of type bool, '+(Get-PhpBase64ActualType $value)+' given')
        }

        function Get-PhpBuiltinTypeName($value) {
            if (Is-PhpRefCell $value) { $value=$value.Value }
            if ($null -eq $value) { return 'null' }
            if (Is-PhpStringValue $value) { return 'string' }
            if ($value -is [long]) { return 'int' }
            if ($value -is [double]) { return 'float' }
            if ($value -is [bool]) { return 'bool' }
            if (Is-PhpArray $value) { return 'array' }
            if ($null -ne $value -and $value -is [pscustomobject] -and $value.PSObject.Properties['IsPhpResource'] -and [bool]$value.IsPhpResource) { return 'resource' }
            if ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -in @('closure','first_class_callable')) { return 'Closure' }
            if (Is-PhpObject $value) { return $value.Class }
            return $value.GetType().Name
        }
