        function Get-PhpClassConstant([string]$className, [string]$constName, [string]$refLabel = '', [bool]$suppressDeprecated = $false) {
            $className=Resolve-PhpClass $className
            if (Test-PhpNameEqual $constName 'class') { return (To-PhpBytes $className) }
            if ($phpPreludeTriggers.Contains($className)) { Ensure-PhpPrelude }
            if (-not $state.Classes.ContainsKey($className) -and -not $state.Interfaces.ContainsKey($className) -and -not $state.Traits.ContainsKey($className)) {
                [void](Invoke-PhpAutoload $className)
            }
            if ($state.Classes.ContainsKey($className)) {
                $chain = Get-PhpClassChain $className
                for ($ci = 0; $ci -lt $chain.Count; $ci++) {
                    $cls = $chain[$ci]
                    if ($cls.PSObject.Properties['Enum'] -and [bool]$cls.Enum -and
                        -not ($cls.PSObject.Properties['EnumCasesUpdating'] -and [bool]$cls.EnumCasesUpdating)) {
                        Ensure-PhpEnumCasesInitialized $cls
                    }
                    if ($cls.Constants.ContainsKey($constName)) {
                        $entry=$cls.Constants[$constName]
                        if ($ci -gt 0 -and $entry.Visibility -ceq 'private') {
                            continue
                        }
                        Assert-PhpVisibility $entry.Visibility $entry.Owner 'constant' $constName
                        if (-not $suppressDeprecated -and $entry.PSObject.Properties['Attributes'] -and $null -ne $entry.Attributes -and @($entry.Attributes).Count -gt 0) {
                            $cOwnerMeta = if ($state.Classes.ContainsKey($entry.Owner)) { $state.Classes[$entry.Owner] } elseif ($state.Interfaces.ContainsKey($entry.Owner)) { $state.Interfaces[$entry.Owner] } else { $null }
                            $cDefUnit = if ($null -ne $cOwnerMeta -and $cOwnerMeta.PSObject.Properties['IsInternalPrelude'] -and [bool]$cOwnerMeta.IsInternalPrelude) {
                                $state.InternalSourceUnit
                            } elseif ($entry.PSObject.Properties['Expr'] -and $null -ne $entry.Expr -and $entry.Expr.PSObject.Properties['StrictSourceUnit']) {
                                $entry.Expr.StrictSourceUnit
                            } else {
                                $null
                            }
                            $cKindPrefix = if ($entry.PSObject.Properties['IsEnumCase'] -and [bool]$entry.IsEnumCase) { 'Enum case ' } else { 'Constant ' }
                            $cSubject = $cKindPrefix + (Format-PhpClassDisplayName ([string]$entry.Owner)) + '::' + $constName
                            Invoke-PhpDeprecatedAttributeEmit $entry.Attributes $cDefUnit $cSubject ([string]$entry.Owner) ('classconst:' + [string]$entry.Owner + '::' + $constName)
                        }
                        return (Evaluate-PhpLazyConstantEntry $entry $constName $refLabel)
                    }
                }
                foreach ($cls in $chain) {
                    foreach ($name in $cls.Interfaces) {
                        foreach ($iface in (Get-PhpInterfaceChain $name)) {
                            if ($iface.Constants.ContainsKey($constName)) {
                                $ifEntry = $iface.Constants[$constName]
                                if (-not $suppressDeprecated -and $ifEntry.PSObject.Properties['Attributes'] -and $null -ne $ifEntry.Attributes -and @($ifEntry.Attributes).Count -gt 0) {
                                    $ifUnit = if ($iface.PSObject.Properties['IsInternalPrelude'] -and [bool]$iface.IsInternalPrelude) {
                                        $state.InternalSourceUnit
                                    } elseif ($ifEntry.PSObject.Properties['Expr'] -and $null -ne $ifEntry.Expr -and $ifEntry.Expr.PSObject.Properties['StrictSourceUnit']) {
                                        $ifEntry.Expr.StrictSourceUnit
                                    } else {
                                        $null
                                    }
                                    $ifSubject = 'Constant ' + (Format-PhpClassDisplayName ([string]$ifEntry.Owner)) + '::' + $constName
                                    Invoke-PhpDeprecatedAttributeEmit $ifEntry.Attributes $ifUnit $ifSubject ([string]$ifEntry.Owner) ('classconst:' + [string]$ifEntry.Owner + '::' + $constName)
                                }
                                return (Evaluate-PhpLazyConstantEntry $ifEntry $constName $refLabel)
                            }
                        }
                    }
                }
            } elseif ($state.Interfaces.ContainsKey($className)) {
                foreach ($iface in (Get-PhpInterfaceChain $className)) {
                    if ($iface.Constants.ContainsKey($constName)) {
                        $ifEntry = $iface.Constants[$constName]
                        if (-not $suppressDeprecated -and $ifEntry.PSObject.Properties['Attributes'] -and $null -ne $ifEntry.Attributes -and @($ifEntry.Attributes).Count -gt 0) {
                            $ifUnit = if ($iface.PSObject.Properties['IsInternalPrelude'] -and [bool]$iface.IsInternalPrelude) {
                                $state.InternalSourceUnit
                            } elseif ($ifEntry.PSObject.Properties['Expr'] -and $null -ne $ifEntry.Expr -and $ifEntry.Expr.PSObject.Properties['StrictSourceUnit']) {
                                $ifEntry.Expr.StrictSourceUnit
                            } else {
                                $null
                            }
                            $ifSubject = 'Constant ' + (Format-PhpClassDisplayName ([string]$ifEntry.Owner)) + '::' + $constName
                            Invoke-PhpDeprecatedAttributeEmit $ifEntry.Attributes $ifUnit $ifSubject ([string]$ifEntry.Owner) ('classconst:' + [string]$ifEntry.Owner + '::' + $constName)
                        }
                        return (Evaluate-PhpLazyConstantEntry $ifEntry $constName $refLabel)
                    }
                }
            } elseif ($state.Traits.ContainsKey($className)) {
                Throw-PhpError 'Error' ('Cannot access trait constant ' + (Format-PhpClassDisplayName $className) + '::' + $constName + ' directly') 'ALL PHP: Cannot access trait constant directly'
            } else {
                Throw-PhpError 'Error' ('Class "' + $className + '" not found') "ALL PHP: Undefined class '$className'"
            }
            $inConstEval = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
            $errRefName = if ($inConstEval -and $refLabel -cmatch '^(?i)(self|parent|static)::') { $Matches[1].ToLowerInvariant() + '::' + $constName } else { (Format-PhpClassDisplayName $className) + '::' + $constName }
            Throw-PhpError 'Error' ('Undefined constant ' + $errRefName) "ALL PHP: Undefined class constant '$constName'"
        }
        function Resolve-PhpFunctionNodeName($node) {
            if (-not $node.PSObject.Properties['Fallback'] -or $null -eq $node.Fallback) {
                if ($state.Functions.ContainsKey($node.Name) -or $phpBuiltinNames.Contains($node.Name) -or (Test-PhpNativeFunction $node.Name) -or (Test-PhpPolyglotAllFunction $node.Name)) { return $node.Name }
                Throw-PhpError 'Error' ("Call to undefined function " + $node.Name + '()')
            }
            if ($null -ne $node.ResolvedName) { return $node.ResolvedName }
            # A call site's first successful namespace/global binding is retained, like PHP's
            # runtime cache. Conditional/nested declarations are not installed during parsing.
            if ($state.Functions.ContainsKey($node.Name) -or (Test-PhpNativeFunction $node.Name)) { $node.ResolvedName = $node.Name }
            elseif ($state.Functions.ContainsKey($node.Fallback) -or $phpBuiltinNames.Contains($node.Fallback) -or (Test-PhpNativeFunction $node.Fallback) -or (Test-PhpPolyglotAllFunction $node.Fallback)) {
                $node.ResolvedName = $node.Fallback
            } else {
                # A failed lookup must remain unresolved: a later conditional declaration can
                # install the function before this same expression is reached again.
                Throw-PhpError 'Error' ("Call to undefined function " + $node.Name + '()')
            }
            return $node.ResolvedName
        }
        function Resolve-PhpConstantNodeName($node) {
            if (-not $node.PSObject.Properties['Fallback'] -or $null -eq $node.Fallback) { return $node.Name }
            if ($null -ne $node.ResolvedName) { return $node.ResolvedName }
            if ($state.Constants.ContainsKey($node.Name) -or $phpConstants.ContainsKey($node.Name)) {
                $node.ResolvedName = $node.Name
            } elseif ($node.Fallback -ceq '__COMPILER_HALT_OFFSET__' -and
                $null -ne $state.ActiveSourceUnit -and
                $state.SourceUnitArtifacts.ContainsKey($state.ActiveSourceUnit) -and
                $null -ne $state.SourceUnitArtifacts[$state.ActiveSourceUnit].CompilerHaltOffset) {
                $node.ResolvedName = $node.Fallback
            } elseif ($state.Constants.ContainsKey($node.Fallback) -or $phpConstants.ContainsKey($node.Fallback)) {
                $node.ResolvedName = $node.Fallback
            } else { return $node.Name }
            return $node.ResolvedName
        }
        function Invoke-PhpReferenceCall($node, $callPolicy=$null, [string]$nonRefNotice = 'Only variables should be assigned by reference', [bool]$deferNonRefNotice = $false) {
            if($null-eq$callPolicy){$callPolicy=Get-PhpDirectCallPolicy}
            $savedRefSiteLine = $state.Line
            $callSiteLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { [long]$node.Line } else { [long]$savedRefSiteLine }
            $state.Line = $callSiteLine
            try {
            # A function declared with & returns the same cell as its lvalue.
            # Ordinary function calls continue to return the dereferenced value.
            if ($node.Kind -ceq 'binary' -and $node.Op -ceq '|>') {
                $lhsPipe = Invoke-PhpExpr $node.Left
                $rhsPipe = Invoke-PhpExpr $node.Right
                return (Invoke-PhpPipeOperator $lhsPipe $rhsPipe $false $true $nonRefNotice $deferNonRefNotice)
            }
            if ($node.Kind -eq 'call') {
                if ($node.Name -ceq '__all_internal_dispatch') {
                    $dispRes = Invoke-PhpInternalDispatch $node.Args
                    if (Is-PhpRefCell $dispRes) { return $dispRes }
                    return [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $dispRes); PendingNonRefNotice='' }
                }
                $callName = Resolve-PhpFunctionNodeName $node
                if (-not $state.Functions.ContainsKey($callName)) {
                    if (Test-PhpNativeFunction $callName) { Throw-PhpNativeUnsupported 'native reference-return calls are not implemented' }
                    if (($isCli -or $PhpDiagnostics) -and ($phpBuiltinNames.Contains($callName) -or (Test-PhpPolyglotAllFunction $callName))) {
                        $builtinRes = Invoke-PhpExpr $node
                        $state.Line = $callSiteLine
                        if (-not $deferNonRefNotice) {
                            Write-PhpDiagnostic 8 $nonRefNotice
                        }
                        return [pscustomobject]@{
                            PhpType='refcell'; Value=(Copy-PhpValue $builtinRes)
                            PendingNonRefNotice=$(if ($deferNonRefNotice) { $nonRefNotice } else { '' })
                        }
                    }
                    throw 'ALL PHP: Reference return requires a declared function'
                }
                $def=$state.Functions[$callName]
                $args=Evaluate-PhpUserArguments $node.Args $def
                return (Invoke-PhpCallable $def $args $null '' $null $true $callPolicy $nonRefNotice $deferNonRefNotice)
            }
            if ($node.Kind -eq 'method') {
                $object=Invoke-PhpExpr $node.Base
                $methodName = Resolve-PhpMemberNodeName $node
                if ($null -ne $object -and $object.PSObject.Properties['PhpType'] -and $object.PhpType -ceq 'closure' -and (Test-PhpNameEqual $methodName '__invoke')) {
                    $args = Evaluate-PhpUserArguments $node.Args $object.Definition
                    return (Invoke-PhpCallable $object.Definition $args $object.BoundThis '' $object $true $callPolicy $nonRefNotice $deferNonRefNotice)
                }
                if (-not (Is-PhpObject $object)) { throw 'ALL PHP: Reference method requires object' }
                $def=Find-PhpMethod $object.Class $methodName
                Assert-PhpVisibility $def.Visibility $def.Owner 'method' $def.Name
                $args=Evaluate-PhpUserArguments $node.Args $def
                $receiver=if ($def.Static) { $null } else { $object }
                return (Invoke-PhpCallable $def $args $receiver $def.Owner $null $true $callPolicy $nonRefNotice $deferNonRefNotice)
            }
            if ($node.Kind -eq 'static_method') {
                $klass=Resolve-PhpClassNode $node.Base
                $methodName = Resolve-PhpMemberNodeName $node
                $def=Find-PhpMethod $klass $methodName
                Assert-PhpVisibility $def.Visibility $def.Owner 'method' $def.Name
                $args=Evaluate-PhpUserArguments $node.Args $def
                $receiver=$null
                if (-not $def.Static -and $state.Vars.ContainsKey('this')) {
                    $receiver=Get-PhpVariableValue 'this'
                }
                if (-not $def.Static -and -not (Is-PhpObject $receiver)) {
                    throw 'ALL PHP: Non-static method cannot be called statically'
                }
                return (Invoke-PhpCallable $def $args $receiver $def.Owner $null $true $callPolicy $nonRefNotice $deferNonRefNotice)
            }
            if ($node.Kind -eq 'invoke') {
                $callee=Assert-PhpValueCallable (Invoke-PhpExpr $node.Callee)
                if ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and
                    $callee.PhpType -ceq 'closure') {
                    $args=Evaluate-PhpUserArguments $node.Args $callee.Definition
                    return (Invoke-PhpCallable $callee.Definition $args $callee.BoundThis '' $callee $true $callPolicy $nonRefNotice $deferNonRefNotice)
                }
                if ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and
                    $callee.PhpType -ceq 'first_class_callable') {
                    $savedRefFccCtx = $state.ClassContext
                    $savedRefFccCalled = $state['CalledClass']
                    $hasRefFccScope = ($callee.PSObject.Properties['ScopeClass'] -and -not [string]::IsNullOrEmpty([string]$callee.ScopeClass))
                    if ($hasRefFccScope) {
                        $state.ClassContext = [string]$callee.ScopeClass
                        if ($callee.PSObject.Properties['CalledClass'] -and -not [string]::IsNullOrEmpty([string]$callee.CalledClass)) {
                            $state['CalledClass'] = [string]$callee.CalledClass
                        }
                    }
                    try {
                        $fccDef = Get-PhpValueCallableDefinition $callee
                        if ($null -ne $fccDef) {
                            $args = Evaluate-PhpUserArguments $node.Args $fccDef
                            $recv = if ($callee.Mode -ceq 'method') { $callee.BoundThis } else { $null }
                            $fccOwner = if ($callee.Mode -ceq 'function') { '' } else { [string]$fccDef.Owner }
                            $fccCalled = if ($callee.PSObject.Properties['CalledClass']) { [string]$callee.CalledClass } else { $fccOwner }
                            return (Invoke-PhpCallable $fccDef $args $recv $fccOwner $null $true $callPolicy $nonRefNotice $deferNonRefNotice $fccCalled)
                        }
                    } finally {
                        if ($hasRefFccScope) {
                            $state.ClassContext = $savedRefFccCtx
                            $state['CalledClass'] = $savedRefFccCalled
                        }
                    }
                }
                if (Is-PhpObject $callee) {
                    $invDef = Find-OptionalPhpMethod $callee.Class '__invoke'
                    if ($null -ne $invDef) {
                        Assert-PhpVisibility $invDef.Visibility $invDef.Owner 'method' $invDef.Name
                        $args = Evaluate-PhpUserArguments $node.Args $invDef
                        return (Invoke-PhpCallable $invDef $args $callee $invDef.Owner $null $true $callPolicy $nonRefNotice $deferNonRefNotice)
                    }
                }
                if ($callee -is [string] -and $state.Functions.ContainsKey($callee)) {
                    $def=$state.Functions[$callee]
                    $args=Evaluate-PhpUserArguments $node.Args $def
                    return (Invoke-PhpCallable $def $args $null '' $null $true $callPolicy $nonRefNotice $deferNonRefNotice)
                }
            }
            throw 'ALL PHP: Reference return requires a reference-returning callable'
            } finally {
                $state.Line = $savedRefSiteLine
            }
        }
        function Get-PhpForeachObjectPropertyRefCell($targetObj, $feDecl, [string]$propName, $pStore, [string]$pKey) {
            if ($targetObj.Class -ne 'stdClass' -and $state.Classes.ContainsKey($targetObj.Class)) {
                if ($null -ne $feDecl) {
                    if ([bool]$feDecl.Readonly) {
                        Throw-PhpError 'Error' ('Cannot acquire reference to readonly property ' + (Format-PhpClassDisplayName $feDecl.Owner) + '::$' + $feDecl.Name)
                    }
                    Assert-PhpSetVisibility $feDecl 'indirect'
                }
            }
            $existingSlot = $pStore[$pKey]
            if (-not (Is-PhpRefCell $existingSlot)) {
                $existingSlot = [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $existingSlot) }
                if ($targetObj.Class -ne 'stdClass' -and $state.Classes.ContainsKey($targetObj.Class)) {
                    if ($null -ne $feDecl -and -not [string]::IsNullOrEmpty([string]$feDecl.TypeName)) {
                        $feList = [System.Collections.Generic.List[object]]::new()
                        [void]$feList.Add([pscustomobject]@{ Store=$pStore; Key=[string]$pKey; Declared=$feDecl; Initialized=$true })
                        $existingSlot | Add-Member -NotePropertyName TypedTargets -NotePropertyValue $feList -Force
                    }
                }
                $pStore[$pKey] = $existingSlot
            }
            return $existingSlot
        }
        function Set-PhpForeachValue($node, $val) {
            if ($node.PSObject.Properties['ValueTarget'] -and $null -ne $node.ValueTarget) {
                Set-LValue $node.ValueTarget $val '='
            } else {
                Set-PhpVariableValue $node.ValueName $val
            }
        }
        function Resolve-PhpClassRef($raw) {
            if (Is-PhpObject $raw) { return [string]$raw.Class }
            if (Is-PhpStringValue $raw) { return (Resolve-PhpClass ((Get-PhpHostText $raw).TrimStart('\'))) }
            Throw-PhpError 'Error' 'Class name must be a valid object or a string'
        }
        function Resolve-PhpClassNode($node) {
            if ($null -ne $node -and $node.PSObject.Properties['Kind'] -and $node.Kind -ceq 'class_name') {
                return (Resolve-PhpClass ([string]$node.Name))
            }
            return (Resolve-PhpClassRef (Invoke-PhpExpr $node))
        }
        function Register-PhpClass($node) {
            $clsErrLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line) { [long]$node.Line } else { [long]$state.Line }
            if (-not $state.ParsingInternalPrelude) {
                if ($node.Name -ieq 'stdClass') {
                    Throw-PhpStrictCompileError 'Cannot redeclare class stdClass' $clsErrLine "ALL PHP: Type already declared 'stdClass'"
                }
                if ($phpPreludeTriggers.Contains($node.Name)) { Ensure-PhpPrelude }
            }
            if ($state.Classes.ContainsKey($node.Name) -or
                $state.Interfaces.ContainsKey($node.Name) -or
                $state.Traits.ContainsKey($node.Name)) {
                Throw-PhpTypeRedeclaration $node.Name $clsErrLine
            }
            $unlinkedEntry = [pscustomobject]@{ Node=$node; HasVarianceDeps=$false; ParentMissing=$false }
            $state.UnlinkedClasses[$node.Name] = $unlinkedEntry
            $prevDeferVarInReg = if ($state.ContainsKey('DeferVarianceChecks')) { $state['DeferVarianceChecks'] } else { $false }
            $prevCurDefObsInReg = if ($state.ContainsKey('CurrentClassDeferredObligations')) { $state['CurrentClassDeferredObligations'] } else { $null }
            $curDefObs = [System.Collections.Generic.List[object]]::new()
            $inHoistNow = ($state.ContainsKey('InTypeHoist') -and [bool]$state['InTypeHoist'])
            try {
            if ($null -ne $node.Parent) {
                if ($node.Parent -ieq 'stdClass' -and -not $state.Classes.ContainsKey('stdClass')) {
                    $state.Classes['stdClass'] = [pscustomobject]@{
                        Name='stdClass'; Parent=$null
                        Methods=[System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                        Properties=@(); StaticValues=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        Constants=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                        Interfaces=@(); Abstract=$false; Final=$false; Readonly=$false; StaticsNeedRuntimeInit=$false
                        Attributes=@([pscustomobject]@{ Name='AllowDynamicProperties'; Args=@() })
                        IsInternalPrelude=$true
                    }
                }
                if ($phpPreludeTriggers.Contains($node.Parent)) { Ensure-PhpPrelude }
                if (-not $state.Classes.ContainsKey($node.Parent)) {
                    try {
                        [void](Invoke-PhpAutoload $node.Parent)
                    } catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        $pLoadEx = Get-PhpThrown $_
                        if ($null -ne $pLoadEx -and [bool]$unlinkedEntry.HasVarianceDeps) {
                            Remove-PhpCaughtThrown $_
                            $vDepMsg = 'During inheritance of ' + (Format-PhpClassDisplayName $node.Name) + ' with variance dependencies: Uncaught ' + (To-PhpText (Get-PhpThrowableString $pLoadEx))
                            Throw-PhpStrictCompileError $vDepMsg $clsErrLine '' $true
                        }
                        throw
                    }
                }
                if ($state.Interfaces.ContainsKey($node.Parent)) {
                    Throw-PhpStrictCompileError ('Class ' + (Format-PhpClassDisplayName $node.Name) + ' cannot extend interface ' + (Format-PhpClassDisplayName $node.Parent)) $clsErrLine "ALL PHP: Parent class not defined '$($node.Parent)'"
                }
                if ($state.Traits.ContainsKey($node.Parent)) {
                    Throw-PhpStrictCompileError ('Class ' + (Format-PhpClassDisplayName $node.Name) + ' cannot extend trait ' + (Format-PhpClassDisplayName $node.Parent)) $clsErrLine "ALL PHP: Parent class not defined '$($node.Parent)'"
                }
                if (-not $state.Classes.ContainsKey($node.Parent)) {
                    if ([bool]$unlinkedEntry.HasVarianceDeps) {
                        $unlinkedEntry.ParentMissing = $true
                        Resolve-PhpDelayedVarianceObligations $true $null
                    }
                    Throw-PhpError 'Error' ('Class "' + $node.Parent + '" not found') "ALL PHP: Parent class not defined '$($node.Parent)'"
                }
            }
            if ($null -ne $node.Parent -and $state.Classes[$node.Parent].Final) {
                $parentDisp = Format-PhpClassDisplayName ([string]$state.Classes[$node.Parent].Name)
                if ($state.Classes[$node.Parent].PSObject.Properties['Enum'] -and [bool]$state.Classes[$node.Parent].Enum) {
                    Throw-PhpStrictCompileError ('Class ' + (Format-PhpClassDisplayName $node.Name) + ' cannot extend enum ' + $parentDisp) $clsErrLine "ALL PHP: Cannot extend final class '$($node.Parent)'"
                }
                if ($isCli -or $PhpDiagnostics) {
                    Throw-PhpStrictCompileError ('Class ' + (Format-PhpClassDisplayName $node.Name) + ' cannot extend final class ' + $parentDisp) $clsErrLine "ALL PHP: Cannot extend final class '$($node.Parent)'"
                }
                throw "ALL PHP: Cannot extend final class '$($node.Parent)'"
            }
            if ($null -ne $node.Parent -and $state.Classes[$node.Parent].Readonly -and -not $node.Readonly) {
                Throw-PhpStrictCompileError ('Non-readonly class ' + (Format-PhpClassDisplayName $node.Name) + ' cannot extend readonly class ' + (Format-PhpClassDisplayName $node.Parent)) $clsErrLine 'ALL PHP: Non-readonly class cannot extend readonly class'
            }
            if ($node.Readonly -and $null -ne $node.Parent -and -not $state.Classes[$node.Parent].Readonly) {
                Throw-PhpStrictCompileError ('Readonly class ' + (Format-PhpClassDisplayName $node.Name) + ' cannot extend non-readonly class ' + (Format-PhpClassDisplayName $node.Parent)) $clsErrLine 'ALL PHP: Readonly class cannot extend non-readonly class'
            }
            if ([bool]$node.Readonly -and $node.PSObject.Properties['Attributes'] -and $null -ne $node.Attributes -and -not (Test-PhpHasAttrName $node.Attributes 'DelayedTargetValidation')) {
                foreach ($clsAttr in @($node.Attributes)) {
                    if (Test-PhpNameEqual ([string]$clsAttr.Name).TrimStart([char]92) 'AllowDynamicProperties') {
                        Throw-PhpStrictCompileError ('Cannot apply #[\AllowDynamicProperties] to readonly class ' + (Format-PhpClassDisplayName ([string]$node.Name))) $clsErrLine
                    }
                }
            }
            $seenIfaces = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            foreach ($iface in $node.Interfaces) {
                if ($phpPreludeTriggers.Contains($iface)) { Ensure-PhpPrelude }
                if (-not $state.Interfaces.ContainsKey($iface) -and -not $state.Classes.ContainsKey($iface) -and -not $state.Traits.ContainsKey($iface)) {
                    try {
                        [void](Invoke-PhpAutoload $iface)
                    } catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        $ifLoadEx = Get-PhpThrown $_
                        if ($null -ne $ifLoadEx -and [bool]$unlinkedEntry.HasVarianceDeps) {
                            Remove-PhpCaughtThrown $_
                            $vDepMsgIf = 'During inheritance of ' + (Format-PhpClassDisplayName $node.Name) + ' with variance dependencies: Uncaught ' + (To-PhpText (Get-PhpThrowableString $ifLoadEx))
                            Throw-PhpStrictCompileError $vDepMsgIf $clsErrLine '' $true
                        }
                        throw
                    }
                }
                if ($state.Classes.ContainsKey($iface) -or $state.Traits.ContainsKey($iface)) {
                    Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + ' cannot implement ' + (Format-PhpClassDisplayName $iface) + ' - it is not an interface') $clsErrLine "ALL PHP: Undefined interface '$iface'"
                }
                if (-not $state.Interfaces.ContainsKey($iface)) {
                    Throw-PhpError 'Error' ('Interface "' + $iface + '" not found') "ALL PHP: Undefined interface '$iface'"
                }
                if (-not $seenIfaces.Add($iface)) {
                    Throw-PhpStrictCompileError ('Class ' + (Format-PhpClassDisplayName $node.Name) + ' cannot implement previously implemented interface ' + (Format-PhpClassDisplayName $iface)) $clsErrLine
                }
                foreach ($ifNode in (Get-PhpInterfaceChain $iface)) {
                    if (Test-PhpNameEqual $ifNode.Name 'BackedEnum') {
                        Throw-PhpStrictCompileError ('Non-enum class ' + (Format-PhpClassDisplayName $node.Name) + ' cannot implement interface BackedEnum') $clsErrLine
                    }
                    if (Test-PhpNameEqual $ifNode.Name 'UnitEnum') {
                        Throw-PhpStrictCompileError ('Non-enum class ' + (Format-PhpClassDisplayName $node.Name) + ' cannot implement interface UnitEnum') $clsErrLine
                    }
                    if (Test-PhpNameEqual $ifNode.Name 'Throwable' -and -not $state.ParsingInternalPrelude) {
                        $extendsThrowableRoot = $false
                        $chkPar = $node.Parent
                        while (-not [string]::IsNullOrEmpty($chkPar) -and $state.Classes.ContainsKey($chkPar)) {
                            if ((Test-PhpNameEqual $chkPar 'Exception') -or (Test-PhpNameEqual $chkPar 'Error')) {
                                $extendsThrowableRoot = $true; break
                            }
                            $chkPar = $state.Classes[$chkPar].Parent
                        }
                        if (-not $extendsThrowableRoot -and -not (Test-PhpNameEqual $node.Name 'Exception') -and -not (Test-PhpNameEqual $node.Name 'Error')) {
                            Throw-PhpStrictCompileError ('Class ' + (Format-PhpClassDisplayName $node.Name) + ' cannot implement interface Throwable, extend Exception or Error instead') $clsErrLine
                        }
                    }
                }
            }
            $implIter = $false; $implIterAgg = $false
            $curIterAnc = $node.Parent
            while ($null -ne $curIterAnc -and $state.Classes.ContainsKey($curIterAnc)) {
                $ancDefIter = $state.Classes[$curIterAnc]
                foreach ($ancIf in @($ancDefIter.Interfaces)) {
                    foreach ($ancIfNode in (Get-PhpInterfaceChain $ancIf)) {
                        if (Test-PhpNameEqual $ancIfNode.Name 'Iterator') { $implIter = $true }
                        if (Test-PhpNameEqual $ancIfNode.Name 'IteratorAggregate') { $implIterAgg = $true }
                    }
                }
                $curIterAnc = $ancDefIter.Parent
            }
            foreach ($ownIf in @($node.Interfaces)) {
                foreach ($ownIfNode in (Get-PhpInterfaceChain $ownIf)) {
                    if (Test-PhpNameEqual $ownIfNode.Name 'Iterator') { $implIter = $true }
                    if (Test-PhpNameEqual $ownIfNode.Name 'IteratorAggregate') { $implIterAgg = $true }
                }
            }
            if ($implIter -and $implIterAgg) {
                Throw-PhpStrictCompileError ('Class ' + (Format-PhpClassDisplayName $node.Name) + ' cannot implement both Iterator and IteratorAggregate at the same time') $clsErrLine
            }
            foreach ($tu in @($node.TraitUses)) {
                foreach ($tn in @($tu.Names)) {
                    if (-not $state.Traits.ContainsKey($tn) -and -not $state.Classes.ContainsKey($tn) -and -not $state.Interfaces.ContainsKey($tn)) {
                        [void](Invoke-PhpAutoload $tn)
                    }
                    if ($state.Classes.ContainsKey($tn) -or $state.Interfaces.ContainsKey($tn)) {
                        Throw-PhpError 'Error' ((Format-PhpClassDisplayName $node.Name) + ' cannot use ' + (Format-PhpClassDisplayName $tn) + ' - it is not a trait') "ALL PHP: Undefined trait '$tn'"
                    }
                    if (-not $state.Traits.ContainsKey($tn)) {
                        Throw-PhpError 'Error' ('Trait "' + $tn + '" not found') "ALL PHP: Undefined trait '$tn'"
                    }
                }
            }
            Invoke-PhpDirectTraitUseDeprecations $node $clsErrLine
            $prevRegClassInReg = if ($state.ContainsKey('RegisteringClass')) { $state['RegisteringClass'] } else { $null }
            $prevDeferredInhDeps = if ($state.ContainsKey('DeferredInheritanceDeprecations')) { $state['DeferredInheritanceDeprecations'] } else { $null }
            $deferredInhDeps = [System.Collections.Generic.List[object]]::new()
            $state['RegisteringClass'] = $node
            $state['DeferredInheritanceDeprecations'] = $deferredInhDeps
            if (-not $inHoistNow) {
                $state['DeferVarianceChecks'] = $true
                $state['CurrentClassDeferredObligations'] = $curDefObs
            }
            try {
            $methods=[System.Collections.Generic.Dictionary[string,object]]::new(
                [AllPhp.ValidTextSymbols.Comparers]::Ascii)
            foreach ($method in $node.Methods) {
                $mErrLine = if ($method.PSObject.Properties['DefinitionLine'] -and $null -ne $method.DefinitionLine) { [long]$method.DefinitionLine } else { $clsErrLine }
                if ($methods.ContainsKey($method.Name)) {
                    Throw-PhpStrictCompileError ('Cannot redeclare ' + (Format-PhpClassDisplayName $node.Name) + '::' + $method.Name + '()') $mErrLine "ALL PHP: Duplicate method '$($method.Name)'"
                }
                if ($null -ne $node.Parent) {
                    $parentMethod=$null
                    try { $parentMethod=Find-PhpMethod $node.Parent $method.Name }
                    catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        if ($_.Exception.Message -notlike 'ALL PHP: Undefined method*') { throw }
                    }
                    if ($null -ne $parentMethod) {
                        if ($parentMethod.Final) {
                            Throw-PhpStrictCompileError ('Cannot override final method ' + (Format-PhpClassDisplayName $parentMethod.Owner) + '::' + $parentMethod.Name + '()') $mErrLine "ALL PHP: Cannot override final method '$($method.Name)'"
                        }
                        if (-not $state.ParsingInternalPrelude -and $parentMethod.Visibility -ne 'private' -and
                            ($method.Name -ine '__construct' -or $parentMethod.Abstract)) {
                            Assert-PhpMethodSignature $method $parentMethod $method.Name $node.Name
                        }
                    }
                }
                $methods[$method.Name]=$method
            }
            $effectiveProperties=[System.Collections.Generic.List[object]]::new()
            $declaredNames=[System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            foreach ($prop in $node.Properties) {
                $propDefLine = if ($prop.PSObject.Properties['DefinitionLine'] -and $null -ne $prop.DefinitionLine) { [long]$prop.DefinitionLine } else { [long]$state.Line }
                if (-not $declaredNames.Add($prop.Name)) {
                    Throw-PhpStrictCompileError ('Cannot redeclare ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name) $propDefLine "ALL PHP: Duplicate property '$($prop.Name)'"
                }
                if ($null -ne $node.Parent) {
                    $parentProp = Find-PhpProperty $node.Parent $prop.Name ([bool]$prop.Static)
                    $parentOppProp = Find-PhpProperty $node.Parent $prop.Name (-not [bool]$prop.Static)
                    if ($null -ne $parentOppProp -and $parentOppProp.Visibility -ne 'private') {
                        if ([bool]$parentOppProp.Static) {
                            Throw-PhpStrictCompileError ('Cannot redeclare static ' + (Format-PhpClassDisplayName $parentOppProp.Owner) + '::$' + $prop.Name + ' as non static ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name) $clsErrLine
                        } else {
                            Throw-PhpStrictCompileError ('Cannot redeclare non static ' + (Format-PhpClassDisplayName $parentOppProp.Owner) + '::$' + $prop.Name + ' as static ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name) $clsErrLine
                        }
                    }
                    if ($null -ne $parentProp -and $parentProp.Visibility -ne 'private') {
                        if ($parentProp.PSObject.Properties['Final'] -and [bool]$parentProp.Final) {
                            Throw-PhpStrictCompileError ('Cannot override final property ' + (Format-PhpClassDisplayName $parentProp.Owner) + '::$' + $prop.Name) $clsErrLine
                        }
                        if ($null -ne $prop.GetHook -and $parentProp.PSObject.Properties['GetHook'] -and $null -ne $parentProp.GetHook -and
                            $parentProp.GetHook.PSObject.Properties['Final'] -and [bool]$parentProp.GetHook.Final) {
                            $fhOwnerG = if ($parentProp.GetHook.PSObject.Properties['HookOwner'] -and -not [string]::IsNullOrEmpty([string]$parentProp.GetHook.HookOwner)) { [string]$parentProp.GetHook.HookOwner } else { [string]$parentProp.Owner }
                            Throw-PhpStrictCompileError ('Cannot override final property hook ' + (Format-PhpClassDisplayName $fhOwnerG) + '::$' + $prop.Name + '::get()') $clsErrLine
                        }
                        if ($null -ne $prop.SetHook -and $parentProp.PSObject.Properties['SetHook'] -and $null -ne $parentProp.SetHook -and
                            $parentProp.SetHook.PSObject.Properties['Final'] -and [bool]$parentProp.SetHook.Final) {
                            $fhOwnerS = if ($parentProp.SetHook.PSObject.Properties['HookOwner'] -and -not [string]::IsNullOrEmpty([string]$parentProp.SetHook.HookOwner)) { [string]$parentProp.SetHook.HookOwner } else { [string]$parentProp.Owner }
                            Throw-PhpStrictCompileError ('Cannot override final property hook ' + (Format-PhpClassDisplayName $fhOwnerS) + '::$' + $prop.Name + '::set()') $clsErrLine
                        }
                        if ($parentProp.Visibility -ceq 'public' -and $prop.Visibility -cne 'public') {
                            Throw-PhpStrictCompileError ('Access level to ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name + ' must be public (as in class ' + (Format-PhpClassDisplayName $parentProp.Owner) + ')') $clsErrLine
                        }
                        if ($parentProp.Visibility -ceq 'protected' -and $prop.Visibility -ceq 'private') {
                            Throw-PhpStrictCompileError ('Access level to ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name + ' must be protected (as in class ' + (Format-PhpClassDisplayName $parentProp.Owner) + ') or weaker') $clsErrLine
                        }
                        $pHasSet = (-not ($parentProp.PSObject.Properties['GetHook'] -and $null -ne $parentProp.GetHook -and ($null -eq $parentProp.SetHook) -and -not [bool]$parentProp.HookBacked))
                        if ($pHasSet) {
                            $pSetVis = if ($parentProp.PSObject.Properties['SetVisibility']) { [string]$parentProp.SetVisibility } else { '' }
                            $cSetVis = if ($prop.PSObject.Properties['SetVisibility']) { [string]$prop.SetVisibility } else { '' }
                            if ($pSetVis -ceq 'private') {
                                Throw-PhpStrictCompileError ('Cannot override final property ' + $parentProp.Owner + '::$' + $prop.Name) $clsErrLine
                            }
                            if ([string]::IsNullOrEmpty($pSetVis) -and $parentProp.Visibility -ceq 'public' -and $cSetVis -in @('protected','private')) {
                                Throw-PhpStrictCompileError ('Set access level of ' + $node.Name + '::$' + $prop.Name + ' must be omitted (as in class ' + $parentProp.Owner + ')') $clsErrLine
                            }
                            $effectiveCSetVis = if (-not [string]::IsNullOrEmpty($cSetVis)) { $cSetVis } else { [string]$prop.Visibility }
                            if ($pSetVis -ceq 'protected' -and $effectiveCSetVis -ceq 'private') {
                                Throw-PhpStrictCompileError ('Set access level of ' + $node.Name + '::$' + $prop.Name + ' must be protected(set) (as in class ' + $parentProp.Owner + ') or weaker') $clsErrLine
                            }
                            if ($pSetVis -ceq 'public' -and ($effectiveCSetVis -ceq 'protected' -or $effectiveCSetVis -ceq 'private')) {
                                Throw-PhpStrictCompileError ('Set access level of ' + $node.Name + '::$' + $prop.Name + ' must be public(set) (as in class ' + $parentProp.Owner + ') or weaker') $clsErrLine
                            }
                        }
                        $pReadonly = ([bool]$parentProp.Readonly)
                        $cReadonly = ([bool]$prop.Readonly -or [bool]$node.Readonly)
                        $pIsVirtualHooked = (($null -ne $parentProp.GetHook -or $null -ne $parentProp.SetHook) -and -not [bool]$parentProp.HookBacked)
                        if (-not $pIsVirtualHooked) {
                            if ($pReadonly -and -not $cReadonly) {
                                Throw-PhpStrictCompileError ('Cannot redeclare readonly property ' + (Format-PhpClassDisplayName $parentProp.Owner) + '::$' + $prop.Name + ' as non-readonly ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name) $clsErrLine
                            }
                            if (-not $pReadonly -and $cReadonly) {
                                Throw-PhpStrictCompileError ('Cannot redeclare non-readonly property ' + (Format-PhpClassDisplayName $parentProp.Owner) + '::$' + $prop.Name + ' as readonly ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name) $clsErrLine
                            }
                        }
                        $pTypeStr = [string]$parentProp.TypeName
                        $cTypeStr = [string]$prop.TypeName
                        $pCanRead = Test-PhpPropCanRead $parentProp
                        $pCanWrite = Test-PhpPropCanWrite $parentProp
                        $pSetTypeStr = Get-PhpPropEffectiveSetType $parentProp
                        $cSetTypeStr = Get-PhpPropEffectiveSetType $prop
                        $pDispOwner = Format-PhpClassDisplayName ([string]$parentProp.Owner)
                        $cDispOwner = Format-PhpClassDisplayName $node.Name
                        if ($pCanRead -and $pCanWrite) {
                            if (-not [string]::IsNullOrEmpty($pTypeStr)) {
                                if ([string]::IsNullOrEmpty($cTypeStr) -or -not (Test-PhpPropertyTypesInvariant $cTypeStr $pTypeStr $node.Name ([string]$parentProp.Owner))) {
                                    if ($state.ContainsKey('InTypeHoist') -and [bool]$state['InTypeHoist']) {
                                        $deferMissingPropType = $false
                                        foreach ($specChk in @($pTypeStr, $cTypeStr)) {
                                            foreach ($tAtm in ($specChk -split '[\?\s\|&\(\)]+')) {
                                                $taClean = $tAtm.Trim().TrimStart('\')
                                                if ([string]::IsNullOrEmpty($taClean)) { continue }
                                                $taLow = ConvertTo-PhpAsciiLower $taClean
                                                if ($taLow -in @('int','float','string','bool','true','false','null','array','object','callable','iterable','mixed','void','never','self','parent','static')) { continue }
                                                if (-not (Test-PhpNameEqual $taClean $node.Name) -and -not (Test-PhpNameEqual $taClean ([string]$parentProp.Owner)) -and -not $state.Classes.ContainsKey($taClean) -and -not $state.Interfaces.ContainsKey($taClean) -and -not $state.ClassAliases.ContainsKey($taClean)) {
                                                    $deferMissingPropType = $true; break
                                                }
                                            }
                                            if ($deferMissingPropType) { break }
                                        }
                                        if ($deferMissingPropType) { throw 'ALL PHP: Defer property type check for autoload' }
                                    }
                                    Throw-PhpStrictCompileError ('Type of ' + $cDispOwner + '::$' + $prop.Name + ' must be ' + (Get-PhpDeclaredTypeDisplay $pTypeStr) + ' (as in class ' + $pDispOwner + ')') $clsErrLine
                                }
                            } elseif (-not [string]::IsNullOrEmpty($cTypeStr)) {
                                Throw-PhpStrictCompileError ('Type of ' + $cDispOwner + '::$' + $prop.Name + ' must be omitted to match the parent definition in class ' + $pDispOwner) $clsErrLine
                            }
                            if (-not [string]::IsNullOrEmpty($pSetTypeStr) -and -not (Test-PhpTypeIsSubtype $pSetTypeStr $cSetTypeStr ([string]$parentProp.Owner) $node.Name $node.Name)) {
                                if ($null -ne $prop.SetHook) {
                                    $pSetDisp = if ([string]::IsNullOrEmpty($pSetTypeStr)) { 'mixed' } else { Get-PhpDeclaredTypeDisplay $pSetTypeStr }
                                    $cSetDisp = if ([string]::IsNullOrEmpty($cSetTypeStr)) { 'mixed' } else { Get-PhpDeclaredTypeDisplay $cSetTypeStr }
                                    Throw-PhpStrictCompileError ('Declaration of ' + $cDispOwner + '::$' + $prop.Name + '::set(' + $cSetDisp + ' $' + (Get-PhpPropEffectiveSetParamName $prop) + '): void must be compatible with ' + $pDispOwner + '::$' + $prop.Name + '::set(' + $pSetDisp + ' $' + (Get-PhpPropEffectiveSetParamName $parentProp) + '): void') $clsErrLine
                                } else {
                                    Throw-PhpStrictCompileError ('Set type of ' + $cDispOwner + '::$' + $prop.Name + ' must be supertype of ' + (Get-PhpDeclaredTypeDisplay $pSetTypeStr) + ' (as in class ' + $pDispOwner + ')') $clsErrLine
                                }
                            }
                        } elseif ($pCanRead -and -not $pCanWrite) {
                            if (-not [string]::IsNullOrEmpty($pTypeStr)) {
                                if ([string]::IsNullOrEmpty($cTypeStr) -or -not (Test-PhpTypeIsSubtype $cTypeStr $pTypeStr $node.Name ([string]$parentProp.Owner) $node.Name)) {
                                    $cGetDisp = if ([string]::IsNullOrEmpty($cTypeStr)) { 'mixed' } else { Get-PhpDeclaredTypeDisplay $cTypeStr }
                                    $pGetDisp = Get-PhpDeclaredTypeDisplay $pTypeStr
                                    Throw-PhpStrictCompileError ('Declaration of ' + $cDispOwner + '::$' + $prop.Name + '::get(): ' + $cGetDisp + ' must be compatible with ' + $pDispOwner + '::$' + $prop.Name + '::get(): ' + $pGetDisp) $clsErrLine
                                }
                            }
                        } elseif ($pCanWrite -and -not $pCanRead) {
                            if (-not [string]::IsNullOrEmpty($cSetTypeStr) -and -not (Test-PhpTypeIsSubtype $pSetTypeStr $cSetTypeStr ([string]$parentProp.Owner) $node.Name $node.Name)) {
                                $pSetDisp = if ([string]::IsNullOrEmpty($pSetTypeStr)) { 'mixed' } else { Get-PhpDeclaredTypeDisplay $pSetTypeStr }
                                $cSetDisp = Get-PhpDeclaredTypeDisplay $cSetTypeStr
                                if ($null -ne $prop.SetHook -or ($null -ne $parentProp.SetHook)) {
                                    Throw-PhpStrictCompileError ('Declaration of ' + $cDispOwner + '::$' + $prop.Name + '::set(' + $cSetDisp + ' $' + (Get-PhpPropEffectiveSetParamName $prop) + '): void must be compatible with ' + $pDispOwner + '::$' + $prop.Name + '::set(' + $pSetDisp + ' $' + (Get-PhpPropEffectiveSetParamName $parentProp) + '): void') $clsErrLine
                                } else {
                                    Throw-PhpStrictCompileError ('Set type of ' + $cDispOwner + '::$' + $prop.Name + ' must be supertype of ' + $pSetDisp + ' (as in class ' + $pDispOwner + ')') $clsErrLine
                                }
                            }
                        }
                        $pIsPlainOrBacked = (($null -eq $parentProp.GetHook -and $null -eq $parentProp.SetHook) -or [bool]$parentProp.HookBacked)
                        if ($pIsPlainOrBacked -and -not [bool]$prop.HookBacked) {
                            $prop.HookBacked = $true
                        }
                        $cHasOwnHooks = ($prop.PSObject.Properties['HasHooks'] -and [bool]$prop.HasHooks) -or ($null -ne $prop.GetHook -or $null -ne $prop.SetHook)
                        $pCanInhGet = ($null -eq $prop.GetHook -and $parentProp.PSObject.Properties['GetHook'] -and $null -ne $parentProp.GetHook -and ($cHasOwnHooks -or -not ($parentProp.GetHook.PSObject.Properties['Abstract'] -and [bool]$parentProp.GetHook.Abstract)))
                        $pCanInhSet = ($null -eq $prop.SetHook -and $parentProp.PSObject.Properties['SetHook'] -and $null -ne $parentProp.SetHook -and ($cHasOwnHooks -or -not ($parentProp.SetHook.PSObject.Properties['Abstract'] -and [bool]$parentProp.SetHook.Abstract)))
                        $needHookInherit = ($pCanInhGet -or $pCanInhSet)
                        if ($needHookInherit) {
                            $inhGetHook = if ($null -ne $prop.GetHook) { $prop.GetHook } elseif ($pCanInhGet) { $parentProp.GetHook } else { $null }
                            $inhSetHook = if ($null -ne $prop.SetHook) { $prop.SetHook } elseif ($pCanInhSet) { $parentProp.SetHook } else { $null }
                            $inhBacked = ([bool]$prop.HookBacked -or $pIsPlainOrBacked -or $null -ne $prop.Default -or ($null -eq $inhGetHook -and $null -eq $inhSetHook))
                            $inhAbs = (($null -ne $inhGetHook -and $inhGetHook.PSObject.Properties['Abstract'] -and [bool]$inhGetHook.Abstract) -or ($null -ne $inhSetHook -and $inhSetHook.PSObject.Properties['Abstract'] -and [bool]$inhSetHook.Abstract))
                            $prop = [pscustomobject]@{
                                Name=$prop.Name; Default=$prop.Default
                                Visibility=$prop.Visibility
                                SetVisibility=$(if($prop.PSObject.Properties['SetVisibility']){[string]$prop.SetVisibility}else{''})
                                Static=$prop.Static; Owner=$prop.Owner; TypeName=$prop.TypeName
                                Readonly=$prop.Readonly; Abstract=$inhAbs; Final=$(if($prop.PSObject.Properties['Final']){[bool]$prop.Final}else{$false})
                                GetHook=$inhGetHook; SetHook=$inhSetHook; HookBacked=$inhBacked; HasHooks=($null -ne $inhGetHook -or $null -ne $inhSetHook)
                                Attributes=$(if($prop.PSObject.Properties['Attributes']){$prop.Attributes}else{@()})
                                Promoted=$(if($prop.PSObject.Properties['Promoted']){[bool]$prop.Promoted}else{$false})
                                DefinitionLine=$propDefLine
                            }
                        }
                    }
                }
                [void]$effectiveProperties.Add($prop)
            }
            $traitMethods=[System.Collections.Generic.HashSet[string]]::new(
                [AllPhp.ValidTextSymbols.Comparers]::Ascii)
            $composition=Get-PhpTraitComposition $node
            foreach ($method in $composition.Methods) {
                if ($methods.ContainsKey($method.Name)) {
                    if ($traitMethods.Contains($method.Name)) {
                        throw "ALL PHP: Conflicting trait method '$($method.Name)'"
                    }
                    continue
                }
                if (-not $traitMethods.Add($method.Name)) {
                    throw "ALL PHP: Conflicting trait method '$($method.Name)'"
                }
                $imported=[pscustomobject]@{
                    Kind='functiondef'; Name=$method.Name
                    OrigMethodName=$(if($method.PSObject.Properties['OrigMethodName'] -and -not [string]::IsNullOrEmpty([string]$method.OrigMethodName)){[string]$method.OrigMethodName}else{[string]$method.Name})
                    Params=$method.Params; Body=$method.Body; Expr=$method.Expr
                    Visibility=$method.Visibility; Static=$method.Static
                    Owner=$node.Name
                    TraitOwner=$(if($method.PSObject.Properties['TraitOwner']){[string]$method.TraitOwner}else{''})
                    Abstract=$method.Abstract; Final=$method.Final
                    ReturnByRef=$method.ReturnByRef; ReturnType=$method.ReturnType
                    StrictSourceUnit=(Get-PhpDefinitionUnit $method); DefinitionLine=$method.DefinitionLine
                    EndLine=$(if($method.PSObject.Properties['EndLine']){$method.EndLine}else{$method.DefinitionLine})
                    SourcePath=$(if($method.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$method.SourcePath)){[string]$method.SourcePath}else{[string]$state.ScriptName})
                    Attributes=$(if($method.PSObject.Properties['Attributes']){$method.Attributes}else{@()})
                    IsGenerator=$(if($method.PSObject.Properties['IsGenerator']){$method.IsGenerator}else{$false})
                }
                if ($null -ne $node.Parent) {
                    $inherited=$null
                    try { $inherited=Find-PhpMethod $node.Parent $method.Name }
                    catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        if ($_.Exception.Message -notlike 'ALL PHP: Undefined method*') { throw }
                    }
                    if ($null -ne $inherited) {
                        if ($inherited.Final) {
                            $finLine = if ($imported.DefinitionLine) { [long]$imported.DefinitionLine } else { $clsErrLine }
                            Throw-PhpStrictCompileError ('Cannot override final method ' + (Format-PhpClassDisplayName $inherited.Owner) + '::' + $inherited.Name + '()') $finLine 'ALL PHP: Cannot override final method via trait'
                        }
                        if ($imported.Abstract -and -not $inherited.Abstract) {
                            continue
                        }
                        if ($inherited.Visibility -ne 'private' -and
                            ($method.Name -ine '__construct' -or $inherited.Abstract)) {
                            Assert-PhpMethodSignature $imported $inherited $method.Name
                        }
                    }
                }
                $methods[$method.Name]=$imported
            }
            foreach ($prop in $composition.Properties) {
                $existingConf = $null
                foreach ($existing in $effectiveProperties) {
                    if ((Test-PhpRawNameEqual $existing.Name $prop.Name)) { $existingConf = $existing; break }
                }
                if ($null -ne $existingConf) {
                    $tSrc = if ($prop.PSObject.Properties['TraitSourceName'] -and -not [string]::IsNullOrEmpty([string]$prop.TraitSourceName)) { [string]$prop.TraitSourceName } else { [string]$prop.Owner }
                    $exHasHooks = ($existingConf.PSObject.Properties['GetHook'] -and $null -ne $existingConf.GetHook) -or ($existingConf.PSObject.Properties['SetHook'] -and $null -ne $existingConf.SetHook)
                    $trHasHooks = ($prop.PSObject.Properties['GetHook'] -and $null -ne $prop.GetHook) -or ($prop.PSObject.Properties['SetHook'] -and $null -ne $prop.SetHook)
                    if ($exHasHooks -or $trHasHooks) {
                        Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + ' and ' + (Format-PhpClassDisplayName $tSrc) + ' define the same hooked property ($' + $prop.Name + ') in the composition of ' + (Format-PhpClassDisplayName $node.Name) + '. Conflict resolution between hooked properties is currently not supported. Class was composed') $clsErrLine
                    }
                    $eSetVis = if ($existingConf.PSObject.Properties['SetVisibility']) { [string]$existingConf.SetVisibility } else { '' }
                    $tSetVis = if ($prop.PSObject.Properties['SetVisibility']) { [string]$prop.SetVisibility } else { '' }
                    $sameVis = ($existingConf.Visibility -ceq $prop.Visibility -and $eSetVis -ceq $tSetVis -and [bool]$existingConf.Static -eq [bool]$prop.Static -and [bool]$existingConf.Readonly -eq [bool]$prop.Readonly)
                    $sameType = Test-PhpPropertyTypesInvariant ([string]$existingConf.TypeName) ([string]$prop.TypeName) ([string]$node.Name) ([string]$node.Name)
                    $sameDef = $false
                    if ($sameVis -and $sameType) {
                        $sameDef = Test-PhpTraitDefaultExpressionsCompatible $existingConf.Default ([string]$node.Name) $prop.Default $tSrc
                    }
                    if ($sameVis -and $sameType -and $sameDef) {
                        continue
                    }
                    Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + ' and ' + (Format-PhpClassDisplayName $tSrc) + ' define the same property ($' + $prop.Name + ') in the composition of ' + (Format-PhpClassDisplayName $node.Name) + '. However, the definition differs and is considered incompatible. Class was composed') $clsErrLine "ALL PHP: Conflicting trait property '$($prop.Name)'"
                }
                $tSrcName = if ($prop.PSObject.Properties['TraitSourceName'] -and -not [string]::IsNullOrEmpty([string]$prop.TraitSourceName)) { [string]$prop.TraitSourceName } else { [string]$prop.Owner }
                if ([bool]$node.Readonly -and -not [bool]$prop.Readonly) {
                    Throw-PhpStrictCompileError ('Readonly class ' + (Format-PhpClassDisplayName $node.Name) + ' cannot use trait with a non-readonly property ' + (Format-PhpClassDisplayName $tSrcName) + '::$' + $prop.Name) $clsErrLine
                }
                $trGetHook = if ($prop.PSObject.Properties['GetHook'] -and $null -ne $prop.GetHook) {
                    [pscustomobject]@{
                        Body=$prop.GetHook.Body; Expr=$prop.GetHook.Expr; Arrow=$prop.GetHook.Arrow; Params=$prop.GetHook.Params
                        DefinitionLine=$prop.GetHook.DefinitionLine; ReturnByRef=$prop.GetHook.ReturnByRef
                        Final=$(if($prop.GetHook.PSObject.Properties['Final']){[bool]$prop.GetHook.Final}else{$false})
                        Abstract=$(if($prop.GetHook.PSObject.Properties['Abstract']){[bool]$prop.GetHook.Abstract}else{$false})
                        Attributes=$(if($prop.GetHook.PSObject.Properties['Attributes']){$prop.GetHook.Attributes}else{@()})
                        HookOwner=$node.Name
                        TraitOwner=$(if($prop.GetHook.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$prop.GetHook.TraitOwner)){[string]$prop.GetHook.TraitOwner}else{$tSrcName})
                        IsGenerator=$(if($prop.GetHook.PSObject.Properties['IsGenerator']){[bool]$prop.GetHook.IsGenerator}else{$false})
                    }
                } else { $null }
                $trSetHook = if ($prop.PSObject.Properties['SetHook'] -and $null -ne $prop.SetHook) {
                    [pscustomobject]@{
                        Body=$prop.SetHook.Body; Expr=$prop.SetHook.Expr; Arrow=$prop.SetHook.Arrow; Params=$prop.SetHook.Params
                        DefinitionLine=$prop.SetHook.DefinitionLine; ReturnByRef=$prop.SetHook.ReturnByRef
                        Final=$(if($prop.SetHook.PSObject.Properties['Final']){[bool]$prop.SetHook.Final}else{$false})
                        Abstract=$(if($prop.SetHook.PSObject.Properties['Abstract']){[bool]$prop.SetHook.Abstract}else{$false})
                        Attributes=$(if($prop.SetHook.PSObject.Properties['Attributes']){$prop.SetHook.Attributes}else{@()})
                        HookOwner=$node.Name
                        TraitOwner=$(if($prop.SetHook.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$prop.SetHook.TraitOwner)){[string]$prop.SetHook.TraitOwner}else{$tSrcName})
                        IsGenerator=$(if($prop.SetHook.PSObject.Properties['IsGenerator']){[bool]$prop.SetHook.IsGenerator}else{$false})
                    }
                } else { $null }
                [void]$effectiveProperties.Add([pscustomobject]@{
                    Name=$prop.Name; Default=$prop.Default
                    Visibility=$prop.Visibility
                    SetVisibility=$(if($prop.PSObject.Properties['SetVisibility']){[string]$prop.SetVisibility}else{''})
                    Static=$prop.Static
                    Owner=$node.Name; TypeName=$prop.TypeName
                    Readonly=([bool]$prop.Readonly -or [bool]$node.Readonly)
                    Abstract=$(if($prop.PSObject.Properties['Abstract']){[bool]$prop.Abstract}else{$false})
                    Final=$(if($prop.PSObject.Properties['Final']){[bool]$prop.Final}else{$false})
                    GetHook=$trGetHook; SetHook=$trSetHook
                    HookBacked=$(if($prop.PSObject.Properties['HookBacked']){[bool]$prop.HookBacked}else{($null -ne $prop.Default)})
                    HasHooks=$(($null -ne $trGetHook) -or ($null -ne $trSetHook))
                    Attributes=$(if($prop.PSObject.Properties['Attributes']){$prop.Attributes}else{@()})
                    DefinitionLine=$(if($prop.PSObject.Properties['DefinitionLine']){$prop.DefinitionLine}else{$clsErrLine})
                })
            }
            $oldRegClassCtx = $state.ClassContext
            $state.ClassContext = $node.Name
            try {
            $isLazyCliProps = ($isCli -or $PhpDiagnostics -or $state.ParsingInternalPrelude -or ($state.ContainsKey('InTypeHoist') -and [bool]$state['InTypeHoist']))
            foreach ($prop in $effectiveProperties) {
                $pErrLine = if ($prop.PSObject.Properties['DefinitionLine'] -and $null -ne $prop.DefinitionLine) { [long]$prop.DefinitionLine } else { $clsErrLine }
                if ([string]$prop.Owner -ceq [string]$node.Name) {
                    Assert-PhpPropSetHookParamCompat $prop $node.Name $pErrLine
                }
                if ($node.Readonly -and $prop.Static) {
                    Throw-PhpStrictCompileError ('Static property ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name + ' cannot be readonly') $pErrLine 'ALL PHP: readonly static property is not allowed'
                }
                if ($node.Readonly -and [string]::IsNullOrEmpty([string]$prop.TypeName)) {
                    Throw-PhpStrictCompileError ('Readonly property ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name + ' must have type') $pErrLine 'ALL PHP: readonly property requires a type'
                }
                $hasGProp = ($prop.PSObject.Properties['GetHook'] -and $null -ne $prop.GetHook)
                $hasSProp = ($prop.PSObject.Properties['SetHook'] -and $null -ne $prop.SetHook)
                $hasAnyHookProp = ($hasGProp -or $hasSProp)
                $isVirtPropChk = ($hasAnyHookProp -and -not ($prop.PSObject.Properties['HookBacked'] -and [bool]$prop.HookBacked))
                if ($isVirtPropChk -and $null -ne $prop.Default) {
                    Throw-PhpStrictCompileError ('Cannot specify default value for virtual hooked property ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name) $pErrLine
                }
                if (($prop.PSObject.Properties['HookBacked'] -and [bool]$prop.HookBacked) -and $hasGProp -and ($prop.GetHook.PSObject.Properties['ReturnByRef'] -and [bool]$prop.GetHook.ReturnByRef) -and $hasSProp) {
                    Throw-PhpStrictCompileError ('Get hook of backed property ' + (Format-PhpClassDisplayName $node.Name) + '::' + $prop.Name + ' with set hook may not return by reference') $pErrLine
                }
                if (-not $state.ParsingInternalPrelude -and $prop.PSObject.Properties['Attributes'] -and (Test-PhpHasAttrName $prop.Attributes 'Override')) {
                    $hasParentProp = $false
                    if ($null -ne $node.Parent) {
                        $pOvPropOnly = Find-PhpProperty $node.Parent $prop.Name ([bool]$prop.Static)
                        if ($null -ne $pOvPropOnly -and $pOvPropOnly.Visibility -cne 'private') {
                            $hasParentProp = $true
                        }
                    }
                    if (-not $hasParentProp) {
                        $checkIfacesP = [System.Collections.Generic.List[string]]::new()
                        foreach ($ifn in @($node.Interfaces)) { [void]$checkIfacesP.Add([string]$ifn) }
                        if ($null -ne $node.Parent -and $state.Classes.ContainsKey($node.Parent)) {
                            foreach ($pCls in (Get-PhpClassChain $node.Parent)) {
                                foreach ($ifn in @($pCls.Interfaces)) { [void]$checkIfacesP.Add([string]$ifn) }
                            }
                        }
                        foreach ($ovIf in $checkIfacesP) {
                            foreach ($ovIfObj in (Get-PhpInterfaceChain $ovIf)) {
                                if ($ovIfObj.PSObject.Properties['Properties'] -and $null -ne $ovIfObj.Properties) {
                                    foreach ($ovIfP in $ovIfObj.Properties) {
                                        if (Test-PhpRawNameEqual $ovIfP.Name $prop.Name) { $hasParentProp = $true; break }
                                    }
                                }
                                if ($hasParentProp) { break }
                            }
                            if ($hasParentProp) { break }
                        }
                    }
                    if (-not $hasParentProp) {
                        $ovPLine = if ($prop.PSObject.Properties['DefinitionLine'] -and $null -ne $prop.DefinitionLine) { [long]$prop.DefinitionLine } else { $clsErrLine }
                        [void]$state.Classes.Remove($node.Name)
                        Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name + ' has #[\Override] attribute, but no matching parent property exists') $ovPLine
                    }
                }
                foreach ($hkOvSpec in @(@{Hk=$prop.GetHook; Kind='get'}, @{Hk=$prop.SetHook; Kind='set'})) {
                    $chkHk = $hkOvSpec.Hk
                    if ($null -eq $chkHk) { continue }
                    $hasOvAttr = $false
                    if ($chkHk.PSObject.Properties['Attributes'] -and $null -ne $chkHk.Attributes) {
                        foreach ($haOv in @($chkHk.Attributes)) {
                            if (Test-PhpNameEqual ([string]$haOv.Name).TrimStart([char]92) 'Override') { $hasOvAttr = $true; break }
                        }
                    }
                    if (-not $hasOvAttr) { continue }
                    $hasParentMatch = $false
                    if ($null -ne $node.Parent) {
                        $pOvProp = Find-PhpProperty $node.Parent $prop.Name ([bool]$prop.Static)
                        if ($null -ne $pOvProp -and $pOvProp.Visibility -cne 'private') {
                            $pOvHasH = ($pOvProp.PSObject.Properties['GetHook'] -and $null -ne $pOvProp.GetHook) -or ($pOvProp.PSObject.Properties['SetHook'] -and $null -ne $pOvProp.SetHook)
                            if ($hkOvSpec.Kind -ceq 'get') {
                                $hasParentMatch = (-not $pOvHasH) -or [bool]$pOvProp.HookBacked -or ($null -ne $pOvProp.GetHook)
                            } else {
                                $hasParentMatch = ((-not $pOvHasH -or [bool]$pOvProp.HookBacked) -and -not [bool]$pOvProp.Readonly) -or ($null -ne $pOvProp.SetHook)
                            }
                        }
                    }
                    if (-not $hasParentMatch -and $null -ne $node.Interfaces) {
                        foreach ($ovIf in $node.Interfaces) {
                            foreach ($ovIfObj in (Get-PhpInterfaceChain $ovIf)) {
                                if ($ovIfObj.PSObject.Properties['Properties'] -and $null -ne $ovIfObj.Properties) {
                                    foreach ($ovIfP in $ovIfObj.Properties) {
                                        if ((Test-PhpRawNameEqual $ovIfP.Name $prop.Name)) {
                                            if ($hkOvSpec.Kind -ceq 'get' -and $null -ne $ovIfP.GetHook) { $hasParentMatch = $true; break }
                                            if ($hkOvSpec.Kind -ceq 'set' -and $null -ne $ovIfP.SetHook) { $hasParentMatch = $true; break }
                                        }
                                    }
                                }
                                if ($hasParentMatch) { break }
                            }
                            if ($hasParentMatch) { break }
                        }
                    }
                    if (-not $hasParentMatch) {
                        $ovLine = if ($chkHk.PSObject.Properties['DefinitionLine'] -and $null -ne $chkHk.DefinitionLine) { [long]$chkHk.DefinitionLine } else { $pErrLine }
                        [void]$state.Classes.Remove($node.Name)
                        Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name + '::' + $hkOvSpec.Kind + '() has #[\Override] attribute, but no matching parent method exists') $ovLine
                    }
                }
                if (($node.Readonly -or $prop.Readonly) -and $null -ne $prop.Default) {
                    Throw-PhpStrictCompileError ('Readonly property ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $prop.Name + ' cannot have default value') $pErrLine 'ALL PHP: readonly property cannot have a default value'
                }
                if (-not $isLazyCliProps -and $null -ne $prop.Default) {
                    $oldRegProp = $state.CurrentPropertyName
                    $state.CurrentPropertyName = [string]$prop.Name
                    try {
                        $defaultValue=Invoke-PhpExpr $prop.Default
                        Assert-PhpPropertyDefault $defaultValue ([string]$prop.TypeName) $prop.Name
                    } finally {
                        $state.CurrentPropertyName = $oldRegProp
                    }
                }
            }
            if (-not $state.ParsingInternalPrelude) {
                $checkIfacesM = [System.Collections.Generic.List[string]]::new()
                foreach ($ifn in @($node.Interfaces)) { [void]$checkIfacesM.Add([string]$ifn) }
                if ($null -ne $node.Parent -and $state.Classes.ContainsKey($node.Parent)) {
                    foreach ($pCls in (Get-PhpClassChain $node.Parent)) {
                        foreach ($ifn in @($pCls.Interfaces)) { [void]$checkIfacesM.Add([string]$ifn) }
                    }
                }
                foreach ($ovM in $methods.Values) {
                    if (-not ($ovM.PSObject.Properties['Attributes'] -and (Test-PhpHasAttrName $ovM.Attributes 'Override'))) { continue }
                    $hasParentMethod = $false
                    $isCtorOv = (Test-PhpNameEqual ([string]$ovM.Name) '__construct')
                    if ($null -ne $node.Parent -and $state.Classes.ContainsKey($node.Parent)) {
                        foreach ($ancCls in (Get-PhpClassChain $node.Parent)) {
                            if ($ancCls.Methods.ContainsKey($ovM.Name)) {
                                $ancM = $ancCls.Methods[$ovM.Name]
                                if ($ancM.Visibility -cne 'private' -and (-not $isCtorOv -or [bool]$ancM.Abstract)) {
                                    $hasParentMethod = $true; break
                                }
                            }
                        }
                    }
                    if (-not $hasParentMethod) {
                        foreach ($ovIf in $checkIfacesM) {
                            foreach ($ovIfObj in (Get-PhpInterfaceChain $ovIf)) {
                                if ($ovIfObj.Methods.ContainsKey($ovM.Name)) { $hasParentMethod = $true; break }
                            }
                            if ($hasParentMethod) { break }
                        }
                    }
                    if (-not $hasParentMethod -and (-not [bool]$ovM.Abstract)) {
                        foreach ($cm in @($composition.Methods)) {
                            if ([bool]$cm.Abstract -and (Test-PhpNameEqual ([string]$cm.Name) ([string]$ovM.Name))) {
                                $hasParentMethod = $true; break
                            }
                        }
                    }
                    if (-not $hasParentMethod) {
                        $ovMLine = if ($ovM.PSObject.Properties['DefinitionLine'] -and $null -ne $ovM.DefinitionLine) { [long]$ovM.DefinitionLine } else { $clsErrLine }
                        [void]$state.Classes.Remove($node.Name)
                        Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + '::' + $ovM.Name + '() has #[\Override] attribute, but no matching parent method exists') $ovMLine
                    }
                }
            }
            $statics=[System.Collections.Generic.Dictionary[string,object]]::new(
                [System.StringComparer]::Ordinal)
            if (-not $isLazyCliProps) {
                foreach ($prop in $effectiveProperties) {
                    if ($prop.Static) {
                        if ($null -eq $prop.Default -and
                            -not [string]::IsNullOrEmpty([string]$prop.TypeName)) {
                            continue
                        }
                        $default=$null
                        if ($null -ne $prop.Default) {
                            $oldStProp = $state.CurrentPropertyName
                            $state.CurrentPropertyName = [string]$prop.Name
                            try { $default=Invoke-PhpExpr $prop.Default }
                            finally { $state.CurrentPropertyName = $oldStProp }
                        }
                        $statics[$prop.Name]=Copy-PhpValue (Convert-PhpTypedValue $default ([string]$prop.TypeName) ('property ' + $prop.Name) $true (New-PhpPropertyTypedContext $prop))
                    }
                }
            }
            $constants=[System.Collections.Generic.Dictionary[string,object]]::new(
                [System.StringComparer]::Ordinal)
            foreach ($const in $node.Constants) {
                $cErrLine = if ($const.PSObject.Properties['Line'] -and $null -ne $const.Line) { [long]$const.Line } else { $clsErrLine }
                if ($constants.ContainsKey($const.Name)) {
                    Throw-PhpStrictCompileError ('Cannot redefine class constant ' + (Format-PhpClassDisplayName $node.Name) + '::' + $const.Name) $cErrLine "ALL PHP: Duplicate constant '$($const.Name)'"
                }
                $cTypeOwn = if ($const.PSObject.Properties['TypeName']) { [string]$const.TypeName } else { '' }
                Assert-PhpLiteralClassConstantValue $node.Name $const.Name $cTypeOwn $const.Value $cErrLine
                if ($null -ne $node.Parent -and $state.Classes.ContainsKey($node.Parent)) {
                    foreach ($pCls in (Get-PhpClassChain $node.Parent)) {
                        if ($pCls.Constants.ContainsKey($const.Name)) {
                            $pConst = $pCls.Constants[$const.Name]
                            if ($pConst.Visibility -cne 'private') {
                                if ($pConst.PSObject.Properties['Final'] -and [bool]$pConst.Final) {
                                    Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + '::' + $const.Name + ' cannot override final constant ' + (Format-PhpClassDisplayName $pConst.Owner) + '::' + $const.Name) $clsErrLine
                                }
                                if ($pConst.Visibility -ceq 'public' -and $const.Visibility -cne 'public') {
                                    Throw-PhpStrictCompileError ('Access level to ' + (Format-PhpClassDisplayName $node.Name) + '::' + $const.Name + ' must be public (as in class ' + (Format-PhpClassDisplayName $pConst.Owner) + ')') $clsErrLine
                                }
                                if ($pConst.Visibility -ceq 'protected' -and $const.Visibility -ceq 'private') {
                                    Throw-PhpStrictCompileError ('Access level to ' + (Format-PhpClassDisplayName $node.Name) + '::' + $const.Name + ' must be protected (as in class ' + (Format-PhpClassDisplayName $pConst.Owner) + ') or weaker') $clsErrLine
                                }
                                Assert-PhpClassConstantInheritance $node.Name $const.Name $cTypeOwn $pConst ([string]$pCls.Name) $cErrLine
                            }
                            break
                        }
                    }
                }
                foreach ($ifN in $node.Interfaces) {
                    foreach ($ifObj in (Get-PhpInterfaceChain $ifN)) {
                        if ($ifObj.Constants.ContainsKey($const.Name)) {
                            $ifConst = $ifObj.Constants[$const.Name]
                            if ($ifConst.PSObject.Properties['Final'] -and [bool]$ifConst.Final) {
                                Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + '::' + $const.Name + ' cannot override final constant ' + (Format-PhpClassDisplayName $ifObj.Name) + '::' + $const.Name) $clsErrLine
                            }
                            if ($const.Visibility -cne 'public') {
                                Throw-PhpStrictCompileError ('Access level to ' + (Format-PhpClassDisplayName $node.Name) + '::' + $const.Name + ' must be public (as in interface ' + (Format-PhpClassDisplayName $ifObj.Name) + ')') $clsErrLine
                            }
                            Assert-PhpClassConstantInheritance $node.Name $const.Name $cTypeOwn $ifConst ([string]$ifObj.Name) $cErrLine
                        }
                    }
                }
                $cDocStr = if ($const.PSObject.Properties['DocComment']) { [string]$const.DocComment } else { '' }
                if ($state.ParsingInternalPrelude -or (-not $isCli -and -not $PhpDiagnostics)) {
                    $prevConstExpr = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
                    $state['InConstExpr'] = $true
                    try {
                        $cEvalVal = Invoke-PhpExpr $const.Value
                    } finally {
                        $state['InConstExpr'] = $prevConstExpr
                    }
                    $constants[$const.Name]=[pscustomobject]@{
                        Value=$cEvalVal; Visibility=$const.Visibility
                        Owner=$node.Name
                        Final=$(if ($const.PSObject.Properties['Final']) { [bool]$const.Final } else { $false })
                        TypeName=$(if ($const.PSObject.Properties['TypeName']) { [string]$const.TypeName } else { '' })
                        Attributes=$(if ($const.PSObject.Properties['Attributes']) { $const.Attributes } else { @() })
                        DocComment=$cDocStr
                    }
                } else {
                    $constants[$const.Name]=[pscustomobject]@{
                        Value=$null; Expr=$const.Value; Evaluated=$false; Evaluating=$false
                        Visibility=$const.Visibility; Owner=$node.Name
                        Final=$(if ($const.PSObject.Properties['Final']) { [bool]$const.Final } else { $false })
                        TypeName=$(if ($const.PSObject.Properties['TypeName']) { [string]$const.TypeName } else { '' })
                        Attributes=$(if ($const.PSObject.Properties['Attributes']) { $const.Attributes } else { @() })
                        Line=$(if ($const.PSObject.Properties['Line']) { $const.Line } else { $null })
                        DocComment=$cDocStr
                    }
                }
            }
            foreach ($tc in @($composition.Constants)) {
                $tcSrc = if ($tc.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$tc.TraitOwner)) { [string]$tc.TraitOwner } else { [string]$node.Name }
                $tcErrLine = if ($tc.PSObject.Properties['Line'] -and $null -ne $tc.Line) { [long]$tc.Line } else { $clsErrLine }
                $tcTypeOwn = if ($tc.PSObject.Properties['TypeName']) { [string]$tc.TypeName } else { '' }
                if ($constants.ContainsKey($tc.Name)) {
                    $ownConst = $constants[$tc.Name]
                    if (-not (Test-PhpTraitConstantsCompatible $ownConst ([string]$node.Name) $tc $tcSrc ([string]$node.Name))) {
                        Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + ' and ' + (Format-PhpClassDisplayName $tcSrc) + ' define the same constant (' + $tc.Name + ') in the composition of ' + (Format-PhpClassDisplayName $node.Name) + '. However, the definition differs and is considered incompatible. Class was composed') $clsErrLine
                    }
                    continue
                }
                Assert-PhpLiteralClassConstantValue $node.Name $tc.Name $tcTypeOwn $tc.Value $tcErrLine
                if ($null -ne $node.Parent -and $state.Classes.ContainsKey($node.Parent)) {
                    foreach ($pCls in (Get-PhpClassChain $node.Parent)) {
                        if ($pCls.Constants.ContainsKey($tc.Name)) {
                            $pConst = $pCls.Constants[$tc.Name]
                            if ($pConst.Visibility -cne 'private') {
                                if ($pConst.PSObject.Properties['Final'] -and [bool]$pConst.Final) {
                                    Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + '::' + $tc.Name + ' cannot override final constant ' + (Format-PhpClassDisplayName $pConst.Owner) + '::' + $tc.Name) $clsErrLine
                                }
                                if ($pConst.Visibility -ceq 'public' -and $tc.Visibility -cne 'public') {
                                    Throw-PhpStrictCompileError ('Access level to ' + (Format-PhpClassDisplayName $node.Name) + '::' + $tc.Name + ' must be public (as in class ' + (Format-PhpClassDisplayName $pConst.Owner) + ')') $clsErrLine
                                }
                                if ($pConst.Visibility -ceq 'protected' -and $tc.Visibility -ceq 'private') {
                                    Throw-PhpStrictCompileError ('Access level to ' + (Format-PhpClassDisplayName $node.Name) + '::' + $tc.Name + ' must be protected (as in class ' + (Format-PhpClassDisplayName $pConst.Owner) + ') or weaker') $clsErrLine
                                }
                                Assert-PhpClassConstantInheritance $node.Name $tc.Name $tcTypeOwn $pConst ([string]$pCls.Name) $tcErrLine
                            }
                            break
                        }
                    }
                }
                foreach ($ifN in $node.Interfaces) {
                    foreach ($ifObj in (Get-PhpInterfaceChain $ifN)) {
                        if ($ifObj.Constants.ContainsKey($tc.Name)) {
                            $ifConst = $ifObj.Constants[$tc.Name]
                            if ($ifConst.PSObject.Properties['Final'] -and [bool]$ifConst.Final) {
                                Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + '::' + $tc.Name + ' cannot override final constant ' + (Format-PhpClassDisplayName $ifObj.Name) + '::' + $tc.Name) $clsErrLine
                            }
                            if ($tc.Visibility -cne 'public') {
                                Throw-PhpStrictCompileError ('Access level to ' + (Format-PhpClassDisplayName $node.Name) + '::' + $tc.Name + ' must be public (as in interface ' + (Format-PhpClassDisplayName $ifObj.Name) + ')') $clsErrLine
                            }
                            Assert-PhpClassConstantInheritance $node.Name $tc.Name $tcTypeOwn $ifConst ([string]$ifObj.Name) $tcErrLine
                        }
                    }
                }
                $tcDocStr = if ($tc.PSObject.Properties['DocComment']) { [string]$tc.DocComment } else { '' }
                if ($state.ParsingInternalPrelude -or (-not $isCli -and -not $PhpDiagnostics)) {
                    $tcEvalVal = Evaluate-PhpTraitConstExpr $tc.Value $tcSrc
                    $constants[$tc.Name]=[pscustomobject]@{
                        Value=$tcEvalVal; Visibility=$tc.Visibility; Owner=$node.Name
                        Final=$(if($tc.PSObject.Properties['Final']){[bool]$tc.Final}else{$false})
                        TypeName=$(if($tc.PSObject.Properties['TypeName']){[string]$tc.TypeName}else{''})
                        Attributes=$(if($tc.PSObject.Properties['Attributes']){$tc.Attributes}else{@()})
                        DocComment=$tcDocStr; TraitOwner=$tcSrc
                    }
                } else {
                    $constants[$tc.Name]=[pscustomobject]@{
                        Value=$null; Expr=$tc.Value; Evaluated=$false; Evaluating=$false
                        Visibility=$tc.Visibility; Owner=$node.Name
                        Final=$(if($tc.PSObject.Properties['Final']){[bool]$tc.Final}else{$false})
                        TypeName=$(if($tc.PSObject.Properties['TypeName']){[string]$tc.TypeName}else{''})
                        Attributes=$(if($tc.PSObject.Properties['Attributes']){$tc.Attributes}else{@()})
                        Line=$(if($tc.PSObject.Properties['Line']){$tc.Line}else{$null})
                        DocComment=$tcDocStr; TraitOwner=$tcSrc
                    }
                }
            }
            if (-not $state.ParsingInternalPrelude -and $node.Interfaces.Count -gt 0) {
                $seenIfConsts = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::Ordinal)
                if ($null -ne $node.Parent -and $state.Classes.ContainsKey($node.Parent)) {
                    $pChainC = Get-PhpClassChain $node.Parent
                    foreach ($pClsC in $pChainC) {
                        foreach ($pKey in $pClsC.Constants.Keys) {
                            $pEntry = $pClsC.Constants[$pKey]
                            if ($pEntry.Visibility -ceq 'private') { continue }
                            if (-not $seenIfConsts.ContainsKey($pKey)) {
                                $pOwn = if ($pEntry.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$pEntry.Owner)) { [string]$pEntry.Owner } else { [string]$pClsC.Name }
                                $seenIfConsts[$pKey] = $pOwn
                            }
                        }
                    }
                    foreach ($pClsC in $pChainC) {
                        foreach ($pIfN in $pClsC.Interfaces) {
                            foreach ($pIfObj in (Get-PhpInterfaceChain $pIfN)) {
                                foreach ($cKey in $pIfObj.Constants.Keys) {
                                    if (-not $seenIfConsts.ContainsKey($cKey)) {
                                        $cEntry = $pIfObj.Constants[$cKey]
                                        $cOwner = if ($cEntry.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$cEntry.Owner)) { [string]$cEntry.Owner } else { [string]$pIfObj.Name }
                                        $seenIfConsts[$cKey] = $cOwner
                                    }
                                }
                            }
                        }
                    }
                }
                foreach ($ifN in $node.Interfaces) {
                    foreach ($ifObj in (Get-PhpInterfaceChain $ifN)) {
                        foreach ($cKey in $ifObj.Constants.Keys) {
                            if ($constants.ContainsKey($cKey)) { continue }
                            $cEntry = $ifObj.Constants[$cKey]
                            $cOwner = if ($cEntry.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$cEntry.Owner)) { [string]$cEntry.Owner } else { [string]$ifObj.Name }
                            if ($seenIfConsts.ContainsKey($cKey)) {
                                if (-not (Test-PhpNameEqual $seenIfConsts[$cKey] $cOwner)) {
                                    $parentAlreadyImpl = ($null -ne $node.Parent -and $state.Classes.ContainsKey($node.Parent) -and (Test-PhpImplements $node.Parent ([string]$ifObj.Name)))
                                    if (-not $parentAlreadyImpl) {
                                        Throw-PhpStrictCompileError ('Class ' + (Format-PhpClassDisplayName $node.Name) + ' inherits both ' + (Format-PhpClassDisplayName $seenIfConsts[$cKey]) + '::' + $cKey + ' and ' + (Format-PhpClassDisplayName $cOwner) + '::' + $cKey + ', which is ambiguous') $clsErrLine
                                    }
                                }
                            } else {
                                $seenIfConsts[$cKey] = $cOwner
                            }
                        }
                    }
                }
            }
            } finally {
                $state['DeferredInheritanceDeprecations'] = $prevDeferredInhDeps
                $state['RegisteringClass'] = $prevRegClassInReg
            }
            $state.Classes[$node.Name]=[pscustomobject]@{
                Name=$node.Name; Parent=$node.Parent; Methods=$methods
                Properties=$effectiveProperties.ToArray(); StaticValues=$statics
                Constants=$constants; Interfaces=$node.Interfaces
                Abstract=$node.Abstract; Final=$node.Final; Readonly=$node.Readonly
                StaticsNeedRuntimeInit=$isLazyCliProps
                TraitAliases=$composition.TraitAliases
                Traits=@($node.Traits)
                Attributes=$(if($node.PSObject.Properties['Attributes']){$node.Attributes}else{@()})
                SourcePath=([string]$state.ScriptName)
                Line=$clsErrLine
                DefinitionLine=$(if($node.PSObject.Properties['Line']){[long]$node.Line}else{[long]0})
                EndLine=$(if($node.PSObject.Properties['EndLine'] -and $null -ne $node.EndLine){[long]$node.EndLine}else{$clsErrLine})
                DocComment=$(if($node.PSObject.Properties['DocComment']){[string]$node.DocComment}else{''})
            }
            if (-not $state.ParsingInternalPrelude -and $composition.PSObject.Properties['AbstractRequirements'] -and $null -ne $composition.AbstractRequirements) {
                $ownMethodNameSet = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                foreach ($om in $node.Methods) { [void]$ownMethodNameSet.Add([string]$om.Name) }
                try {
                    foreach ($absReq in $composition.AbstractRequirements) {
                        $absImpl = $null
                        $absImplOwner = $node.Name
                        if ($methods.ContainsKey($absReq.Name)) {
                            $candM = $methods[$absReq.Name]
                            if (-not [bool]$candM.Abstract) { $absImpl = $candM }
                        }
                        if ($null -eq $absImpl -and $null -ne $node.Parent) {
                            $inhM = Find-OptionalPhpMethod $node.Parent $absReq.Name
                            if ($null -ne $inhM -and $inhM.Visibility -cne 'private') {
                                if (-not [bool]$inhM.Abstract -or -not $methods.ContainsKey($absReq.Name)) {
                                    $absImpl = $inhM
                                    $absImplOwner = [string]$inhM.Owner
                                }
                            }
                        }
                        if ($null -ne $absImpl) {
                            if (-not [bool]$absImpl.Abstract -or -not ($methods.ContainsKey($absReq.Name) -and [bool]$methods[$absReq.Name].Abstract)) {
                                Assert-PhpMethodSignature $absImpl $absReq $absReq.Name $absImplOwner $true $node.Name
                            }
                        } elseif ($absReq.Visibility -ceq 'private' -and [bool]$node.Abstract -and -not $ownMethodNameSet.Contains($absReq.Name)) {
                            Throw-PhpStrictCompileError ('Class ' + (Format-PhpClassDisplayName $node.Name) + ' must implement 1 abstract method (' + (Format-PhpClassDisplayName $node.Name) + '::' + $absReq.Name + ')') $clsErrLine
                        }
                    }
                } catch {
                    [void]$state.Classes.Remove($node.Name)
                    throw
                }
            }
            if (-not $state.ParsingInternalPrelude) {
                if (-not [bool]$node.Abstract -and $state.Interfaces.ContainsKey('Traversable') -and $node.Name -ine 'Generator' -and
                    -not (Test-PhpInstanceOf $node.Name 'SimpleXMLElement') -and
                    (Test-PhpImplements $node.Name 'Traversable') -and
                    -not (Test-PhpImplements $node.Name 'Iterator') -and
                    -not (Test-PhpImplements $node.Name 'IteratorAggregate')) {
                    [void]$state.Classes.Remove($node.Name)
                    Throw-PhpStrictCompileError ('Class ' + (Format-PhpClassDisplayName $node.Name) + ' must implement interface Traversable as part of either Iterator or IteratorAggregate') ([long]0)
                }
                if ($state.Interfaces.ContainsKey('DateTimeInterface') -and
                    (Test-PhpImplements $node.Name 'DateTimeInterface') -and
                    -not (Test-PhpInstanceOf $node.Name 'DateTime') -and
                    -not (Test-PhpInstanceOf $node.Name 'DateTimeImmutable')) {
                    [void]$state.Classes.Remove($node.Name)
                    Throw-PhpStrictCompileError "DateTimeInterface can't be implemented by user classes" $clsErrLine
                }
            }
            if (-not $state.ParsingInternalPrelude) {
                $missingAbstracts = [System.Collections.Generic.List[string]]::new()
                $missingAbstractSet = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                $legacyAbstractMsg = ''
                $absClsChain = Get-PhpClassChain $node.Name
                $state['DeferredInheritanceDeprecations'] = $deferredInhDeps
                if (-not $inHoistNow) {
                    $state['DeferVarianceChecks'] = $true
                    $state['CurrentClassDeferredObligations'] = $curDefObs
                }
                try {
                for ($aci = $absClsChain.Count - 1; $aci -ge 0; $aci--) {
                    $cls = $absClsChain[$aci]
                    foreach ($required in $cls.Methods.Values) {
                        if ($required.Abstract) {
                            $implementation=Find-OptionalPhpMethod $node.Name $required.Name
                            if ($null -eq $implementation -or $implementation.Abstract) {
                                if (-not $node.Abstract -and $missingAbstractSet.Add([string]$required.Name)) {
                                    [void]$missingAbstracts.Add((Format-PhpClassDisplayName $required.Owner) + '::' + $required.Name)
                                    if ($legacyAbstractMsg.Length -eq 0) { $legacyAbstractMsg = "ALL PHP: Concrete class has abstract method '$($required.Name)'" }
                                }
                            } else {
                                Assert-PhpMethodSignature $implementation $required $required.Name $node.Name
                            }
                        }
                    }
                    foreach ($ifaceName in $cls.Interfaces) {
                        foreach ($iface in (Get-PhpInterfaceChain $ifaceName)) {
                            foreach ($required in $iface.Methods.Values) {
                                $implementation=Find-OptionalPhpMethod $node.Name $required.Name
                                if ($null -eq $implementation -or $implementation.Abstract) {
                                    if (-not $node.Abstract -and $missingAbstractSet.Add([string]$required.Name)) {
                                        [void]$missingAbstracts.Add((Format-PhpClassDisplayName $iface.Name) + '::' + $required.Name)
                                        if ($legacyAbstractMsg.Length -eq 0) { $legacyAbstractMsg = "ALL PHP: Interface method not implemented '$($required.Name)'" }
                                    }
                                } else {
                                    Assert-PhpMethodSignature $implementation $required $required.Name $node.Name
                                }
                            }
                            if ($iface.PSObject.Properties['Properties'] -and $null -ne $iface.Properties) {
                                foreach ($reqProp in $iface.Properties) {
                                    $implProp = Find-PhpProperty $node.Name $reqProp.Name $false
                                    $reqIfaceDisp = Format-PhpClassDisplayName $iface.Name
                                    if ($null -ne $implProp -and $implProp.Visibility -cne 'public') {
                                        [void]$state.Classes.Remove($node.Name)
                                        Throw-PhpStrictCompileError ('Access level to ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $reqProp.Name + ' must be public (as in interface ' + $reqIfaceDisp + ')') $clsErrLine
                                    }
                                    $reqHasGet = ($reqProp.PSObject.Properties['GetHook'] -and $null -ne $reqProp.GetHook)
                                    $reqHasSet = ($reqProp.PSObject.Properties['SetHook'] -and $null -ne $reqProp.SetHook)
                                    if ($reqHasSet -and $null -ne $implProp -and [bool]$implProp.Readonly) {
                                        [void]$state.Classes.Remove($node.Name)
                                        Throw-PhpStrictCompileError ('Set access level of ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $reqProp.Name + ' must be omitted (as in class ' + $reqIfaceDisp + ')') $clsErrLine
                                    }
                                    if ($reqHasGet -and $null -ne $implProp -and $reqProp.GetHook.PSObject.Properties['ReturnByRef'] -and [bool]$reqProp.GetHook.ReturnByRef) {
                                        if ($null -ne $implProp.GetHook -and -not ($implProp.GetHook.PSObject.Properties['ReturnByRef'] -and [bool]$implProp.GetHook.ReturnByRef)) {
                                            [void]$state.Classes.Remove($node.Name)
                                            Throw-PhpStrictCompileError ('Declaration of ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $reqProp.Name + '::get() must be compatible with & ' + $reqIfaceDisp + '::$' + $reqProp.Name + '::get()') $clsErrLine
                                        }
                                    }
                                    if ($reqHasGet) {
                                        $implHasHooks = ($null -ne $implProp -and (($null -ne $implProp.GetHook) -or ($null -ne $implProp.SetHook)))
                                        $satGet = ($null -ne $implProp -and ((-not $implHasHooks) -or ($null -ne $implProp.GetHook -and -not ($implProp.GetHook.PSObject.Properties['Abstract'] -and [bool]$implProp.GetHook.Abstract)) -or ([bool]$implProp.HookBacked)))
                                        if (-not $satGet -and -not $node.Abstract -and $missingAbstractSet.Add('$' + $reqProp.Name + '::get')) {
                                            [void]$missingAbstracts.Add($reqIfaceDisp + '::$' + $reqProp.Name + '::get')
                                        } elseif ($null -ne $implProp -and -not [string]::IsNullOrEmpty([string]$reqProp.TypeName)) {
                                            $iGetType = [string]$implProp.TypeName
                                            $rGetType = [string]$reqProp.TypeName
                                            if ([string]::IsNullOrEmpty($iGetType) -or -not (Test-PhpTypeIsSubtype $iGetType $rGetType $node.Name $iface.Name $node.Name)) {
                                                [void]$state.Classes.Remove($node.Name)
                                                $iGetDisp = if ([string]::IsNullOrEmpty($iGetType)) { 'mixed' } else { Get-PhpDeclaredTypeDisplay $iGetType }
                                                Throw-PhpStrictCompileError ('Declaration of ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $reqProp.Name + '::get(): ' + $iGetDisp + ' must be compatible with ' + $reqIfaceDisp + '::$' + $reqProp.Name + '::get(): ' + (Get-PhpDeclaredTypeDisplay $rGetType)) $clsErrLine
                                            }
                                        }
                                    }
                                    if ($reqHasSet) {
                                        $implHasHooks = ($null -ne $implProp -and (($null -ne $implProp.GetHook) -or ($null -ne $implProp.SetHook)))
                                        $satSet = ($null -ne $implProp -and -not [bool]$implProp.Readonly -and ((-not $implHasHooks) -or ($null -ne $implProp.SetHook -and -not ($implProp.SetHook.PSObject.Properties['Abstract'] -and [bool]$implProp.SetHook.Abstract)) -or ([bool]$implProp.HookBacked)))
                                        if (-not $satSet -and -not $node.Abstract -and $missingAbstractSet.Add('$' + $reqProp.Name + '::set')) {
                                            [void]$missingAbstracts.Add($reqIfaceDisp + '::$' + $reqProp.Name + '::set')
                                        } elseif ($null -ne $implProp) {
                                            $rSetType = Get-PhpPropEffectiveSetType $reqProp
                                            $iSetType = Get-PhpPropEffectiveSetType $implProp
                                            if (-not [string]::IsNullOrEmpty($iSetType) -and -not (Test-PhpTypeIsSubtype $rSetType $iSetType $iface.Name $node.Name $node.Name)) {
                                                [void]$state.Classes.Remove($node.Name)
                                                $rSetDisp = if ([string]::IsNullOrEmpty($rSetType)) { 'mixed' } else { Get-PhpDeclaredTypeDisplay $rSetType }
                                                if ($null -eq $implProp.SetHook) {
                                                    Throw-PhpStrictCompileError ('Set type of ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $reqProp.Name + ' must be supertype of ' + $rSetDisp + ' (as in interface ' + $reqIfaceDisp + ')') $clsErrLine
                                                } else {
                                                    Throw-PhpStrictCompileError ('Declaration of ' + (Format-PhpClassDisplayName $node.Name) + '::$' + $reqProp.Name + '::set(' + (Get-PhpDeclaredTypeDisplay $iSetType) + ' $' + (Get-PhpPropEffectiveSetParamName $implProp) + '): void must be compatible with ' + $reqIfaceDisp + '::$' + $reqProp.Name + '::set(' + $rSetDisp + ' $' + (Get-PhpPropEffectiveSetParamName $reqProp) + '): void') $clsErrLine
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    foreach ($reqProp in $cls.Properties) {
                        if ($reqProp.Static) { continue }
                        $reqG = ($reqProp.PSObject.Properties['GetHook'] -and $null -ne $reqProp.GetHook -and $reqProp.GetHook.PSObject.Properties['Abstract'] -and [bool]$reqProp.GetHook.Abstract)
                        $reqS = ($reqProp.PSObject.Properties['SetHook'] -and $null -ne $reqProp.SetHook -and $reqProp.SetHook.PSObject.Properties['Abstract'] -and [bool]$reqProp.SetHook.Abstract)
                        if (-not ($reqG -or $reqS)) { continue }
                        $implProp = Find-PhpProperty $node.Name $reqProp.Name $false
                        $implHasHooks = ($null -ne $implProp -and (($null -ne $implProp.GetHook) -or ($null -ne $implProp.SetHook)))
                        if ($reqG) {
                            $satGet = ($null -ne $implProp -and ((-not $implHasHooks) -or ($null -ne $implProp.GetHook -and -not ($implProp.GetHook.PSObject.Properties['Abstract'] -and [bool]$implProp.GetHook.Abstract)) -or ([bool]$implProp.HookBacked)))
                            if (-not $satGet -and -not $node.Abstract -and $missingAbstractSet.Add('$' + $reqProp.Name + '::get')) {
                                $reqGOwner = if ($reqProp.GetHook.PSObject.Properties['HookOwner'] -and -not [string]::IsNullOrEmpty([string]$reqProp.GetHook.HookOwner)) { [string]$reqProp.GetHook.HookOwner } else { [string]$reqProp.Owner }
                                [void]$missingAbstracts.Add((Format-PhpClassDisplayName $reqGOwner) + '::$' + $reqProp.Name + '::get')
                            }
                        }
                        if ($reqS) {
                            $satSet = ($null -ne $implProp -and -not [bool]$implProp.Readonly -and ((-not $implHasHooks) -or ($null -ne $implProp.SetHook -and -not ($implProp.SetHook.PSObject.Properties['Abstract'] -and [bool]$implProp.SetHook.Abstract)) -or ([bool]$implProp.HookBacked)))
                            if (-not $satSet -and -not $node.Abstract -and $missingAbstractSet.Add('$' + $reqProp.Name + '::set')) {
                                $reqSOwner = if ($reqProp.SetHook.PSObject.Properties['HookOwner'] -and -not [string]::IsNullOrEmpty([string]$reqProp.SetHook.HookOwner)) { [string]$reqProp.SetHook.HookOwner } else { [string]$reqProp.Owner }
                                [void]$missingAbstracts.Add((Format-PhpClassDisplayName $reqSOwner) + '::$' + $reqProp.Name + '::set')
                            }
                        }
                    }
                }
                } finally {
                    $state['DeferredInheritanceDeprecations'] = $prevDeferredInhDeps
                }
                if (-not $node.Abstract -and $missingAbstracts.Count -gt 0) {
                    $dispClass = Format-PhpClassDisplayName $node.Name
                    $mCnt = $missingAbstracts.Count
                    $mWord = if ($mCnt -eq 1) { 'method' } else { 'methods' }
                    $mList = $missingAbstracts -join ', '
                    if ($node.Name -like '*@anonymous*') {
                        Throw-PhpStrictCompileError ('Class ' + $dispClass + ' must implement ' + $mCnt + ' abstract ' + $mWord + ' (' + $mList + ')') $clsErrLine $legacyAbstractMsg
                    }
                    Throw-PhpStrictCompileError ('Class ' + $dispClass + ' contains ' + $mCnt + ' abstract ' + $mWord + ' and must therefore be declared abstract or implement the remaining ' + $mWord + ' (' + $mList + ')') $clsErrLine $legacyAbstractMsg
                }
                if ($deferredInhDeps.Count -gt 0) {
                    $savedInhDepLine = $state.Line
                    try {
                        foreach ($inhDep in $deferredInhDeps) {
                            $state.Line = [long]$inhDep.Line
                            Write-PhpDiagnostic 8192 $inhDep.Message
                        }
                    } finally {
                        $state.Line = $savedInhDepLine
                    }
                }
            }
            if (-not $state.ParsingInternalPrelude -and -not $node.Abstract -and $state.Interfaces.ContainsKey('Serializable') -and
                (Test-PhpImplements $node.Name 'Serializable') -and $null -eq (Find-OptionalPhpMethod $node.Name '__serialize')) {
                $savedDepLine = $state.Line
                $state.Line = $clsErrLine
                try {
                    Write-PhpDiagnostic 8192 ((Format-PhpClassDisplayName $node.Name) + ' implements the Serializable interface, which is deprecated. Implement __serialize() and __unserialize() instead (or in addition, if support for old PHP versions is necessary)')
                } finally {
                    $state.Line = $savedDepLine
                }
            }
            } finally {
                $state.ClassContext = $oldRegClassCtx
            }
            [void]$state.UnlinkedClasses.Remove($node.Name)
            $state['DeferVarianceChecks'] = $prevDeferVarInReg
            $state['CurrentClassDeferredObligations'] = $prevCurDefObsInReg
            if ($curDefObs.Count -gt 0 -or $state.DelayedVarianceObligations.Count -gt 0) {
                if ($curDefObs.Count -gt 0) {
                    $grpNeeded = [System.Collections.Generic.List[string]]::new()
                    $seenGrpN = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    foreach ($chkOb in $curDefObs) {
                        foreach ($nc in $chkOb.NeededClasses) {
                            if ($seenGrpN.Add([string]$nc)) { [void]$grpNeeded.Add([string]$nc) }
                        }
                    }
                    [void]$state.DelayedVarianceObligations.Add([pscustomobject]@{
                        ChildClass = [string]$node.Name
                        Checks = $curDefObs
                        NeededClasses = $grpNeeded
                        TriedClasses = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    })
                }
                $resolveScope = $null
                if ($state.ContainsKey('InVarianceResolveDepth') -and [int]$state['InVarianceResolveDepth'] -gt 0) {
                    $resolveScope = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    foreach ($chCls in (Get-PhpClassChain ([string]$node.Name))) {
                        [void]$resolveScope.Add([string]$chCls.Name)
                        foreach ($chIf in @($chCls.Interfaces)) {
                            foreach ($ifcAnc in (Get-PhpInterfaceChain ([string]$chIf))) {
                                [void]$resolveScope.Add([string]$ifcAnc.Name)
                            }
                        }
                    }
                }
                Resolve-PhpDelayedVarianceObligations $false $resolveScope
            }
            } finally {
                [void]$state.UnlinkedClasses.Remove($node.Name)
                $state['DeferVarianceChecks'] = $prevDeferVarInReg
                $state['CurrentClassDeferredObligations'] = $prevCurDefObsInReg
            }
        }
        function Invoke-PhpExpr($node) {
            $exprKind = $node.Kind
            if ($exprKind -ceq 'literal') {
                $lv = $node.Value
                if ($lv -is [string]) {
                    if ([bool]$state['SourceIsRawBytes'] -or (-not [string]::IsNullOrEmpty([string]$state['SourceInternalEncoding']) -and [string]$state['SourceInternalEncoding'] -cne 'UTF-8')) {
                        return [AllPhp.ByteValues.PhpBytes]::FromBytes((ConvertTo-PhpLiteralBytes $lv))
                    }
                    return [AllPhp.ByteValues.PhpBytes]::FromUtf8($lv)
                }
                return $lv
            }
            if ($exprKind -ceq 'variable') {
                $vName = $node.Name
                if ($vName -cnotin @('GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and $state.Vars.ContainsKey($vName)) {
                    $vv = $state.Vars[$vName]
                    if ($vv -is [pscustomobject] -and $vv.PSObject.Properties['PhpType'] -and $vv.PhpType -ceq 'refcell') { return $vv.Value }
                    return $vv
                }
                return (Get-PhpVariableValue $vName)
            }
            if ($exprKind -ceq 'double_string') {
                if (-not ($node.PSObject.Properties['IsBody'] -and [bool]$node.IsBody)) {
                    $rawDs = [string]$node.Raw
                    $dsNeedMb = ([bool]$state['SourceIsRawBytes']) -or (-not [string]::IsNullOrEmpty([string]$state['SourceInternalEncoding']) -and [string]$state['SourceInternalEncoding'] -cne 'UTF-8')
                    if ($rawDs -ceq '""') { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    if (-not $dsNeedMb) {
                        if ($rawDs -ceq '"\n"') { return [AllPhp.ByteValues.PhpBytes]::FromUtf8("`n") }
                        if ($rawDs.Length -ge 2 -and $rawDs[0] -eq '"' -and $rawDs[$rawDs.Length - 1] -eq '"' -and $rawDs.IndexOfAny([char[]]@('$','{','\')) -lt 0) {
                            return [AllPhp.ByteValues.PhpBytes]::FromUtf8($rawDs.Substring(1, $rawDs.Length - 2))
                        }
                    } elseif ($rawDs.Length -ge 2 -and $rawDs[0] -eq '"' -and $rawDs[$rawDs.Length - 1] -eq '"' -and $rawDs.IndexOfAny([char[]]@('$','{','\')) -lt 0) {
                        return [AllPhp.ByteValues.PhpBytes]::FromBytes((ConvertTo-PhpLiteralBytes $rawDs.Substring(1, $rawDs.Length - 2)))
                    }
                }
            }
            if ($exprKind -ceq 'ternary' -and $null -ne $node.Yes) {
                if (Is-Truthy (Invoke-PhpExpr $node.Test)) { return (Invoke-PhpExpr $node.Yes) }
                return (Invoke-PhpExpr $node.No)
            }
            if ($exprKind -ceq 'index' -and $null -ne $node.Key -and $node.Base.Kind -ceq 'variable' -and $node.Base.Name -cnotin @('GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and $state.Vars.ContainsKey($node.Base.Name)) {
                $idxArr = $state.Vars[$node.Base.Name]
                if ($idxArr -is [pscustomobject] -and $idxArr.PSObject.Properties['PhpType'] -and $idxArr.PhpType -ceq 'refcell') { $idxArr = $idxArr.Value }
                if ($idxArr -is [pscustomobject] -and $idxArr.PSObject.Properties['PhpType'] -and $idxArr.PhpType -ceq 'array') {
                    $kv = Invoke-PhpExpr $node.Key
                    if ($kv -is [long]) {
                        $pk = [AllPhp.ByteValues.PhpKey]::FromInteger($kv)
                        if ($idxArr.Items.Contains($pk)) {
                            $iv = $idxArr.Items[$pk]
                            if ($iv -is [pscustomobject] -and $iv.PSObject.Properties['PhpType'] -and $iv.PhpType -ceq 'refcell') { return $iv.Value }
                            return $iv
                        }
                    }
                    return (Get-PhpArrayItem $idxArr $kv)
                }
            }
            if ($exprKind -ceq 'binary') {
                $op = $node.Op
                if ($op -ceq '<' -or $op -ceq '<=' -or $op -ceq '>' -or $op -ceq '>=' -or $op -ceq '==' -or $op -ceq '!=' -or $op -ceq '<>' -or $op -ceq '===' -or $op -ceq '!==') {
                    if ($node.Left.Kind -ceq 'variable' -and $node.Left.Name -cne 'this' -and $node.Left.Name -cne 'GLOBALS' -and
                        $node.Right.Kind -notin @('literal','variable','class_name','class_const')) {
                        $b = Invoke-PhpExpr $node.Right
                        $a = Invoke-PhpExpr $node.Left
                    } else {
                        $a = Invoke-PhpExpr $node.Left
                        $b = Invoke-PhpExpr $node.Right
                    }
                    switch -Exact ($op) {
                        '<'   { return (Test-PhpRelation $a $b '<') }
                        '<='  { return (Test-PhpRelation $a $b '<=') }
                        '>'   { return (Test-PhpRelation $a $b '>') }
                        '>='  { return (Test-PhpRelation $a $b '>=') }
                        '=='  { return (Php-Equal $a $b $false) }
                        '!='  { return (-not (Php-Equal $a $b $false)) }
                        '<>'  { return (-not (Php-Equal $a $b $false)) }
                        '===' { return (Is-StrictEqual $a $b) }
                        '!==' { return (-not (Is-StrictEqual $a $b)) }
                    }
                }
            }
            if ($exprKind -ceq 'call' -and -not ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr)) {
                $cn = [string]$node.Name
                if ($cn -cne 'isset' -and $cn -cne 'empty' -and $cn -cne 'unset' -and $cn.IndexOf('\') -lt 0 -and
                    ($null -eq $state.ActiveSourceUnit -or [string]::IsNullOrEmpty([string]$state.ActiveSourceUnit.Namespace)) -and
                    -not ($state.ContainsKey('DisabledFunctions') -and $null -ne $state['DisabledFunctions'] -and $state['DisabledFunctions'].Contains($cn))) {
                    $rawArgList = $node.Args
                    $argOk = $true
                    foreach ($rawA in $rawArgList) {
                        if ($rawA.Kind -ceq 'named_argument' -or $rawA.Kind -ceq 'spread_argument') { $argOk = $false; break }
                    }
                    if ($argOk) {
                        if ($state.Functions.ContainsKey($cn)) {
                            $fDef = $state.Functions[$cn]
                            $hasByRef = $false
                            foreach ($fp in $fDef.Params) { if ($fp.ByRef) { $hasByRef = $true; break } }
                            if (-not $hasByRef) {
                                $isDiscardedCall = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                                if ($isDiscardedCall) { $state['DiscardReturnTarget'] = $null }
                                $oldCallLine = $state.Line
                                if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { $state.Line = [long]$node.Line }
                                try {
                                    $nArgs = $rawArgList.Count
                                    $evArgs = [object[]]::new($nArgs)
                                    $fastArgRoot = $state.ReferenceTemporaryRoots.Count
                                    try {
                                        for ($ai = 0; $ai -lt $nArgs; $ai++) {
                                            $evV = Invoke-PhpExpr $rawArgList[$ai]
                                            if ($evV -is [pscustomobject]) {
                                                $evV = Copy-PhpValue $evV
                                                [void]$state.ReferenceTemporaryRoots.Add($evV)
                                            }
                                            $evArgs[$ai] = $evV
                                        }
                                    } finally {
                                        if ($state.ReferenceTemporaryRoots.Count -gt $fastArgRoot) {
                                            Remove-PhpReferenceTemporaryRoots $fastArgRoot
                                        }
                                    }
                                    $state['DiscardPendingCall'] = $isDiscardedCall
                                    try { return (Invoke-PhpCallable $fDef $evArgs $null) }
                                    finally { $state['DiscardPendingCall'] = $false }
                                } finally { $state.Line = $oldCallLine }
                            }
                        } else {
                            $cLow = [AllPhp.ValidTextSymbols.Comparers]::LowerAscii($cn)
                            if ($cLow -ceq 'mt_rand' -or $cLow -ceq 'rand') {
                                $nRArgs = $rawArgList.Count
                                if ($nRArgs -eq 0) {
                                    $state['DiscardPendingCall'] = $false
                                    $rMt = $state['GlobalMt19937']
                                    if ($null -eq $rMt) { $rMt = [AllPhp.RandomRuntime.PhpMt19937Engine]::new(); $state['GlobalMt19937'] = $rMt }
                                    return [long]($rMt.NextU32() -shr 1)
                                }
                                if ($nRArgs -eq 2) {
                                    $rA0 = Invoke-PhpExpr $rawArgList[0]
                                    $rA1 = Invoke-PhpExpr $rawArgList[1]
                                    if (($rA0 -is [long]) -and ($rA1 -is [long])) {
                                        $mn = [long]$rA0; $mx = [long]$rA1
                                        if ($mx -lt $mn -and $cLow -ceq 'rand') { $tmpR = $mn; $mn = $mx; $mx = $tmpR }
                                        if ($mx -ge $mn) {
                                            $state['DiscardPendingCall'] = $false
                                            $rMt = $state['GlobalMt19937']
                                            if ($null -eq $rMt) { $rMt = [AllPhp.RandomRuntime.PhpMt19937Engine]::new(); $state['GlobalMt19937'] = $rMt }
                                            return [long]([AllPhp.RandomRuntime.PhpRandomOps]::RangeInt($rMt, $mn, $mx, $true))
                                        }
                                    }
                                    $state['DiscardPendingCall'] = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                                    if ($state['DiscardPendingCall']) { $state['DiscardReturnTarget'] = $null }
                                    try { return (Invoke-PhpFunction $cn @($rA0, $rA1)) }
                                    finally { $state['DiscardPendingCall'] = $false }
                                }
                            }
                            if ($cLow -ceq 'sha1' -and $rawArgList.Count -eq 2) {
                                $sa0 = Invoke-PhpExpr $rawArgList[0]
                                $sa1 = Invoke-PhpExpr $rawArgList[1]
                                if (($sa0 -is [AllPhp.ByteValues.PhpBytes]) -and ($sa1 -is [bool])) {
                                    if ([object]::ReferenceEquals($node, $state['DiscardReturnTarget'])) { $state['DiscardReturnTarget'] = $null }
                                    $state['DiscardPendingCall'] = $false
                                    return [AllPhp.ByteValues.PhpBytes]::FromBytes([AllPhp.HashRuntime.HashEngine]::ComputeOnce('sha1', $sa0.ToArray(), $sa1, $false, [uint64]0, $null))
                                }
                                $state['DiscardPendingCall'] = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                                if ($state['DiscardPendingCall']) { $state['DiscardReturnTarget'] = $null }
                                $oldSL = $state.Line; if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { $state.Line = [long]$node.Line }
                                try { return (Invoke-PhpFunction $cn @($sa0, $sa1)) }
                                finally { $state['DiscardPendingCall'] = $false; $state.Line = $oldSL }
                            }
                            if ($cLow -ceq 'substr' -and $rawArgList.Count -eq 3) {
                                $ba0 = Invoke-PhpExpr $rawArgList[0]
                                $ba1 = Invoke-PhpExpr $rawArgList[1]
                                $ba2 = Invoke-PhpExpr $rawArgList[2]
                                if (($ba0 -is [AllPhp.ByteValues.PhpBytes]) -and ($ba1 -is [long]) -and ($ba2 -is [long]) -and $ba1 -ge 0 -and $ba2 -ge 0) {
                                    if ([object]::ReferenceEquals($node, $state['DiscardReturnTarget'])) { $state['DiscardReturnTarget'] = $null }
                                    $state['DiscardPendingCall'] = $false
                                    $bLen = [long]$ba0.Length
                                    if ($ba1 -ge $bLen -or $ba2 -eq 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                                    $takeL = [Math]::Min($ba2, $bLen - $ba1)
                                    return $ba0.Slice($ba1, $takeL)
                                }
                                $state['DiscardPendingCall'] = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                                if ($state['DiscardPendingCall']) { $state['DiscardReturnTarget'] = $null }
                                $oldSubL = $state.Line; if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { $state.Line = [long]$node.Line }
                                try { return (Invoke-PhpFunction $cn @($ba0, $ba1, $ba2)) }
                                finally { $state['DiscardPendingCall'] = $false; $state.Line = $oldSubL }
                            }
                            if ($cLow -ceq 'ob_start' -or $cLow -ceq 'ob_get_clean' -or $cLow -ceq 'var_dump' -or ($cLow -ceq 'str_replace' -and $rawArgList.Count -eq 3) -or $cLow -ceq 'count' -or $cLow -ceq 'strlen') {
                                $isDiscardedCall = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                                if ($isDiscardedCall) { $state['DiscardReturnTarget'] = $null }
                                $oldCallLine = $state.Line
                                if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { $state.Line = [long]$node.Line }
                                try {
                                    $prevFastCallAlloc = [long]$state['ObjAllocCount']
                                    $nArgs = $rawArgList.Count
                                    $evArgs = [object[]]::new($nArgs)
                                    $fastArgRoot = $state.ReferenceTemporaryRoots.Count
                                    try {
                                        for ($ai = 0; $ai -lt $nArgs; $ai++) {
                                            $evV = Invoke-PhpExpr $rawArgList[$ai]
                                            if ($evV -is [pscustomobject]) {
                                                $evV = Copy-PhpValue $evV
                                                [void]$state.ReferenceTemporaryRoots.Add($evV)
                                            }
                                            $evArgs[$ai] = $evV
                                        }
                                        if ($state.TrackedObjects.Count -gt 0 -and ([bool]$state['HasDestructibleTracked'] -or $state.ActiveWeakMaps.Count -gt 0 -or $state.WeakRefSingletons.Count -gt 0)) {
                                            [void](Reclaim-PhpUnreachableObjects $null $null $false $true)
                                        }
                                    } finally {
                                        if ($state.ReferenceTemporaryRoots.Count -gt $fastArgRoot) {
                                            Remove-PhpReferenceTemporaryRoots $fastArgRoot
                                        }
                                    }
                                    $state['DiscardPendingCall'] = $isDiscardedCall
                                    try {
                                        $fastFnRet = Invoke-PhpFunction $cn $evArgs
                                        if ($state.TrackedObjects.Count -gt 0 -and $state.TrackedObjects.Count -le 64 -and [long]$state['ObjAllocCount'] -ne $prevFastCallAlloc) {
                                            [void](Reclaim-PhpUnreachableObjects $fastFnRet $null $false $false)
                                        }
                                        return $fastFnRet
                                    }
                                    finally { $state['DiscardPendingCall'] = $false }
                                } finally { $state.Line = $oldCallLine }
                            }
                        }
                    }
                }
            }
            if ($exprKind -ceq 'method' -and -not [bool]$node.NullSafe -and -not ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr)) {
                $fMethodName = [string]$node.Name
                $fastRndRawArgs = $node.Args
                $nFArgs = $fastRndRawArgs.Count
                if ($nFArgs -le 2) {
                    $fastBaseObj = $null
                    $nbk = $node.Base.Kind
                    if ($nbk -ceq 'variable') {
                        $cand = $null
                        if ($state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and $state.Vars.TryGetValue([string]$node.Base.Name, [ref]$cand)) {
                            if ($cand -is [pscustomobject] -and $cand.PSObject.Properties['PhpType']) {
                                if ($cand.PhpType -ceq 'refcell') { $cand = $cand.Value }
                                if ($cand -is [pscustomobject] -and $cand.PSObject.Properties['PhpType'] -and $cand.PhpType -ceq 'object') {
                                    $fastBaseObj = $cand
                                }
                            }
                        }
                    } elseif ($nbk -ceq 'property' -and -not ($node.Base.PSObject.Properties['NullSafe'] -and [bool]$node.Base.NullSafe) -and
                        -not ($node.Base.PSObject.Properties['NameExpr'] -and $null -ne $node.Base.NameExpr) -and
                        $node.Base.Base.Kind -ceq 'variable' -and $node.Base.Base.Name -ceq 'this') {
                        $thisCand = $null
                        if ($state.Vars.TryGetValue('this', [ref]$thisCand) -and $thisCand -is [pscustomobject] -and $thisCand.PSObject.Properties['PhpType'] -and $thisCand.PhpType -ceq 'object') {
                            $pn = [string]$node.Base.Name
                            $pv = $null
                            if (-not [string]::IsNullOrEmpty($state.ClassContext) -and $thisCand.PrivateProps.TryGetValue(($state.ClassContext + '::' + $pn), [ref]$pv)) {
                            } elseif ($thisCand.Props.TryGetValue($pn, [ref]$pv)) {
                            } else { $pv = $null }
                            if ($pv -is [pscustomobject] -and $pv.PSObject.Properties['PhpType']) {
                                if ($pv.PhpType -ceq 'refcell') { $pv = $pv.Value }
                                if ($pv -is [pscustomobject] -and $pv.PSObject.Properties['PhpType'] -and $pv.PhpType -ceq 'object') {
                                    $fastBaseObj = $pv
                                }
                            }
                        }
                    }
                    if ($null -ne $fastBaseObj) {
                        $fastRndSafeArgs = ($nFArgs -eq 0) -or (
                            ($fastRndRawArgs[0].Kind -cne 'named_argument' -and $fastRndRawArgs[0].Kind -cne 'spread_argument') -and
                            ($nFArgs -eq 1 -or ($fastRndRawArgs[1].Kind -cne 'named_argument' -and $fastRndRawArgs[1].Kind -cne 'spread_argument'))
                        )
                        if ($fastRndSafeArgs) {
                            if ($nFArgs -eq 0 -and $fastBaseObj.PSObject.Properties['RandomEngineState'] -and $null -ne $fastBaseObj.RandomEngineState -and $fMethodName -ieq 'generate') {
                                if ([object]::ReferenceEquals($node, $state['DiscardReturnTarget'])) { $state['DiscardReturnTarget'] = $null }
                                $state['DiscardPendingCall'] = $false
                                return [AllPhp.ByteValues.PhpBytes]::FromBytes($fastBaseObj.RandomEngineState.Generate())
                            }
                            if ($fastBaseObj.Class -ceq 'Random\Randomizer' -and $fastBaseObj.Props.ContainsKey('engine')) {
                                $rEngObj = $fastBaseObj.Props['engine']
                                $rNat = if ($rEngObj.PSObject.Properties['RandomEngineState'] -and $null -ne $rEngObj.RandomEngineState) {
                                    $rEngObj.RandomEngineState
                                } elseif ($rEngObj.Class -ceq 'Random\Engine\Secure') {
                                    $sNat = [AllPhp.RandomRuntime.PhpSecureEngine]::new()
                                    $rEngObj | Add-Member -NotePropertyName RandomEngineState -NotePropertyValue $sNat -Force
                                    $sNat
                                } else { $null }
                                if ($null -ne $rNat) {
                                    $mLow = [AllPhp.ValidTextSymbols.Comparers]::LowerAscii($fMethodName)
                                    if ($mLow -ceq 'nextint' -and $nFArgs -eq 0) {
                                        if ([object]::ReferenceEquals($node, $state['DiscardReturnTarget'])) { $state['DiscardReturnTarget'] = $null }
                                        $state['DiscardPendingCall'] = $false
                                        return [long]([AllPhp.RandomRuntime.PhpRandomOps]::NextInt($rNat))
                                    }
                                    if ($mLow -ceq 'nextfloat' -and $nFArgs -eq 0) {
                                        if ([object]::ReferenceEquals($node, $state['DiscardReturnTarget'])) { $state['DiscardReturnTarget'] = $null }
                                        $state['DiscardPendingCall'] = $false
                                        return [double]([AllPhp.RandomRuntime.PhpRandomOps]::NextFloat($rNat))
                                    }
                                    if ($mLow -ceq 'getint' -and $nFArgs -eq 2) {
                                        $fa0 = Invoke-PhpExpr $fastRndRawArgs[0]; $fa1 = Invoke-PhpExpr $fastRndRawArgs[1]
                                        if (($fa0 -is [long]) -and ($fa1 -is [long]) -and $fa1 -ge $fa0) {
                                            if ([object]::ReferenceEquals($node, $state['DiscardReturnTarget'])) { $state['DiscardReturnTarget'] = $null }
                                            $state['DiscardPendingCall'] = $false
                                            return [long]([AllPhp.RandomRuntime.PhpRandomOps]::RangeInt($rNat, $fa0, $fa1, $true))
                                        }
                                        $isDiscM = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                                        if ($isDiscM) { $state['DiscardReturnTarget'] = $null }
                                        $oldML = $state.Line; if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { $state.Line = [long]$node.Line }
                                        $state['DiscardPendingCall'] = $isDiscM
                                        try { return (Invoke-PhpMethod $fastBaseObj $fMethodName @($fa0, $fa1)) }
                                        finally { $state['DiscardPendingCall'] = $false; $state.Line = $oldML }
                                    }
                                    if ($mLow -ceq 'getbytes' -and $nFArgs -eq 1) {
                                        $fa0 = Invoke-PhpExpr $fastRndRawArgs[0]
                                        if (($fa0 -is [long]) -and $fa0 -ge 1 -and $fa0 -le [int]::MaxValue) {
                                            if ([object]::ReferenceEquals($node, $state['DiscardReturnTarget'])) { $state['DiscardReturnTarget'] = $null }
                                            $state['DiscardPendingCall'] = $false
                                            return [AllPhp.ByteValues.PhpBytes]::FromBytes([AllPhp.RandomRuntime.PhpRandomOps]::GetBytes($rNat, [int]$fa0))
                                        }
                                        $isDiscM = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                                        if ($isDiscM) { $state['DiscardReturnTarget'] = $null }
                                        $oldML = $state.Line; if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { $state.Line = [long]$node.Line }
                                        $state['DiscardPendingCall'] = $isDiscM
                                        try { return (Invoke-PhpMethod $fastBaseObj $fMethodName @($fa0)) }
                                        finally { $state['DiscardPendingCall'] = $false; $state.Line = $oldML }
                                    }
                                    if ($mLow -ceq 'getfloat' -and $nFArgs -eq 2) {
                                        $fa0 = Invoke-PhpExpr $fastRndRawArgs[0]; $fa1 = Invoke-PhpExpr $fastRndRawArgs[1]
                                        if (($fa0 -is [double] -or $fa0 -is [long]) -and ($fa1 -is [double] -or $fa1 -is [long])) {
                                            $d0 = [double]$fa0; $d1 = [double]$fa1
                                            if (-not [double]::IsNaN($d0) -and -not [double]::IsInfinity($d0) -and
                                                -not [double]::IsNaN($d1) -and -not [double]::IsInfinity($d1) -and $d1 -gt $d0) {
                                                if ([object]::ReferenceEquals($node, $state['DiscardReturnTarget'])) { $state['DiscardReturnTarget'] = $null }
                                                $state['DiscardPendingCall'] = $false
                                                return [double]([AllPhp.RandomRuntime.PhpRandomOps]::GetFloat($rNat, $d0, $d1, 0))
                                            }
                                        }
                                        $isDiscM = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                                        if ($isDiscM) { $state['DiscardReturnTarget'] = $null }
                                        $oldML = $state.Line; if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { $state.Line = [long]$node.Line }
                                        $state['DiscardPendingCall'] = $isDiscM
                                        try { return (Invoke-PhpMethod $fastBaseObj $fMethodName @($fa0, $fa1)) }
                                        finally { $state['DiscardPendingCall'] = $false; $state.Line = $oldML }
                                    }
                                    if ($mLow -ceq 'shufflebytes' -and $nFArgs -eq 1) {
                                        $fa0 = Invoke-PhpExpr $fastRndRawArgs[0]
                                        if ($fa0 -is [AllPhp.ByteValues.PhpBytes]) {
                                            if ([object]::ReferenceEquals($node, $state['DiscardReturnTarget'])) { $state['DiscardReturnTarget'] = $null }
                                            $state['DiscardPendingCall'] = $false
                                            return [AllPhp.ByteValues.PhpBytes]::FromBytes([AllPhp.RandomRuntime.PhpRandomOps]::ShuffleBytes($rNat, $fa0.ToArray()))
                                        }
                                        $isDiscM = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                                        if ($isDiscM) { $state['DiscardReturnTarget'] = $null }
                                        $oldML = $state.Line; if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { $state.Line = [long]$node.Line }
                                        $state['DiscardPendingCall'] = $isDiscM
                                        try { return (Invoke-PhpMethod $fastBaseObj $fMethodName @($fa0)) }
                                        finally { $state['DiscardPendingCall'] = $false; $state.Line = $oldML }
                                    }
                                } else {
                                    $mLow = [AllPhp.ValidTextSymbols.Comparers]::LowerAscii($fMethodName)
                                    if (($mLow -ceq 'nextint' -and $nFArgs -eq 0) -or ($mLow -ceq 'nextfloat' -and $nFArgs -eq 0)) {
                                        if ([object]::ReferenceEquals($node, $state['DiscardReturnTarget'])) { $state['DiscardReturnTarget'] = $null }
                                        $state['DiscardPendingCall'] = $false
                                        $oldUL = $state.Line
                                        $callLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { [long]$node.Line } else { $oldUL }
                                        $state.Line = $callLine
                                        $uFrame = [pscustomobject]@{
                                            Name=('Random\Randomizer->' + $fMethodName); Line=$callLine; SourcePath=$state.ScriptName; Args=@()
                                            IsUserFrame=$true; IsInternalCallback=$false; PassedArgs=@(); ParamNames=@(); ParamDefs=@()
                                            Object=$fastBaseObj; LocalVars=$state.Vars
                                        }
                                        $uIdx = $state.CallStack.Count
                                        [void]$state.CallStack.Add($uFrame)
                                        try {
                                            if ($mLow -ceq 'nextint') {
                                                [byte[]]$chunk = Read-PhpUserRandomRawBytes $rEngObj
                                                $len = [Math]::Min($chunk.Length, 8)
                                                $buf8 = [byte[]]::new(8)
                                                [System.Buffer]::BlockCopy($chunk, 0, $buf8, 0, $len)
                                                [uint64]$raw = [AllPhp.RandomRuntime.ByteHelpers]::ReadUInt64LE($buf8, 0)
                                                return [long]($raw -shr 1)
                                            }
                                            [uint64]$u64 = Invoke-PhpUserRandomU64 $rEngObj
                                            return [double]([double]($u64 -shr 11) * (1.0 / 9007199254740992.0))
                                        } finally {
                                            if ($state.CallStack.Count -gt $uIdx) { $state.CallStack.RemoveAt($uIdx) }
                                            $state.Line = $oldUL
                                        }
                                    }
                                    if ($mLow -ceq 'getint' -and $nFArgs -eq 2) {
                                        $fa0 = Invoke-PhpExpr $fastRndRawArgs[0]; $fa1 = Invoke-PhpExpr $fastRndRawArgs[1]
                                        if (($fa0 -is [long]) -and ($fa1 -is [long]) -and $fa1 -ge $fa0) {
                                            if ([object]::ReferenceEquals($node, $state['DiscardReturnTarget'])) { $state['DiscardReturnTarget'] = $null }
                                            $state['DiscardPendingCall'] = $false
                                            $oldUL = $state.Line
                                            $callLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { [long]$node.Line } else { $oldUL }
                                            $state.Line = $callLine
                                            $uFrame = [pscustomobject]@{
                                                Name=('Random\Randomizer->' + $fMethodName); Line=$callLine; SourcePath=$state.ScriptName; Args=@($fa0, $fa1)
                                                IsUserFrame=$true; IsInternalCallback=$false; PassedArgs=@(); ParamNames=@(); ParamDefs=@()
                                                Object=$fastBaseObj; LocalVars=$state.Vars
                                            }
                                            $uIdx = $state.CallStack.Count
                                            [void]$state.CallStack.Add($uFrame)
                                            try { return (Invoke-PhpUserRangeInt $rEngObj $fa0 $fa1) }
                                            finally {
                                                if ($state.CallStack.Count -gt $uIdx) { $state.CallStack.RemoveAt($uIdx) }
                                                $state.Line = $oldUL
                                            }
                                        }
                                        $isDiscM = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                                        if ($isDiscM) { $state['DiscardReturnTarget'] = $null }
                                        $oldML = $state.Line; if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { $state.Line = [long]$node.Line }
                                        $state['DiscardPendingCall'] = $isDiscM
                                        try { return (Invoke-PhpMethod $fastBaseObj $fMethodName @($fa0, $fa1)) }
                                        finally { $state['DiscardPendingCall'] = $false; $state.Line = $oldML }
                                    }
                                    if ($mLow -ceq 'getbytes' -and $nFArgs -eq 1) {
                                        $fa0 = Invoke-PhpExpr $fastRndRawArgs[0]
                                        if (($fa0 -is [long]) -and $fa0 -ge 1 -and $fa0 -le [int]::MaxValue) {
                                            if ([object]::ReferenceEquals($node, $state['DiscardReturnTarget'])) { $state['DiscardReturnTarget'] = $null }
                                            $state['DiscardPendingCall'] = $false
                                            $oldUL = $state.Line
                                            $callLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { [long]$node.Line } else { $oldUL }
                                            $state.Line = $callLine
                                            $uFrame = [pscustomobject]@{
                                                Name=('Random\Randomizer->' + $fMethodName); Line=$callLine; SourcePath=$state.ScriptName; Args=@($fa0)
                                                IsUserFrame=$true; IsInternalCallback=$false; PassedArgs=@(); ParamNames=@(); ParamDefs=@()
                                                Object=$fastBaseObj; LocalVars=$state.Vars
                                            }
                                            $uIdx = $state.CallStack.Count
                                            [void]$state.CallStack.Add($uFrame)
                                            try {
                                                $needLen = [int]$fa0
                                                $resBuf = [byte[]]::new($needLen)
                                                $pos = 0
                                                while ($pos -lt $needLen) {
                                                    [byte[]]$chunk = Read-PhpUserRandomRawBytes $rEngObj
                                                    $take = [Math]::Min([Math]::Min($chunk.Length, 8), $needLen - $pos)
                                                    [System.Buffer]::BlockCopy($chunk, 0, $resBuf, $pos, $take)
                                                    $pos += $take
                                                }
                                                return [AllPhp.ByteValues.PhpBytes]::FromBytes($resBuf)
                                            } finally {
                                                if ($state.CallStack.Count -gt $uIdx) { $state.CallStack.RemoveAt($uIdx) }
                                                $state.Line = $oldUL
                                            }
                                        }
                                        $isDiscM = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                                        if ($isDiscM) { $state['DiscardReturnTarget'] = $null }
                                        $oldML = $state.Line; if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { $state.Line = [long]$node.Line }
                                        $state['DiscardPendingCall'] = $isDiscM
                                        try { return (Invoke-PhpMethod $fastBaseObj $fMethodName @($fa0)) }
                                        finally { $state['DiscardPendingCall'] = $false; $state.Line = $oldML }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            return (Invoke-PhpExprCore $node)
        }
        function Invoke-PhpExprCore($node) {
            $exprKind = $node.Kind
            switch ($exprKind) {
                'source_construct' {return (Invoke-PhpSourceConstruct $node)}
                'literal' { return (ConvertTo-PhpOwnedValue $node.Value) }
                'magic_constant' {
                    $mcVal = switch ($node.Name) {
                        '__FUNCTION__' { $state.CurrentFunctionName }
                        '__CLASS__'    { $state.ClassContext }
                        '__TRAIT__'    { $state.TraitContext }
                        '__METHOD__'   { $state.CurrentMethodName }
                        '__PROPERTY__' { $state.CurrentPropertyName }
                        default        { '' }
                    }
                    if ([string]::IsNullOrEmpty($mcVal)) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                    return (To-PhpBytes $mcVal)
                }
                'parent_hook_call' {
                    $oldPhLine = $state.Line
                    if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) {
                        $state.Line = [long]$node.Line
                    }
                    try {
                        $thisObj = if ($state.Vars.ContainsKey('this')) {
                            $tv = $state.Vars['this']
                            if (Is-PhpRefCell $tv) { $tv.Value } else { $tv }
                        } else { $null }
                        $curCls = [string]$state.ClassContext
                        $parentCls = if (-not [string]::IsNullOrEmpty($curCls) -and $state.Classes.ContainsKey($curCls)) { [string]$state.Classes[$curCls].Parent } else { '' }
                        if ([string]::IsNullOrEmpty($parentCls) -or $null -eq $thisObj) {
                            Throw-PhpError 'Error' 'Cannot use "parent" when current class scope has no parent'
                        }
                        $pProp = Find-PhpProperty $parentCls ([string]$node.PropName) $false
                        if ($null -eq $pProp) {
                            Throw-PhpError 'Error' ('Undefined property ' + (Format-PhpClassDisplayName $parentCls) + '::$' + $node.PropName)
                        }
                        if ($pProp.Visibility -ceq 'private') {
                            Throw-PhpError 'Error' ('Cannot access private property ' + (Format-PhpClassDisplayName $pProp.Owner) + '::$' + $node.PropName)
                        }
                        $hMode = [string]$node.HookName
                        $pHook = if ($hMode -ceq 'get') {
                            if ($pProp.PSObject.Properties['GetHook']) { $pProp.GetHook } else { $null }
                        } else {
                            if ($pProp.PSObject.Properties['SetHook']) { $pProp.SetHook } else { $null }
                        }
                        if ($null -ne $pHook -and -not ($pHook.PSObject.Properties['Abstract'] -and [bool]$pHook.Abstract)) {
                            $phParams = @()
                            if ($hMode -ceq 'set') {
                                if ($null -ne $pHook.Params -and $pHook.Params.Count -eq 1) {
                                    $phParams = @($pHook.Params)
                                } else {
                                    $phParams = @([pscustomobject]@{
                                        Name='value'; Default=$null; TypeName=([string]$pProp.TypeName); ByRef=$false; Variadic=$false; Promoted=$false
                                    })
                                }
                            }
                            $phOwner = if ($pHook.PSObject.Properties['HookOwner'] -and -not [string]::IsNullOrEmpty([string]$pHook.HookOwner)) { [string]$pHook.HookOwner } else { [string]$pProp.Owner }
                            $phTraitOwner = if ($pHook.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$pHook.TraitOwner)) { [string]$pHook.TraitOwner } else { '' }
                            $phIsGen = ($pHook.PSObject.Properties['IsGenerator'] -and [bool]$pHook.IsGenerator)
                            $phAttrs = if ($pHook.PSObject.Properties['Attributes'] -and $null -ne $pHook.Attributes) { @($pHook.Attributes) } else { @() }
                            $phHookKey = Get-PhpPropertyHookKey $thisObj ([string]$pProp.Name)
                            $phDef = [pscustomobject]@{
                                Name=('$' + $pProp.Name + '::' + $hMode)
                                Abstract=$false; ReturnByRef=($hMode -ceq 'get' -and $pHook.PSObject.Properties['ReturnByRef'] -and [bool]$pHook.ReturnByRef)
                                ReturnType=$(if($hMode-ceq'get'){[string]$pProp.TypeName}else{''})
                                StrictSourceUnit=(Get-PhpDefinitionUnit $pHook); DefinitionLine=$pHook.DefinitionLine
                                TypedDisplayName=($phOwner + '::$' + $pProp.Name + '::' + $hMode)
                                TraitOwner=$phTraitOwner; IsGenerator=$phIsGen; Attributes=$phAttrs
                                PropertyHookName=([string]$pProp.Name); PropertyHookKey=$phHookKey
                                Params=$phParams; Body=$pHook.Body; Expr=$pHook.Expr
                            }
                            $phEvalArgs = Evaluate-PhpUserArguments $node.Args $phDef
                            $phRet = Invoke-PhpCallable $phDef $phEvalArgs $thisObj $phOwner $null $false
                            if ($hMode -ceq 'set' -and $pHook.Arrow) {
                                $phTarget = [pscustomobject]@{
                                    Kind='property'; Base=[pscustomobject]@{Kind='literal';Value=$thisObj}
                                    Name=$pProp.Name; NullSafe=$false
                                }
                                $oldPhUnit = $state.ActiveSourceUnit
                                try { $state.ActiveSourceUnit = Get-PhpDefinitionUnit $pHook; Set-LValue $phTarget $phRet '=' }
                                finally { $state.ActiveSourceUnit = $oldPhUnit }
                            }
                            return $phRet
                        }
                        $dispPOwner = Format-PhpClassDisplayName $pProp.Owner
                        $rawPhArgs = Evaluate-PhpBuiltinArguments $node.Args ($dispPOwner + '::$' + $pProp.Name + '::' + $hMode)
                        if ($hMode -ceq 'get') {
                            if ($rawPhArgs.Count -ne 0) {
                                foreach ($ra in $rawPhArgs) {
                                    if ($null -ne $ra -and $ra.PSObject.Properties['PhpType'] -and $ra.PhpType -ceq 'named_argument') {
                                        Throw-PhpError 'Error' ('Unknown named parameter $' + $ra.Name)
                                    }
                                }
                                Throw-PhpError 'ArgumentCountError' ($dispPOwner + '::$' + $pProp.Name + '::get() expects exactly 0 arguments, ' + $rawPhArgs.Count + ' given')
                            }
                            $realPhBase = Ensure-PhpPropertyTargetReady $thisObj $pProp $pProp.Name 'read'
                            $phSt = Get-PhpObjectPropertyStorage $realPhBase $pProp $pProp.Name
                            $phPres = if ($phSt.Store -is [System.Collections.Specialized.OrderedDictionary]) { $phSt.Store.Contains($phSt.Key) } else { $phSt.Store.ContainsKey($phSt.Key) }
                            if ($phPres -and (Test-PhpTypedCellUninitialized $phSt.Store[$phSt.Key] $phSt.Store $phSt.Key)) { $phPres = $false }
                            if (-not $phPres) {
                                if (-not [string]::IsNullOrEmpty([string]$pProp.TypeName)) {
                                    Throw-PhpError 'Error' ('Typed property ' + (Format-PhpClassDisplayName $thisObj.Class) + '::$' + $pProp.Name + ' must not be accessed before initialization')
                                }
                                return $null
                            }
                            $phV = $phSt.Store[$phSt.Key]
                            if (Is-PhpRefCell $phV) { return $phV.Value }
                            return $phV
                        } else {
                            if ($rawPhArgs.Count -ne 1) {
                                Throw-PhpError 'ArgumentCountError' ($dispPOwner + '::$' + $pProp.Name + '::set() expects exactly 1 argument, ' + $rawPhArgs.Count + ' given')
                            }
                            $setArg = $rawPhArgs[0]
                            if ($null -ne $setArg -and $setArg.PSObject.Properties['PhpType'] -and $setArg.PhpType -ceq 'named_argument') {
                                if ($setArg.Name -cne 'value') {
                                    Throw-PhpError 'Error' ('Unknown named parameter $' + $setArg.Name)
                                }
                                $setArg = $setArg.Value
                            }
                            $strictPh = [bool](Get-PhpDirectCallPolicy).ArgumentStrict
                            $convPhVal = Convert-PhpTypedValue $setArg ([string]$pProp.TypeName) ('property ' + $pProp.Name) $strictPh (New-PhpPropertyTypedContext $pProp)
                            $realPhWBase = Ensure-PhpPropertyTargetReady $thisObj $pProp $pProp.Name 'write'
                            $phWSt = Get-PhpObjectPropertyStorage $realPhWBase $pProp $pProp.Name
                            $phWRawPres = if ($phWSt.Store -is [System.Collections.Specialized.OrderedDictionary]) { $phWSt.Store.Contains($phWSt.Key) } else { $phWSt.Store.ContainsKey($phWSt.Key) }
                            if ($phWRawPres -and (Is-PhpRefCell $phWSt.Store[$phWSt.Key])) {
                                Set-PhpRefCellValue $phWSt.Store[$phWSt.Key] $convPhVal $strictPh
                            } else {
                                $phWSt.Store[$phWSt.Key] = Copy-PhpValue $convPhVal
                            }
                            return $convPhVal
                        }
                    } finally {
                        $state.Line = $oldPhLine
                    }
                }
                'internal_throwable_string' {
                    $savedItsLine = $state.Line
                    $savedItsScript = $state.ScriptName
                    $restoredItsSite = $false
                    if ([object]::ReferenceEquals($state.ActiveSourceUnit, $state.InternalSourceUnit) -and $state.CallStack.Count -gt 0) {
                        $itsCallerFr = $state.CallStack[$state.CallStack.Count - 1]
                        if ($itsCallerFr.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$itsCallerFr.SourcePath)) {
                            $state.ScriptName = [string]$itsCallerFr.SourcePath
                            $state.Line = [long]$itsCallerFr.Line
                            $restoredItsSite = $true
                        }
                    }
                    try {
                        $thrObj = Invoke-PhpExpr $node.Object
                        $thrRes = Get-PhpThrowableString $thrObj
                        Set-PhpThrowablePrivateProp $thrObj 'string' $thrRes
                        return $thrRes
                    } finally {
                        if ($restoredItsSite) {
                            $state.Line = $savedItsLine
                            $state.ScriptName = $savedItsScript
                        }
                    }
                }
                'internal_dispatch' {
                    return (Invoke-PhpInternalDispatch $node.Args)
                }
                'yield' {
                    if ($null -ne $state.ActiveGenerator -and [bool]$state.ActiveGenerator.ForceCloseThrown) {
                        Throw-PhpError 'Error' 'Cannot yield from finally in a force-closed generator'
                    }
                    if ($null -ne $state.ActiveFiber -and [bool]$state.ActiveFiber.FiberState.ForceClosing) {
                        Throw-PhpError 'Error' 'Cannot use "yield" in a force-closed generator'
                    }
                    $kVal = $null
                    $hasKey = ($null -ne $node.Key)
                    $skipYieldReplayEval = ($null -ne $state.ActiveGenerator -and
                        $state.ActiveGenerator.YieldIndex -lt $state.ActiveGenerator.State.TargetStep -and
                        (-not $hasKey -or -not (Test-PhpContainsYield $node.Key)) -and
                        ($null -eq $node.Value -or -not (Test-PhpContainsYield $node.Value)))
                    if ($hasKey -and -not $skipYieldReplayEval) { $kVal = Invoke-PhpExpr $node.Key }
                    $isByRefGen = ($null -ne $state.ActiveGenerator -and [bool]$state.ActiveGenerator.State.Definition.ReturnByRef)
                    if ($isByRefGen) {
                        if ($skipYieldReplayEval) {
                            return (Invoke-PhpSingleYield $kVal $null $hasKey $null)
                        }
                        $valCell = $null
                        $emitNonRefYieldNotice = {
                            if ($state.GeneratorReplayMute -eq 0 -and -not [bool]$state.ActiveGenerator.State.ForceClosing -and $state.ActiveGenerator.YieldIndex -eq $state.ActiveGenerator.State.TargetStep) {
                                $yNoticeLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { [long]$node.Line } else { [long]$state.Line }
                                $savedYNLine = $state.Line
                                $state.Line = $yNoticeLine
                                try { Write-PhpDiagnostic 8 'Only variable references should be yielded by reference' }
                                finally { $state.Line = $savedYNLine }
                            }
                        }
                        if ($null -eq $node.Value) {
                            $valCell = [pscustomobject]@{ PhpType='refcell'; Value=$null }
                        } elseif ($node.Value.Kind -in @('variable','dynamic_variable','index','property','static_property')) {
                            $valCell = Get-PhpLValueCell $node.Value
                        } elseif ($node.Value.Kind -in @('call','method','static_method','invoke')) {
                            $valCell = Invoke-PhpReferenceCall $node.Value $null 'Only variable references should be yielded by reference' $true
                            if ($null -ne $valCell -and $valCell.PSObject.Properties['PendingNonRefNotice'] -and -not [string]::IsNullOrEmpty([string]$valCell.PendingNonRefNotice)) {
                                if ($state.GeneratorReplayMute -eq 0 -and -not [bool]$state.ActiveGenerator.State.ForceClosing -and $state.ActiveGenerator.YieldIndex -eq $state.ActiveGenerator.State.TargetStep) {
                                    Write-PhpDiagnostic 8 'Only variable references should be yielded by reference'
                                }
                                $valCell.PendingNonRefNotice = ''
                            }
                        } else {
                            $vTmp = Invoke-PhpExpr $node.Value
                            & $emitNonRefYieldNotice
                            $valCell = [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $vTmp) }
                        }
                        return (Invoke-PhpSingleYield $kVal $valCell.Value $hasKey $valCell)
                    }
                    if ($skipYieldReplayEval) {
                        return (Invoke-PhpSingleYield $kVal $null $hasKey)
                    }
                    $vVal = $null
                    if ($null -ne $node.Value) { $vVal = Invoke-PhpExpr $node.Value }
                    return (Invoke-PhpSingleYield $kVal $vVal $hasKey)
                }
                'yield_from' {
                    $gen = $state.ActiveGenerator
                    if ($null -eq $gen) { throw 'ALL PHP: yield from used outside generator' }
                    $yfIdx = $gen.YieldFromIndex
                    $gen.YieldFromIndex++
                    $gs = $gen.State
                    $yfLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { [long]$node.Line } else { [long]$state.Line }
                    if ($gs.YieldFromResults.ContainsKey($yfIdx)) {
                        if ([bool]$gs.ResumeMuteUntilYieldFrom -and -not [bool]$gs.ForceClosing -and $yfIdx -eq $gs.LastResumedYieldFromIdx) {
                            if ($state.GeneratorReplayMute -gt 0) { $state.GeneratorReplayMute-- }
                            $gs.ResumeMuteUntilYieldFrom = $false
                        }
                        $yfRes = $gs.YieldFromResults[$yfIdx]
                        if ($yfRes.PSObject.Properties['PendingDtorDrop'] -and $null -ne $yfRes.PendingDtorDrop) {
                            $yfRes.PendingDtorDrop = $null
                            $savedDropLine = $state.Line
                            $state.Line = $yfLine
                            try {
                                Reclaim-PhpUnreachableObjects $yfRes.Value $null $false $false
                            } catch {
                                if (($isCli -and (Test-PhpCliExit $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                $dtorEx = Get-PhpThrown $_
                                if ($null -ne $dtorEx -and [bool]$yfRes.IsThrow -and (Is-PhpObject $yfRes.Value)) {
                                    Link-PhpExceptionPrevious $dtorEx $yfRes.Value
                                }
                                throw
                            } finally {
                                $state.Line = $savedDropLine
                            }
                        }
                        if ($yfRes.PSObject.Properties['ErrorClass'] -and -not [string]::IsNullOrEmpty([string]$yfRes.ErrorClass)) {
                            $savedYfLine = $state.Line
                            $state.Line = $yfLine
                            try { Throw-PhpError ([string]$yfRes.ErrorClass) ([string]$yfRes.ErrorMessage) }
                            finally { $state.Line = $savedYfLine }
                        }
                        if ([bool]$yfRes.IsThrow) {
                            Throw-PhpObject $yfRes.Value
                        }
                        return (Copy-PhpValue $yfRes.Value)
                    }
                    if ([bool]$gs.ForceClosing -and $yfIdx -eq $gs.ActiveYieldFromIdx) {
                        if ($state.GeneratorReplayMute -gt 0) { $state.GeneratorReplayMute-- }
                        if ($null -ne $gs.LiveYieldVars -and $gs.LiveYieldVars.Count -gt 0) {
                            foreach ($lvKv in $gs.LiveYieldVars.GetEnumerator()) {
                                $state.Vars[$lvKv.Key] = $lvKv.Value
                            }
                        }
                        $gen.ForceCloseThrown = $true
                        $fcSig = [System.Exception]::new('ALL PHP: generator force close')
                        $fcSig.Data['AllPhpGeneratorForceClose'] = $generatorForceCloseToken
                        throw $fcSig
                    }
                    if ([bool]$gen.ForceCloseThrown) {
                        Throw-PhpError 'Error' 'Cannot use "yield from" in a force-closed generator'
                    }
                    if ($null -ne $state.ActiveFiber -and [bool]$state.ActiveFiber.FiberState.ForceClosing) {
                        Throw-PhpError 'Error' 'Cannot use "yield from" in a force-closed generator'
                    }
                    $fromVal = Invoke-PhpExpr $node.Expr
                    if (Is-PhpArray $fromVal) {
                        $arrKeys = [System.Collections.Generic.List[object]]::new()
                        $arrVals = [System.Collections.Generic.List[object]]::new()
                        foreach ($ak in @($fromVal.Items.Keys)) {
                            [void]$arrKeys.Add((Get-PhpKeyValue $ak))
                            $ev = $fromVal.Items[$ak]
                            if (Is-PhpRefCell $ev) { $ev = $ev.Value }
                            [void]$arrVals.Add($ev)
                        }
                        $gs.Delegate = [pscustomobject]@{
                            Kind = 'array'; ArrayVal = $fromVal; Keys = $arrKeys; Values = $arrVals
                            Index = [int]0; YieldFromIdx = $yfIdx; YieldFromLine = $yfLine; OrigObject = $null
                        }
                        $gs.ActiveYieldFromIdx = $yfIdx
                        Invoke-PhpGeneratorLiveRefsSnapshot $gen
                        $yfSig = [System.Exception]::new('ALL PHP: generator yield from suspension')
                        $yfSig.Data['AllPhpGeneratorYieldFrom'] = $generatorYieldFromToken
                        throw $yfSig
                    }
                    if (Is-PhpObject $fromVal) {
                        Ensure-PhpPrelude
                        $iterObj = Resolve-PhpAggregateIterator $fromVal
                        if ($iterObj.Class -ieq 'Generator') {
                            if ([bool]$iterObj.GeneratorState.Running) {
                                Throw-PhpError 'Error' 'Impossible to yield from the Generator being currently run'
                            }
                            $isTailYfNode = Test-PhpYieldFromIsTail $gs.Definition $node
                            $gs.Delegate = [pscustomobject]@{
                                Kind = 'generator'; Gen = $iterObj; YieldFromIdx = $yfIdx; YieldFromLine = $yfLine
                                OrigObject = $fromVal; FreshBind = $true; IsTail = $isTailYfNode
                            }
                            [void]$iterObj.GeneratorState.Delegators.Add($gen.GenObject)
                            $gs.ActiveYieldFromIdx = $yfIdx
                            Invoke-PhpGeneratorLiveRefsSnapshot $gen
                            $yfSig = [System.Exception]::new('ALL PHP: generator yield from suspension')
                            $yfSig.Data['AllPhpGeneratorYieldFrom'] = $generatorYieldFromToken
                            throw $yfSig
                        }
                        if (Test-PhpInstanceOf $iterObj.Class 'Iterator') {
                            $gs.Delegate = [pscustomobject]@{
                                Kind = 'iterator'; Iter = $iterObj; Rewound = $false; YieldFromIdx = $yfIdx
                                YieldFromLine = $yfLine; OrigObject = $fromVal
                                CachedKey = $null; CachedValue = $null; HasCached = $false
                            }
                            $gs.ActiveYieldFromIdx = $yfIdx
                            Invoke-PhpGeneratorLiveRefsSnapshot $gen
                            $yfSig = [System.Exception]::new('ALL PHP: generator yield from suspension')
                            $yfSig.Data['AllPhpGeneratorYieldFrom'] = $generatorYieldFromToken
                            throw $yfSig
                        }
                    }
                    Throw-PhpError 'Error' 'Can use "yield from" only with arrays and Traversables'
                }
                'cli_exit' { Invoke-PhpCliExit @() }
                'silence' {
                    $savedEr = [long]$state.ErrorReporting
                    if ($state.SilenceDepth -eq 0) {
                        $state['UnsilencedErrorReporting'] = $savedEr
                    }
                    $state.ErrorReporting = ($savedEr -band [long]4437)
                    $state.SilenceDepth++
                    try { return (Invoke-PhpExpr $node.Arg) }
                    finally {
                        $state.SilenceDepth--
                        if (($state.ErrorReporting -band (-bnot [long]4437)) -eq 0) {
                            $state.ErrorReporting = $savedEr
                        }
                        if ($state.SilenceDepth -eq 0) {
                            $state['UnsilencedErrorReporting'] = $state.ErrorReporting
                        }
                    }
                }
                'class_name' {
                    $prevCnLine = $state.Line
                    $chgCnLine = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'] -and $node.PSObject.Properties['Line'] -and [long]$node.Line -gt 0)
                    if ($chgCnLine) { $state.Line = [long]$node.Line }
                    try {
                        $constantName = Resolve-PhpConstantNodeName $node
                        if ($constantName -ceq '__COMPILER_HALT_OFFSET__' -and
                            $null -ne $state.ActiveSourceUnit -and
                            $state.SourceUnitArtifacts.ContainsKey($state.ActiveSourceUnit) -and
                            $null -ne $state.SourceUnitArtifacts[$state.ActiveSourceUnit].CompilerHaltOffset) {
                            return [long]$state.SourceUnitArtifacts[$state.ActiveSourceUnit].CompilerHaltOffset
                        }
                        if ($state.Constants.ContainsKey($constantName)) {
                            if ($constantName -ceq 'SID' -and ($isCli -or $PhpDiagnostics) -and $state.ContainsKey('SessionSidDeprecated') -and [bool]$state['SessionSidDeprecated']) {
                                Write-PhpDiagnostic 8192 'Constant SID is deprecated since 8.4, as GET/POST sessions were deprecated'
                            }
                            if ($state.ConstantAttributes.ContainsKey($constantName)) {
                                Invoke-PhpDeprecatedAttributeEmit $state.ConstantAttributes[$constantName] $null ('Constant ' + $constantName) '' ('const:' + $constantName)
                            }
                            return (ConvertTo-PhpOwnedValue $state.Constants[$constantName])
                        }
                        if ($phpConstants.ContainsKey($constantName)) {
                            if ($constantName -ceq 'E_STRICT' -and ($isCli -or $PhpDiagnostics)) {
                                Write-PhpDiagnostic 8192 'Constant E_STRICT is deprecated since 8.4, the error level was removed'
                            }
                            if ($constantName -ceq 'MT_RAND_PHP' -and ($isCli -or $PhpDiagnostics)) {
                                Write-PhpDiagnostic 8192 'Constant MT_RAND_PHP is deprecated since 8.3, as it uses a biased non-standard variant of Mt19937'
                            }
                            if (($constantName -ceq 'FILTER_SANITIZE_STRING' -or $constantName -ceq 'FILTER_SANITIZE_STRIPPED') -and ($isCli -or $PhpDiagnostics)) {
                                Write-PhpDiagnostic 8192 ('Constant ' + $constantName + ' is deprecated since 8.1, use htmlspecialchars() instead')
                            }
                            if (($constantName -ceq 'ENCHANT_MYSPELL' -or $constantName -ceq 'ENCHANT_ISPELL') -and ($isCli -or $PhpDiagnostics)) {
                                Write-PhpDiagnostic 8192 ('Constant ' + $constantName + ' is deprecated since 8.0, as enchant_broker_get_dict_path() and enchant_broker_set_dict_path() are deprecated')
                            }
                            return (ConvertTo-PhpOwnedValue $phpConstants[$constantName])
                        }
                        if ($isCli -or $PhpDiagnostics) {
                            Throw-PhpError 'Error' ('Undefined constant "' + $constantName + '"') ("ALL PHP: Undefined constant '$constantName'")
                        }
                        return $node.Name
                    } finally {
                        if ($chgCnLine) { $state.Line = $prevCnLine }
                    }
                }
                'cast' { return (Convert-PhpCast (Invoke-PhpExpr $node.Arg) $node.Type) }
                'print_expr' { Write-PhpBytes (Invoke-PhpExpr $node.Arg); return [long]1 }
                'throw' {
                    Ensure-PhpPrelude
                    $thrownValue = Invoke-PhpExpr $node.Arg
                    if (-not (Is-PhpObject $thrownValue)) { Throw-PhpError 'Error' 'Can only throw objects' }
                    if (-not (Test-PhpInstanceOf $thrownValue.Class 'Throwable')) {
                        Throw-PhpError 'Error' 'Cannot throw objects that do not implement Throwable'
                    }
                    Throw-PhpObject $thrownValue
                }
                'closure' {
                    $cap=[System.Collections.Generic.Dictionary[string,object]]::new(
                        [System.StringComparer]::Ordinal)
                    if ($node.Arrow) {
                        if (-not $node.PSObject.Properties['_CachedArrowCaptures']) {
                            $capNames = Get-PhpArrowCapturedVariables $node.Expr $node.Params
                            $node | Add-Member -NotePropertyName _CachedArrowCaptures -NotePropertyValue $capNames -Force
                        }
                        foreach ($name in @($node._CachedArrowCaptures)) {
                            if ($state.Vars.ContainsKey($name)) {
                                $cap[$name]=Copy-PhpValue (Get-PhpVariableValue $name)
                            }
                        }
                    } else {
                        foreach ($capture in $node.Captures) {
                            if ((Test-PhpRawNameEqual $capture.Name 'this')) { continue }
                            if ($capture.ByRef) {
                                $cap[$capture.Name]=Get-PhpVariableCell $capture.Name
                            } else {
                                $cap[$capture.Name]=Copy-PhpValue (Get-PhpVariableValue $capture.Name)
                            }
                        }
                    }
                    $bound=$null
                    if (-not [bool]$node.Static -and $state.Vars.ContainsKey('this')) { $bound=Get-PhpVariableValue 'this' }
                    $clCalledCls = if ($state.ContainsKey('CalledClass') -and -not [string]::IsNullOrEmpty([string]$state['CalledClass'])) { [string]$state['CalledClass'] } elseif ($null -ne $bound) { [string]$bound.Class } else { [string]$state.ClassContext }
                    $clSrcPath = if ($node.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$node.SourcePath)) { [string]$node.SourcePath } else { [string]$state.ScriptName }
                    $clDefLine = if ($node.PSObject.Properties['DefinitionLine'] -and $null -ne $node.DefinitionLine) { [long]$node.DefinitionLine } else { [long]$state.Line }
                    $curScopeCall = if ($null -ne $state.CurrentCallable) { [string]$state.CurrentCallable } else { '' }
                    $clDisplayName = if ($curScopeCall.Length -gt 0 -and $curScopeCall -cne '{main}') {
                        if ($curScopeCall.StartsWith('{closure:', [System.StringComparison]::Ordinal)) {
                            '{closure:' + $curScopeCall + ':' + $clDefLine + '}'
                        } elseif ($curScopeCall.EndsWith('()', [System.StringComparison]::Ordinal)) {
                            '{closure:' + $curScopeCall + ':' + $clDefLine + '}'
                        } else {
                            '{closure:' + $curScopeCall + '():' + $clDefLine + '}'
                        }
                    } else {
                        '{closure:' + $clSrcPath + ':' + $clDefLine + '}'
                    }
                    if ($state.MemoryLimitBytes -ge 0) {
                        Add-PhpMemoryAllocation ([long](256 + ($cap.Count * 64)))
                    }
                    return (Register-PhpTrackedCallable ([pscustomobject]@{
                        PhpType='closure'; Id=(New-PhpObjectId); Definition=$node; DisplayName=$clDisplayName; Captures=$cap
                        BoundThis=$bound; ClassContext=$state.ClassContext; TraitContext=$state.TraitContext; CalledClass=$clCalledCls
                    }))
                }
                'first_class_function' {
                    $fnName = Resolve-PhpFunctionNodeName $node
                    $fnCanon = if ($state.Functions.ContainsKey($fnName)) { [string]$state.Functions[$fnName].Name } else { ConvertTo-PhpAsciiLower ([string]$fnName) }
                    if ($fnCanon -ceq 'die') { $fnCanon = 'exit' }
                    return (Register-PhpTrackedCallable ([pscustomobject]@{
                        PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='function'; Name=$fnCanon; ScopeClass=''; CalledClass=''
                    }))
                }
                'first_class_method' {
                    $object=Invoke-PhpExpr $node.Base
                    if ($node.NullSafe -and $null -eq $object) { return $null }
                    $methodName = Resolve-PhpMemberNodeName $node
                    if ($null -ne $object -and $object.PSObject.Properties['PhpType']) {
                        if ($object.PhpType -ceq 'closure' -and ($methodName -ieq '__invoke')) {
                            return (Register-PhpTrackedCallable ([pscustomobject]@{
                                PhpType='closure'; Id=(New-PhpObjectId); Definition=$object.Definition; Captures=$object.Captures
                                DisplayName=$(if($object.PSObject.Properties['DisplayName']){$object.DisplayName}else{$null})
                                BoundThis=$object.BoundThis; ClassContext=$object.ClassContext; TraitContext=$object.TraitContext
                            }))
                        }
                        if ($object.PhpType -ceq 'first_class_callable' -and ($methodName -ieq '__invoke')) {
                            return (Register-PhpTrackedCallable ([pscustomobject]@{
                                PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode=$object.Mode; Name=$object.Name
                                BoundThis=$(if($object.PSObject.Properties['BoundThis']){$object.BoundThis}else{$null})
                                Class=$(if($object.PSObject.Properties['Class']){$object.Class}else{''})
                                ScopeClass=$(if($object.PSObject.Properties['ScopeClass']){$object.ScopeClass}else{''})
                                CalledClass=$(if($object.PSObject.Properties['CalledClass']){$object.CalledClass}else{''})
                                MethodDef=$(if($object.PSObject.Properties['MethodDef']){$object.MethodDef}else{$null})
                                UseMagicCall=$(if($object.PSObject.Properties['UseMagicCall']){[bool]$object.UseMagicCall}else{$false})
                                UseMagicStatic=$(if($object.PSObject.Properties['UseMagicStatic']){[bool]$object.UseMagicStatic}else{$false})
                                IsTraitStatic=$(if($object.PSObject.Properties['IsTraitStatic']){[bool]$object.IsTraitStatic}else{$false})
                            }))
                        }
                    }
                    if (-not (Is-PhpObject $object)) {
                        $nonObjFccType = if ($object -is [bool]) { if ($object) { 'true' } else { 'false' } } else { Get-PhpBuiltinTypeName $object }
                        Throw-PhpError 'Error' ('Call to a member function ' + $methodName + '() on ' + $nonObjFccType) 'ALL PHP: First-class method callable requires object'
                    }
                    if ($object.Class -ceq 'stdClass') {
                        Throw-PhpError 'Error' ('Call to undefined method stdClass::' + $methodName + '()') "ALL PHP: Undefined method '$methodName'"
                    }
                    $m = Find-OptionalPhpMethodForScope $object.Class $methodName
                    $useMagicCall = $false
                    if ($null -eq $m) {
                        $magic = Find-OptionalPhpMethod $object.Class '__call'
                        if ($null -ne $magic) { $useMagicCall = $true }
                        else { Throw-PhpError 'Error' ('Call to undefined method ' + (Format-PhpClassDisplayName $object.Class) + '::' + $methodName + '()') "ALL PHP: Undefined method '$methodName'" }
                    } elseif (-not (Test-PhpVisibilityAllowed $m.Visibility $m.Owner 'method' $m.Name)) {
                        $magic = Find-OptionalPhpMethod $object.Class '__call'
                        if ($null -ne $magic) { $useMagicCall = $true }
                        else { Assert-PhpVisibility $m.Visibility $m.Owner 'method' $m.Name }
                    }
                    return (Register-PhpTrackedCallable ([pscustomobject]@{
                        PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='method'
                        Name=$(if (-not $useMagicCall -and $null -ne $m) { [string]$m.Name } else { $methodName })
                        BoundThis=$object
                        ScopeClass=$(if ($useMagicCall) { '' } elseif ($null -ne $m) { [string]$m.Owner } else { [string]$object.Class })
                        CalledClass=[string]$object.Class
                        MethodDef=$m
                        UseMagicCall=$useMagicCall
                    }))
                }
                'first_class_static' {
                    $klass=Resolve-PhpClassNode $node.Base
                    $methodName = Resolve-PhpMemberNodeName $node
                    if ($phpPreludeTriggers.Contains($klass)) { Ensure-PhpPrelude }
                    if ($klass -ine 'stdClass' -and -not $state.Classes.ContainsKey($klass) -and -not $state.Traits.ContainsKey($klass) -and -not $state.Interfaces.ContainsKey($klass)) {
                        [void](Invoke-PhpAutoload $klass)
                    }
                    if ($state.Traits.ContainsKey($klass)) {
                        $tmDef = $null
                        foreach ($tm in @($state.Traits[$klass].Methods)) {
                            if (Test-PhpNameEqual ([string]$tm.Name) $methodName) { $tmDef = $tm; break }
                        }
                        if ($null -eq $tmDef) {
                            Throw-PhpError 'Error' ('Call to undefined method ' + (Format-PhpClassDisplayName $klass) + '::' + $methodName + '()') "ALL PHP: Undefined static method '$methodName'"
                        }
                        Assert-PhpVisibility $tmDef.Visibility $klass 'method' $tmDef.Name
                        Write-PhpDiagnostic 8192 ('Calling static trait method ' + (Format-PhpClassDisplayName $klass) + '::' + $tmDef.Name + ' is deprecated, it should only be called on a class using the trait')
                        return (Register-PhpTrackedCallable ([pscustomobject]@{
                            PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='static'
                            Name=[string]$tmDef.Name; Class=$klass
                            ScopeClass=$klass; CalledClass=$klass; MethodDef=$tmDef; IsTraitStatic=$true
                        }))
                    }
                    if ($klass -ine 'stdClass' -and -not $state.Classes.ContainsKey($klass) -and -not $state.Interfaces.ContainsKey($klass)) {
                        Throw-PhpError 'Error' ('Class "' + (Format-PhpClassDisplayName $klass) + '" not found') "ALL PHP: Undefined class '$klass'"
                    }
                    $inConst = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
                    $m = Find-OptionalPhpMethodForScope $klass $methodName
                    $useMagicStatic = $false
                    if ($null -eq $m) {
                        $magic = Find-OptionalPhpMethod $klass '__callStatic'
                        if ($null -ne $magic) {
                            if ($inConst) {
                                Throw-PhpError 'Error' 'Creating a callable for the magic __callStatic() method is not supported in constant expressions'
                            }
                            $useMagicStatic = $true
                        } else {
                            Throw-PhpError 'Error' ('Call to undefined method ' + (Format-PhpClassDisplayName $klass) + '::' + $methodName + '()') "ALL PHP: Undefined static method '$methodName'"
                        }
                    } else {
                        if ([bool]$m.Abstract) {
                            Throw-PhpError 'Error' ('Cannot call abstract method ' + (Format-PhpClassDisplayName $m.Owner) + '::' + $m.Name + '()')
                        }
                        Assert-PhpVisibility $m.Visibility $m.Owner 'method' $m.Name
                        if (-not [bool]$m.Static) {
                            $hasCompatThis = $false
                            $curThisObj = $null
                            if (-not $inConst -and $state.Vars.ContainsKey('this')) {
                                $curThisObj = Get-PhpVariableValue 'this'
                                if ((Is-PhpObject $curThisObj) -and (Test-PhpInstanceOf $curThisObj.Class $klass)) { $hasCompatThis = $true }
                            }
                            if ($hasCompatThis) {
                                return (Register-PhpTrackedCallable ([pscustomobject]@{
                                    PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='method'
                                    Name=[string]$m.Name; BoundThis=$curThisObj
                                    ScopeClass=[string]$m.Owner; CalledClass=$klass; MethodDef=$m; UseMagicCall=$false
                                }))
                            }
                            Throw-PhpError 'Error' ('Non-static method ' + (Format-PhpClassDisplayName $m.Owner) + '::' + $m.Name + '() cannot be called statically')
                        }
                    }
                    return (Register-PhpTrackedCallable ([pscustomobject]@{
                        PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='static'
                        Name=$(if (-not $useMagicStatic -and $null -ne $m) { [string]$m.Name } else { $methodName })
                        Class=$klass
                        ScopeClass=$(if ($useMagicStatic) { '' } elseif ($null -ne $m) { [string]$m.Owner } else { $klass })
                        CalledClass=$klass
                        MethodDef=$m
                        UseMagicStatic=$useMagicStatic
                    }))
                }
                'first_class_invoke' {
                    $callable = if ($node.PSObject.Properties['AlreadyValidated'] -and [bool]$node.AlreadyValidated) {
                        Invoke-PhpExpr $node.Callee
                    } else {
                        Assert-PhpValueCallable (Invoke-PhpExpr $node.Callee)
                    }
                    if (Is-PhpBytes $callable) { $callable = Get-PhpHostText $callable }
                    $fccFwdCalled = ''
                    if ($null -ne $callable -and $callable.PSObject.Properties['PhpType'] -and $callable.PhpType -ceq 'forwarded_callable') {
                        $fccFwdCalled = [string]$callable.AllPhpForwardCalledClass
                        $callable = [string]$callable.Callable
                    }
                    if ($null -ne $callable -and $callable -is [string]) {
                        $split=$callable.IndexOf('::')
                        if ($split -gt 0) {
                            $scCls = $callable.Substring(0,$split); $scMem = $callable.Substring($split+2)
                            $scDef = Find-OptionalPhpMethodForScope $scCls $scMem
                            if ($null -ne $scDef -and -not [bool]$scDef.Static -and $state.Vars.ContainsKey('this')) {
                                $curFccThis = Get-PhpVariableValue 'this'
                                if ((Is-PhpObject $curFccThis) -and (Test-PhpInstanceOf $curFccThis.Class $scCls)) {
                                    $calledClsVal = if ($fccFwdCalled.Length -gt 0) { $fccFwdCalled } else { [string]$curFccThis.Class }
                                    return (Register-PhpTrackedCallable ([pscustomobject]@{ PhpType='first_class_callable'; Id=(New-PhpObjectId)
                                        Mode='method'; BoundThis=$curFccThis; Name=[string]$scDef.Name
                                        ScopeClass=[string]$scDef.Owner; CalledClass=$calledClsVal; MethodDef=$scDef }))
                                }
                            }
                            $calledStVal = if ($fccFwdCalled.Length -gt 0) { $fccFwdCalled } else { $scCls }
                            return (Register-PhpTrackedCallable ([pscustomobject]@{ PhpType='first_class_callable'; Id=(New-PhpObjectId)
                                Mode='static'; Class=$scCls; Name=$(if($null-ne$scDef){[string]$scDef.Name}else{$scMem})
                                ScopeClass=$(if($null-ne$scDef){[string]$scDef.Owner}else{$scCls}); CalledClass=$calledStVal; MethodDef=$scDef }))
                        }
                        $fnCanonInv = if ($state.Functions.ContainsKey($callable)) { [string]$state.Functions[$callable].Name } else { ConvertTo-PhpAsciiLower $callable }
                        return (Register-PhpTrackedCallable ([pscustomobject]@{
                            PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='function'; Name=$fnCanonInv; ScopeClass=''; CalledClass=''
                        }))
                    }
                    if (Is-PhpArray $callable) {
                        $arrFwdCalled = if ($callable.PSObject.Properties['AllPhpForwardCalledClass']) { [string]$callable.AllPhpForwardCalledClass } else { '' }
                        $target=Get-PhpArrayItem $callable ([long]0);$member=Get-PhpArrayItem $callable ([long]1)
                        if (Is-PhpStringValue $target) { $target=Get-PhpHostText $target }
                        if (Is-PhpStringValue $member) { $member=Get-PhpHostText $member }
                        if ($null -ne $target -and $target -is [pscustomobject] -and $target.PSObject.Properties['PhpType'] -and $target.PhpType -in @('closure','first_class_callable') -and (Test-PhpNameEqual ([string]$member) '__invoke')) {
                            return $target
                        }
                        if (Is-PhpObject $target) {
                            $amDef = Find-OptionalPhpMethodForScope $target.Class $member
                            return (Register-PhpTrackedCallable ([pscustomobject]@{ PhpType='first_class_callable'; Id=(New-PhpObjectId)
                                Mode='method'; BoundThis=$target; Name=$(if($null-ne$amDef){[string]$amDef.Name}else{$member})
                                ScopeClass=$(if($null-ne$amDef){[string]$amDef.Owner}else{[string]$target.Class}); CalledClass=[string]$target.Class; MethodDef=$amDef }))
                        }
                        $acCls = [string]$target
                        $acDef = Find-OptionalPhpMethodForScope $acCls $member
                        if ($null -ne $acDef -and -not [bool]$acDef.Static -and $state.Vars.ContainsKey('this')) {
                            $curArrFccThis = Get-PhpVariableValue 'this'
                            if ((Is-PhpObject $curArrFccThis) -and (Test-PhpInstanceOf $curArrFccThis.Class $acCls)) {
                                $arrCalledClsVal = if ($arrFwdCalled.Length -gt 0) { $arrFwdCalled } else { [string]$curArrFccThis.Class }
                                return (Register-PhpTrackedCallable ([pscustomobject]@{ PhpType='first_class_callable'; Id=(New-PhpObjectId)
                                    Mode='method'; BoundThis=$curArrFccThis; Name=[string]$acDef.Name
                                    ScopeClass=[string]$acDef.Owner; CalledClass=$arrCalledClsVal; MethodDef=$acDef }))
                            }
                        }
                        $arrStCalledCls = if ($arrFwdCalled.Length -gt 0) { $arrFwdCalled } else { $acCls }
                        return (Register-PhpTrackedCallable ([pscustomobject]@{ PhpType='first_class_callable'; Id=(New-PhpObjectId)
                            Mode='static'; Class=$acCls; Name=$(if($null-ne$acDef){[string]$acDef.Name}else{$member})
                            ScopeClass=$(if($null-ne$acDef){[string]$acDef.Owner}else{$acCls}); CalledClass=$arrStCalledCls; MethodDef=$acDef }))
                    }
                    if ($null -ne $callable -and $callable.PSObject.Properties['PhpType'] -and
                        $callable.PhpType -eq 'closure') { return $callable }
                    if ($null -ne $callable -and $callable.PSObject.Properties['PhpType'] -and
                        $callable.PhpType -eq 'first_class_callable') { return $callable }
                    if (Is-PhpObject $callable) {
                        $invDef = Find-OptionalPhpMethod $callable.Class '__invoke'
                        if ($null -eq $invDef) {
                            Throw-PhpError 'Error' ('Object of type ' + (Format-PhpClassDisplayName $callable.Class) + ' is not callable') 'ALL PHP: Value is not callable'
                        }
                        return (Register-PhpTrackedCallable ([pscustomobject]@{
                            PhpType='first_class_callable'; Id=(New-PhpObjectId); Mode='method'
                            Name='__invoke'; BoundThis=$callable; ScopeClass=[string]$invDef.Owner; CalledClass=[string]$callable.Class; MethodDef=$invDef
                        }))
                    }
                    Throw-PhpError 'Error' 'Value is not callable' 'ALL PHP: Value is not callable'
                }
                'invoke' {
                    $isDiscardedInvoke = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                    if ($isDiscardedInvoke) { $state['DiscardReturnTarget'] = $null }
                    $oldCallLine = $state.Line
                    if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) {
                        $state.Line = [long]$node.Line
                    }
                    try {
                    $rawCalleeVal = Invoke-PhpChainBaseExpr $node.Callee
                    if ([object]::ReferenceEquals($rawCalleeVal, $script:ALLPhpNullsafeSentinel)) {
                        return (Return-PhpNullsafeShortCircuit)
                    }
                    $prevInvNsD = [int]$state['NullsafeChainDepth']
                    $state['NullsafeChainDepth'] = 0
                    try {
                    $callee=Assert-PhpValueCallable $rawCalleeVal
                    if ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and
                        $callee.PhpType -ceq 'closure') {
                        $args=Evaluate-PhpUserArguments $node.Args $callee.Definition
                        $state['DiscardPendingCall'] = $isDiscardedInvoke
                        return (Invoke-PhpCallable $callee.Definition $args $callee.BoundThis '' $callee)
                    }
                    if ($null -ne $callee -and $callee.PSObject.Properties['PhpType'] -and
                        $callee.PhpType -eq 'first_class_callable') {
                        $savedInvFccCtx = $state.ClassContext
                        $savedInvFccCalled = $state['CalledClass']
                        $hasInvFccScope = ($callee.PSObject.Properties['ScopeClass'] -and -not [string]::IsNullOrEmpty([string]$callee.ScopeClass))
                        try {
                            if ($callee.PSObject.Properties['IsTraitStatic'] -and [bool]$callee.IsTraitStatic -and $null -ne $callee.MethodDef) {
                                $args=Evaluate-PhpUserArguments $node.Args $callee.MethodDef
                                $state['DiscardPendingCall'] = $isDiscardedInvoke
                                if ($hasInvFccScope) { $state.ClassContext = [string]$callee.ScopeClass; $state['CalledClass'] = [string]$callee.CalledClass }
                                return (Invoke-PhpCallable $callee.MethodDef $args $null ([string]$callee.Class))
                            }
                            if ($callee.Mode -eq 'function') {
                                if ($state.Functions.ContainsKey($callee.Name)) {
                                    $def=$state.Functions[$callee.Name]
                                    $args=Evaluate-PhpUserArguments $node.Args $def
                                    $state['DiscardPendingCall'] = $isDiscardedInvoke
                                    return (Invoke-PhpCallable $def $args $null)
                                }
                                $args=Evaluate-PhpBuiltinArguments $node.Args $callee.Name
                                $state['DiscardPendingCall'] = $isDiscardedInvoke
                                return (Invoke-PhpFunction $callee.Name $args)
                            }
                            if ($callee.Mode -eq 'method') {
                                $def=Find-OptionalPhpMethod $callee.BoundThis.Class $callee.Name
                                $args=Evaluate-PhpUserArguments $node.Args $def
                                $state['DiscardPendingCall'] = $isDiscardedInvoke
                                if ($hasInvFccScope) { $state.ClassContext = [string]$callee.ScopeClass; $state['CalledClass'] = [string]$callee.CalledClass }
                                return (Invoke-PhpMethod $callee.BoundThis $callee.Name $args)
                            }
                            if ($callee.Mode -eq 'static') {
                                $def=Find-OptionalPhpMethod $callee.Class $callee.Name
                                $args=Evaluate-PhpUserArguments $node.Args $def
                                $state['DiscardPendingCall'] = $isDiscardedInvoke
                                if ($hasInvFccScope) { $state.ClassContext = [string]$callee.ScopeClass; $state['CalledClass'] = [string]$callee.CalledClass }
                                return (Invoke-PhpStaticMethod $callee.Class $callee.Name $args)
                            }
                            throw 'ALL PHP: Unknown first-class callable kind'
                        } finally {
                            if ($hasInvFccScope) {
                                $state.ClassContext = $savedInvFccCtx
                                $state['CalledClass'] = $savedInvFccCalled
                            }
                        }
                    }
                    if (Is-PhpArray $callee) {
                        $definition=Get-PhpValueCallableDefinition $callee
                        $args=Evaluate-PhpUserArguments $node.Args $definition
                        $state['DiscardPendingCall'] = $isDiscardedInvoke
                        return (Invoke-PhpValueCallable $callee $args)
                    }
                    if (Is-PhpObject $callee) {
                        $magic=Find-OptionalPhpMethod $callee.Class '__invoke'
                        if ($null -eq $magic) { throw 'ALL PHP: Object is not callable' }
                        $args=Evaluate-PhpUserArguments $node.Args $magic
                        $state['DiscardPendingCall'] = $isDiscardedInvoke
                        return (Invoke-PhpCallable $magic $args $callee $magic.Owner)
                    }
                    if ($callee -is [string]) {
                        $invokeColonSplit = $callee.IndexOf('::')
                        if ($invokeColonSplit -ge 0) {
                            $invClsPart = $callee.Substring(0, $invokeColonSplit)
                            $invMethPart = $callee.Substring($invokeColonSplit + 2)
                            $invDef = Find-OptionalPhpMethod $invClsPart $invMethPart
                            $args = Evaluate-PhpUserArguments $node.Args $invDef
                            $state['DiscardPendingCall'] = $isDiscardedInvoke
                            return (Invoke-PhpStaticMethod $invClsPart $invMethPart $args)
                        }
                        if ($state.Functions.ContainsKey($callee)) {
                            $args=Evaluate-PhpUserArguments $node.Args $state.Functions[$callee]
                            $state['DiscardPendingCall'] = $isDiscardedInvoke
                            return (Invoke-PhpCallable $state.Functions[$callee] $args $null)
                        }
                        Assert-PhpNotDynamicScopeFunc $callee
                        $args=Evaluate-PhpBuiltinArguments $node.Args $callee
                        $state['DiscardPendingCall'] = $isDiscardedInvoke
                        return (Invoke-PhpFunction $callee $args)
                    }
                    throw 'ALL PHP: Value is not callable'
                    } finally {
                        $state['NullsafeChainDepth'] = $prevInvNsD
                    }
                    } finally {
                        $state['DiscardPendingCall'] = $false
                        $state.Line = $oldCallLine
                    }
                }
                'static_property' { return (Get-LValue $node) }
                'class_const' {
                    $prevCcLine = $state.Line
                    $chgCcLine = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'] -and $node.PSObject.Properties['Line'] -and [long]$node.Line -gt 0)
                    if ($chgCcLine) { $state.Line = [long]$node.Line }
                    try {
                        $rawBase = if ($node.Base.Kind -ceq 'class_name') { [string]$node.Base.Name } else { '' }
                        if ($null -ne $node.Base -and $node.Base.Kind -cne 'class_name') {
                            $ccBaseVal = Invoke-PhpChainBaseExpr $node.Base
                            if ([object]::ReferenceEquals($ccBaseVal, $script:ALLPhpNullsafeSentinel)) { return (Return-PhpNullsafeShortCircuit) }
                            if ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr -and -not (Is-PhpObject $ccBaseVal) -and -not (Is-PhpStringValue $ccBaseVal)) {
                                Throw-PhpError 'Error' 'Class name must be a valid object or a string' "ALL PHP: Invalid class reference"
                            }
                        }
                        $prevCcNsD = [int]$state['NullsafeChainDepth']
                        $state['NullsafeChainDepth'] = 0
                        try {
                            if ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr) {
                                $rawCcName = Invoke-PhpExpr $node.NameExpr
                                if (Is-PhpRefCell $rawCcName) { $rawCcName = $rawCcName.Value }
                                if (-not (Is-PhpStringValue $rawCcName)) {
                                    if ($node.Base.Kind -ceq 'class_name') {
                                        $chkClsName = Resolve-PhpClass ([string]$node.Base.Name) $false
                                        if ($phpPreludeTriggers.Contains($chkClsName)) { Ensure-PhpPrelude }
                                        if ($chkClsName -ine 'stdClass' -and -not $state.Classes.ContainsKey($chkClsName) -and -not $state.Interfaces.ContainsKey($chkClsName) -and -not $state.Traits.ContainsKey($chkClsName)) {
                                            [void](Invoke-PhpAutoload $chkClsName)
                                        }
                                        if ($chkClsName -ine 'stdClass' -and -not $state.Classes.ContainsKey($chkClsName) -and -not $state.Interfaces.ContainsKey($chkClsName) -and -not $state.Traits.ContainsKey($chkClsName)) {
                                            Throw-PhpError 'Error' ('Class "' + (Format-PhpClassDisplayName $chkClsName) + '" not found') "ALL PHP: Undefined class '$chkClsName'"
                                        }
                                    }
                                    Throw-PhpError 'Error' ('Cannot use value of type ' + (Get-PhpBuiltinTypeName $rawCcName) + ' as class constant name')
                                }
                                $cConstName = To-PhpText $rawCcName
                            } else {
                                $cConstName = [string]$node.Name
                            }
                            if ($null -ne $node.Base -and $node.Base.Kind -cne 'class_name' -and (Test-PhpNameEqual $cConstName 'class')) {
                                if (Is-PhpObject $ccBaseVal) { return (To-PhpBytes ([string]$ccBaseVal.Class)) }
                                if (Is-PhpStringValue $ccBaseVal) { return (To-PhpBytes ((Get-PhpHostText $ccBaseVal).TrimStart('\'))) }
                                $ccBadType = Get-PhpBuiltinTypeName $ccBaseVal
                                Throw-PhpError 'TypeError' ('Cannot use "::class" on ' + $ccBadType) 'ALL PHP: Cannot use ::class on non-object'
                            }
                            $isClassNameConst = (Test-PhpNameEqual $cConstName 'class')
                            $klass = if ($null -ne $node.Base -and $node.Base.Kind -cne 'class_name') { Resolve-PhpClassRef $ccBaseVal } else { Resolve-PhpClass ([string]$node.Base.Name) $isClassNameConst }
                            if ($state.Traits.ContainsKey($klass) -and $rawBase -ceq 'self' -and -not (Test-PhpNameEqual $cConstName 'class')) {
                                Throw-PhpError 'Error' ('Undefined constant self::' + $cConstName) "ALL PHP: Undefined class constant '$cConstName'"
                            }
                            $rawRefLabel = if (-not [string]::IsNullOrEmpty($rawBase)) { $rawBase + '::' + $cConstName } else { '' }
                            return (Get-PhpClassConstant $klass $cConstName $rawRefLabel)
                        } finally {
                            $state['NullsafeChainDepth'] = $prevCcNsD
                        }
                    } finally {
                        if ($chgCcLine) { $state.Line = $prevCcLine }
                    }
                }
                'static_method' {
                    $isDiscardedStatic = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                    if ($isDiscardedStatic) { $state['DiscardReturnTarget'] = $null }
                    $oldCallLine = $state.Line
                    if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) {
                        $state.Line = [long]$node.Line
                    }
                    try {
                    if ($null -ne $node.Base -and $node.Base.Kind -cne 'class_name') {
                        $smBaseVal = Invoke-PhpChainBaseExpr $node.Base
                        if ([object]::ReferenceEquals($smBaseVal, $script:ALLPhpNullsafeSentinel)) { return (Return-PhpNullsafeShortCircuit) }
                    }
                    $prevSmNsD = [int]$state['NullsafeChainDepth']
                    $state['NullsafeChainDepth'] = 0
                    try {
                    $klass = if ($null -ne $node.Base -and $node.Base.Kind -cne 'class_name') { Resolve-PhpClassRef $smBaseVal } else { Resolve-PhpClass ([string]$node.Base.Name) }
                    if ($state.Classes.ContainsKey($klass)) { $klass = [string]$state.Classes[$klass].Name }
                    if ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr) {
                        $rawSmName = Invoke-PhpExpr $node.NameExpr
                        if (-not (Is-PhpStringValue $rawSmName)) { Throw-PhpError 'Error' 'Method name must be a string' }
                        $methodName = To-PhpText $rawSmName
                        $smNulIdx = $methodName.IndexOf([char]0)
                        if ($smNulIdx -ge 0) { $methodName = $methodName.Substring(0, $smNulIdx) }
                    } else {
                        $methodName = [string]$node.Name
                    }
                    if (Test-PhpNameEqual $klass 'Closure') {
                        if (Test-PhpNameEqual $methodName 'bind') {
                            $bindArgs = @()
                            foreach ($argNode in $node.Args) { $bindArgs += ,(Invoke-PhpExpr $argNode) }
                            if ($bindArgs.Count -lt 2 -or $bindArgs.Count -gt 3) {
                                Throw-PhpError 'ArgumentCountError' ('Closure::bind() expects between 2 and 3 arguments, ' + $bindArgs.Count + ' given')
                            }
                            $clArg = $bindArgs[0]
                            if ($null -eq $clArg -or -not $clArg.PSObject.Properties['PhpType'] -or $clArg.PhpType -notin @('closure','first_class_callable')) {
                                Throw-PhpError 'TypeError' ('Closure::bind(): Argument #1 ($closure) must be of type Closure, ' + (Get-PhpBuiltinTypeName $clArg) + ' given')
                            }
                            return (Invoke-PhpClosureRebind $clArg $bindArgs[1] ($bindArgs.Count -ge 3) $(if ($bindArgs.Count -ge 3) { $bindArgs[2] } else { $null }) 'Closure::bind')
                        }
                        if (Test-PhpNameEqual $methodName 'fromCallable') {
                            $fcArgs = @()
                            foreach ($argNode in $node.Args) { $fcArgs += ,(Invoke-PhpExpr $argNode) }
                            if ($fcArgs.Count -ne 1) {
                                Throw-PhpError 'ArgumentCountError' ('Closure::fromCallable() expects exactly 1 argument, ' + $fcArgs.Count + ' given')
                            }
                            $cbVal = Assert-PhpValueCallable $fcArgs[0] 'Closure::fromCallable'
                            if ($null -ne $cbVal -and $cbVal.PSObject.Properties['PhpType'] -and $cbVal.PhpType -in @('closure','first_class_callable')) {
                                return $cbVal
                            }
                            return (Invoke-PhpExpr ([pscustomobject]@{ Kind='first_class_invoke'; AlreadyValidated=$true; Callee=[pscustomobject]@{ Kind='literal'; Value=$cbVal } }))
                        }
                    }
                    if ($state.Classes.ContainsKey($klass) -and
                        $state.Classes[$klass].PSObject.Properties['Enum'] -and
                        $state.Classes[$klass].Enum) {
                        $enum=$state.Classes[$klass]
                        if ((Test-PhpNameEqual $methodName 'cases')) {
                            if ($node.Args.Count -ne 0) { throw 'ALL PHP: cases() takes no arguments' }
                            Ensure-PhpEnumCasesInitialized $enum
                            $result=New-PhpArray
                            foreach ($item in $enum.EnumCases) {
                                Ensure-PhpEnumCaseId $item
                                Set-PhpArrayItem $result $null $item $true
                            }
                            return $result
                        }
                        if ((Test-PhpNameIn $methodName @('from','tryFrom'))) {
                            if ($null -eq $enum.BackingType) {
                                throw 'ALL PHP: Unit enums have no from() or tryFrom()'
                            }
                            if ($node.Args.Count -ne 1) {
                                throw 'ALL PHP: Enum from() requires one argument'
                            }
                            $enumMethod=if(Test-PhpNameEqual $methodName 'tryFrom'){'tryFrom'}else{'from'}
                            $needle=ConvertTo-PhpWeakEnumArgument (Invoke-PhpExpr $node.Args[0]) $enum $enumMethod
                            Ensure-PhpEnumCasesInitialized $enum
                            foreach ($item in $enum.EnumCases) {
                                if ($enum.BackingType -eq 'string' -and (Is-PhpStringValue $needle) -and
                                    (To-PhpBytes $item.Props['value']).Equals((To-PhpBytes $needle))) { Ensure-PhpEnumCaseId $item; return $item }
                                if ($enum.BackingType -eq 'int' -and $needle -is [long] -and
                                    $item.Props['value'] -eq $needle) { Ensure-PhpEnumCaseId $item; return $item }
                            }
                            if ((Test-PhpRawNameEqual $enumMethod 'tryFrom')) { return $null }
                            $message=[AllPhp.ByteValues.PhpByteBuilder]::new()
                            if(Is-PhpStringValue $needle) { $message.AppendUtf8('"');$message.Append((Get-PhpEnumBadStringBytes $needle));$message.AppendUtf8('"') }
                            else { $message.Append((To-PhpBytes $needle)) }
                            $message.AppendUtf8(' is not a valid backing value for enum '+$enum.Name)
                            Throw-PhpError 'ValueError' ($message.ToPhpBytes()) 'ALL PHP: ValueError: invalid backing value for enum'
                        }
                    }
                    $isForwardingStatic = ($node.Base.Kind -ceq 'class_name' -and $node.Base.Name -in @('self','parent','static'))
                    $fwdCalledCls = if ($isForwardingStatic -and $state.ContainsKey('CalledClass') -and -not [string]::IsNullOrEmpty([string]$state['CalledClass'])) { [string]$state['CalledClass'] } else { $klass }
                    if ($state.Interfaces.ContainsKey($klass)) {
                        $ifObjSite = $state.Interfaces[$klass]
                        $ifStaticName = [string]$ifObjSite.Name
                        foreach ($ifChainEntry in (Get-PhpInterfaceChain $ifStaticName)) {
                            if ($ifChainEntry.Methods.ContainsKey($methodName) -or $ifChainEntry.Methods.ContainsKey('__callStatic')) {
                                Throw-PhpError 'Error' ('Cannot call abstract method ' + (Format-PhpClassDisplayName $ifStaticName) + '::' + $methodName + '()') 'ALL PHP: Cannot invoke an abstract method'
                            }
                        }
                        Throw-PhpError 'Error' ('Call to undefined method ' + (Format-PhpClassDisplayName $ifStaticName) + '::' + $methodName + '()') "ALL PHP: Undefined method '$methodName'"
                    }
                    if ($state.Traits.ContainsKey($klass)) {
                        $trStaticObj = $state.Traits[$klass]
                        $trStaticName = [string]$trStaticObj.Name
                        $trStaticM = $null
                        foreach ($tm in @($trStaticObj.Methods)) {
                            if (Test-PhpNameEqual ([string]$tm.Name) $methodName) { $trStaticM = $tm; break }
                        }
                        if ($null -ne $trStaticM) {
                            if ([bool]$trStaticM.Abstract) {
                                Throw-PhpError 'Error' ('Cannot call abstract method ' + (Format-PhpClassDisplayName $trStaticName) + '::' + $trStaticM.Name + '()') 'ALL PHP: Cannot invoke an abstract method'
                            }
                            Assert-PhpVisibility $trStaticM.Visibility $trStaticName 'method' $trStaticM.Name
                            Write-PhpDiagnostic 8192 ('Calling static trait method ' + (Format-PhpClassDisplayName $trStaticName) + '::' + $trStaticM.Name + ' is deprecated, it should only be called on a class using the trait')
                            $args = Evaluate-PhpUserArguments $node.Args $trStaticM
                            $state['DiscardPendingCall'] = $isDiscardedStatic
                            $trStaticRecv = if ($trStaticM.Static) { $null } elseif ($state.Vars.ContainsKey('this')) { Get-PhpVariableValue 'this' } else { $null }
                            if (-not $trStaticM.Static -and -not (Is-PhpObject $trStaticRecv)) {
                                Throw-PhpError 'Error' ('Non-static method ' + (Format-PhpClassDisplayName $trStaticName) + '::' + $trStaticM.Name + '() cannot be called statically') 'ALL PHP: Non-static method cannot be called statically'
                            }
                            return (Invoke-PhpCallable $trStaticM $args $trStaticRecv $trStaticName $null $false (Get-PhpDirectCallPolicy) 'Only variables should be assigned by reference' $false $trStaticName)
                        }
                        $trMagic = $null
                        foreach ($tm in @($trStaticObj.Methods)) {
                            if (Test-PhpNameEqual ([string]$tm.Name) '__callStatic') { $trMagic = $tm; break }
                        }
                        if ($null -ne $trMagic) {
                            Write-PhpDiagnostic 8192 ('Calling static trait method ' + (Format-PhpClassDisplayName $trStaticName) + '::' + $methodName + ' is deprecated, it should only be called on a class using the trait')
                            $collected = ConvertTo-PhpCallCollectedArray $node.Args
                            $state['DiscardPendingCall'] = $isDiscardedStatic
                            $magicStaticLabel = 'method ' + (Format-PhpClassDisplayName $trStaticName) + '::' + $methodName + '()'
                            return (Invoke-PhpCallable $trMagic @((To-PhpBytes $methodName), $collected) $null $trStaticName $null $false (Get-PhpDirectCallPolicy) 'Only variables should be assigned by reference' $false $trStaticName $magicStaticLabel)
                        }
                        Throw-PhpError 'Error' ('Call to undefined method ' + (Format-PhpClassDisplayName $trStaticName) + '::' + $methodName + '()') "ALL PHP: Undefined method '$methodName'"
                    }
                    $def=Find-OptionalPhpMethodForScope $klass $methodName
                    if ($null -eq $def) { $def = Find-OptionalPhpMethod $klass $methodName }
                    if ($null -eq $def -and (Test-PhpNameEqual $methodName '__construct')) {
                        Throw-PhpError 'Error' 'Cannot call constructor'
                    }
                    if ($null -ne $def -and -not (Test-PhpVisibilityAllowed $def.Visibility $def.Owner 'method' $def.Name)) {
                        if ($def.Name -ine '__construct') {
                            $hasInstCallStaticSite = $false
                            if ($state.Vars.ContainsKey('this')) {
                                $curThisSite = Get-PhpVariableValue 'this'
                                if ((Is-PhpObject $curThisSite) -and (Test-PhpInstanceOf $curThisSite.Class $klass) -and $null -ne (Find-OptionalPhpMethod $curThisSite.Class '__call')) {
                                    $hasInstCallStaticSite = $true
                                }
                            }
                            if ($hasInstCallStaticSite -or $null -ne (Find-OptionalPhpMethod $klass '__callStatic')) { $def = $null }
                        }
                    }
                    if ($null -ne $def) {
                        if ([bool]$def.Abstract) {
                            Throw-PhpError 'Error' ('Cannot call abstract method ' + (Format-PhpClassDisplayName $def.Owner) + '::' + $def.Name + '()') 'ALL PHP: Cannot invoke an abstract method'
                        }
                        $args=Evaluate-PhpUserArguments $node.Args $def
                        $state['DiscardPendingCall'] = $isDiscardedStatic
                        return (Invoke-PhpStaticMethod $klass $methodName $args $null $fwdCalledCls)
                    }
                    if ($state.Vars.ContainsKey('this')) {
                        $curThisSite = Get-PhpVariableValue 'this'
                        if ((Is-PhpObject $curThisSite) -and (Test-PhpInstanceOf $curThisSite.Class $klass)) {
                            $instCallSite = Find-OptionalPhpMethod $curThisSite.Class '__call'
                            if ($null -ne $instCallSite) {
                                $collected=ConvertTo-PhpCallCollectedArray $node.Args
                                $state['DiscardPendingCall'] = $isDiscardedStatic
                                $magicSiteLabel = 'method ' + (Format-PhpClassDisplayName $klass) + '::' + $methodName + '()'
                                return (Invoke-PhpCallable $instCallSite @((To-PhpBytes $methodName), $collected) $curThisSite $instCallSite.Owner $null $false (Get-PhpDirectCallPolicy) 'Only variables should be assigned by reference' $false $fwdCalledCls $magicSiteLabel)
                            }
                        }
                    }
                    $magic=Find-OptionalPhpMethod $klass '__callStatic'
                    if ($null -eq $magic) {
                        Throw-PhpError 'Error' ('Call to undefined method ' + (Format-PhpClassDisplayName $klass) + '::' + $methodName + '()') "ALL PHP: Undefined method '$methodName'"
                    }
                    if ([bool]$magic.Abstract) {
                        Throw-PhpError 'Error' ('Cannot call abstract method ' + (Format-PhpClassDisplayName $klass) + '::' + $methodName + '()') 'ALL PHP: Cannot invoke an abstract method'
                    }
                    $collected=ConvertTo-PhpCallCollectedArray $node.Args
                    $state['DiscardPendingCall'] = $isDiscardedStatic
                    $state['DiscardMagicMethodName'] = $methodName
                    return (Invoke-PhpStaticMethod $klass '__callStatic' @($methodName,$collected) $null $fwdCalledCls)
                    } finally {
                        $state['NullsafeChainDepth'] = $prevSmNsD
                    }
                    } finally {
                        $state['DiscardPendingCall'] = $false
                        $state.Line = $oldCallLine
                    }
                }
                'clone' {
                    $original=Invoke-PhpExpr $node.Arg
                    if (-not (Is-PhpObject $original) -and -not $isCli -and -not $PhpDiagnostics) { throw 'ALL PHP: Cannot clone non-object' }
                    if ((Is-PhpObject $original) -and $original.PSObject.Properties['EnumCase'] -and -not $isCli -and -not $PhpDiagnostics) {
                        throw 'ALL PHP: Trying to clone an uncloneable object of class enum'
                    }
                    return (Invoke-PhpCloneOperation $original $false $null $false)
                }
                'update' {
                    $updTarget = $node.Target
                    if ($updTarget.Kind -ceq 'dynamic_variable') {
                        $dvNameUpd = Resolve-PhpDynamicVariableName $updTarget
                        $updTarget = [pscustomobject]@{ Kind='dynamic_variable'; NameExpr=[pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes $dvNameUpd) } }
                    }
                    if ($updTarget.Kind -ceq 'variable' -and $updTarget.Name -cne 'this' -and $updTarget.Name -cnotin @('GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and $state.Vars.ContainsKey($updTarget.Name)) {
                        $uCur = $state.Vars[$updTarget.Name]
                        if ($uCur -is [long]) {
                            if ($node.Op -ceq '++' -and $uCur -lt [long]::MaxValue) {
                                $uNext = [long]($uCur + 1)
                                $state.Vars[$updTarget.Name] = $uNext
                                if ($node.Prefix) { return $uNext }
                                return $uCur
                            } elseif ($node.Op -ceq '--' -and $uCur -gt [long]::MinValue) {
                                $uNext = [long]($uCur - 1)
                                $state.Vars[$updTarget.Name] = $uNext
                                if ($node.Prefix) { return $uNext }
                                return $uCur
                            }
                        }
                    }
                    if ($updTarget.Kind -ceq 'static_property') {
                        $sKlass = Resolve-PhpClassNode $updTarget.Base
                        $sPropName = Resolve-PhpMemberNodeName $updTarget
                        $sProp = Find-PhpProperty $sKlass $sPropName $true
                        if ($null -ne $sProp) {
                            Ensure-PhpClassStaticsInitialized ([string]$sProp.Owner)
                            Assert-PhpVisibility $sProp.Visibility $sProp.Owner 'property' $sPropName $sKlass $true
                            Assert-PhpSetVisibility $sProp 'indirect'
                        }
                        $updTarget = [pscustomobject]@{ Kind='static_property'; Base=[pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes $sKlass) }; Name=$sPropName }
                    } elseif ($updTarget.Kind -ceq 'property') {
                        $pBase = Resolve-PhpPropertyWriteBase $updTarget.Base $false
                        Assert-PhpNotIncompleteObject $pBase 'modify a property on'
                        $pName = Resolve-PhpMemberNodeName $updTarget
                        if (-not (Is-PhpObject $pBase)) {
                            if ($null -ne $pBase -and $pBase -is [pscustomobject] -and $pBase.PSObject.Properties['PhpType'] -and $pBase.PhpType -in @('closure','first_class_callable')) {
                                Throw-PhpError 'Error' ('Cannot create dynamic property Closure::$' + $pName) 'ALL PHP: Cannot create dynamic property on Closure'
                            }
                            Throw-PhpError 'Error' ('Attempt to increment/decrement property "' + $pName + '" on ' + (Get-PhpStrictUnionActualType $pBase)) 'ALL PHP: Property increment/decrement requires object'
                        }
                        $updDynEmitted = $false
                        if ((Is-PhpObject $pBase) -and $pBase.Class -ne 'stdClass' -and $null -eq (Find-PhpPropertyForScope $pBase.Class $pName $false) -and $null -eq (Find-OptionalPhpMethod $pBase.Class '__get') -and $null -eq (Find-OptionalPhpMethod $pBase.Class '__set')) {
                            Invoke-PhpDynamicPropCreateDeprecationIfNeeded $pBase $pName
                            $updDynEmitted = $true
                        }
                        $updTarget = [pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$pBase }; Name=$pName; NullSafe=[bool]$updTarget.NullSafe; DynamicDeprecationEmitted=$updDynEmitted }
                    } elseif ($updTarget.Kind -ceq 'index') {
                        if ($null -ne $updTarget.Key -and (Test-PhpHasTemporaryValueRoot $updTarget.Base)) {
                            $refRootCellUpd = $null
                            $rewrittenTempBase = $updTarget.Base
                            if ($updTarget.Base.Kind -ceq 'call') {
                                $cNameU = Resolve-PhpFunctionNodeName $updTarget.Base
                                $cDefU = if ($state.Functions.ContainsKey($cNameU)) { $state.Functions[$cNameU] } else { $null }
                                if ($null -ne $cDefU -and $cDefU.PSObject.Properties['ReturnByRef'] -and [bool]$cDefU.ReturnByRef) {
                                    $refRootCellUpd = Invoke-PhpReferenceCall $updTarget.Base $null 'Indirect modification has no effect'
                                }
                            } elseif ($updTarget.Base.Kind -ceq 'method') {
                                $mRecvU = Invoke-PhpExpr $updTarget.Base.Base
                                $mNameU = Resolve-PhpMemberNodeName $updTarget.Base
                                $mDefU = if (Is-PhpObject $mRecvU) { Find-OptionalPhpMethod $mRecvU.Class $mNameU } else { $null }
                                $mCallNodeU = [pscustomobject]@{ Kind='method'; Base=[pscustomobject]@{ Kind='literal'; Value=$mRecvU }; Name=$mNameU; Args=$updTarget.Base.Args; NullSafe=[bool]$updTarget.Base.NullSafe; Line=$updTarget.Base.Line }
                                if ($null -ne $mDefU -and $mDefU.PSObject.Properties['ReturnByRef'] -and [bool]$mDefU.ReturnByRef) {
                                    $refRootCellUpd = Invoke-PhpReferenceCall $mCallNodeU $null 'Indirect modification has no effect'
                                } else {
                                    $rewrittenTempBase = $mCallNodeU
                                }
                            } elseif ($updTarget.Base.Kind -ceq 'static_method') {
                                $smClsU = Resolve-PhpClassNode $updTarget.Base.Base
                                $smNameU = Resolve-PhpMemberNodeName $updTarget.Base
                                $smDefU = Find-OptionalPhpMethod $smClsU $smNameU
                                if ($null -ne $smDefU -and $smDefU.PSObject.Properties['ReturnByRef'] -and [bool]$smDefU.ReturnByRef) {
                                    $refRootCellUpd = Invoke-PhpReferenceCall $updTarget.Base $null 'Indirect modification has no effect'
                                }
                            }
                            if ($null -ne $refRootCellUpd) {
                                $uKeyRef = Invoke-PhpExpr $updTarget.Key
                                $updTarget = [pscustomobject]@{
                                    Kind='index'
                                    Base=[pscustomobject]@{ Kind='refcell_target'; Cell=$refRootCellUpd }
                                    Key=[pscustomobject]@{ Kind='literal'; Value=$uKeyRef }
                                }
                                if ($null -eq $refRootCellUpd.Value -or ($refRootCellUpd.Value -is [bool] -and -not $refRootCellUpd.Value)) {
                                    if ($refRootCellUpd.Value -is [bool]) { Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated' }
                                    Set-PhpRefCellValue $refRootCellUpd (New-PhpArray) ([bool](Get-PhpDirectCallPolicy).ArgumentStrict) 'property_ref_auto_array'
                                }
                                $before = Get-LValue $updTarget
                                $after = Step-PhpIncrementDecrement $before $node.Op
                                Set-LValue $updTarget $after '='
                                if ($node.Prefix) { return $after }
                                return $before
                            }
                            $tmpUpd = Resolve-PhpTempIndexChainForRW $rewrittenTempBase
                            if ($tmpUpd.Handled) {
                                $uKey = Invoke-PhpExpr $updTarget.Key
                                $updTarget = [pscustomobject]@{
                                    Kind='index'
                                    Base=[pscustomobject]@{ Kind='literal'; Value=$tmpUpd.BaseValue; IsTemporary=$true }
                                    Key=[pscustomobject]@{ Kind='literal'; Value=$uKey }
                                }
                                $uBase = $tmpUpd.BaseValue
                                $before = Get-LValue $updTarget
                                $after = Step-PhpIncrementDecrement $before $node.Op
                                if ($node.Prefix) { return $after }
                                return $before
                            }
                            if (Is-PhpStringValue $tmpUpd.BaseValue) {
                                if ($null -eq $updTarget.Key) { Throw-PhpError 'Error' '[] operator not supported for strings' }
                                [void](ConvertTo-PhpStringOffset (Invoke-PhpExpr $updTarget.Key))
                                Throw-PhpError 'Error' 'Cannot increment/decrement string offsets'
                            }
                        }
                        $uBase = Invoke-PhpExpr $updTarget.Base
                        if (Is-PhpStringValue $uBase) {
                            if ($null -eq $updTarget.Key) { Throw-PhpError 'Error' '[] operator not supported for strings' }
                            [void](ConvertTo-PhpStringOffset (Invoke-PhpExpr $updTarget.Key))
                            Throw-PhpError 'Error' 'Cannot increment/decrement string offsets'
                        }
                        if ($null -eq $updTarget.Key) {
                            if (Is-PhpStringValue $uBase) { Throw-PhpError 'Error' '[] operator not supported for strings' }
                            if (Is-PhpArray $uBase) {
                                $appUKey = Allocate-PhpAppendKey $uBase
                                $uAppValKey = Get-PhpKeyValue $appUKey
                                $before = $null
                                $after = Step-PhpIncrementDecrement $before $node.Op
                                Set-PhpArrayItem $uBase $uAppValKey $after $false
                                if ($node.Prefix) { return $after }
                                return $before
                            }
                            if ($null -eq $uBase -or ($uBase -is [bool] -and -not $uBase)) {
                                if ($uBase -is [bool]) { Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated' }
                                $before = $null
                                $after = Step-PhpIncrementDecrement $before $node.Op
                                $uEmptyTarget = [pscustomobject]@{ Kind='index'; Base=$updTarget.Base; Key=$null }
                                Set-LValue $uEmptyTarget $after '='
                                if ($node.Prefix) { return $after }
                                return $before
                            }
                        }
                        $uKey = if ($null -eq $updTarget.Key) { $null } else { Invoke-PhpExpr $updTarget.Key }
                        if ((Is-PhpObject $uBase) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $uBase.Class 'ArrayAccess')) {
                            $ogMethod = Find-OptionalPhpMethod $uBase.Class 'offsetGet'
                            if ($null -ne $ogMethod -and $ogMethod.PSObject.Properties['ReturnByRef'] -and [bool]$ogMethod.ReturnByRef) {
                                $uCell = Invoke-PhpCallable $ogMethod @($uKey) $uBase $ogMethod.Owner $null $true
                                $before = $uCell.Value
                                if ($before -is [long] -and (($node.Op -ceq '++' -and $before -eq [long]::MaxValue) -or ($node.Op -ceq '--' -and $before -eq [long]::MinValue))) {
                                    Assert-PhpRefCellIncDecOverflow $uCell $node.Op
                                }
                                $after = Step-PhpIncrementDecrement $before $node.Op
                                Set-PhpRefCellValue $uCell $after
                                if ($node.Prefix) { return $after }
                                return $before
                            }
                            $before = Invoke-PhpMethod $uBase 'offsetGet' @($uKey)
                            Write-PhpDiagnostic 8 ('Indirect modification of overloaded element of ' + (Format-PhpClassDisplayName $uBase.Class) + ' has no effect')
                            $after = Step-PhpIncrementDecrement $before $node.Op
                            if ($node.Prefix) { return $after }
                            return $before
                        }
                        if ($null -ne $updTarget.Key -and (Is-PhpArray $uBase) -and $null -ne $uKey -and $uKey -is [pscustomobject] -and (($uKey.PSObject.Properties['IsPhpResource'] -and [bool]$uKey.IsPhpResource) -or ($uKey.PSObject.Properties['PhpType'] -and $uKey.PhpType -ceq 'resource'))) {
                            $uKey = Get-PhpKeyValue (To-PhpKey $uKey)
                        }
                        $updTarget = [pscustomobject]@{
                            Kind='index'
                            Base=$(if ($updTarget.Base.Kind -in @('variable','dynamic_variable','index','property','static_property')) { $updTarget.Base } else { [pscustomobject]@{ Kind='literal'; Value=$uBase } })
                            Key=$(if ($null -eq $updTarget.Key) { $null } else { [pscustomobject]@{ Kind='literal'; Value=$uKey } })
                        }
                    }
                    $before = Get-LValue $updTarget
                    if ($before -is [long] -and (($node.Op -ceq '++' -and $before -eq [long]::MaxValue) -or ($node.Op -ceq '--' -and $before -eq [long]::MinValue))) {
                        Assert-PhpTargetIncDecOverflow $updTarget $node.Op
                    }
                    $after = $null
                    $incThrown = $null
                    $incErrRecord = $null
                    try {
                        $after = Step-PhpIncrementDecrement $before $node.Op
                    } catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        $incThrown = Get-PhpThrown $_
                        if ($null -eq $incThrown) { throw }
                        $incErrRecord = $_
                    }
                    if ($null -ne $incErrRecord) {
                        if ($updTarget.Kind -ceq 'property') {
                            try {
                                Set-LValue $updTarget $before '='
                            } catch {
                                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                $writeThrown = Get-PhpThrown $_
                                if ($null -ne $writeThrown -and -not [object]::ReferenceEquals($writeThrown, $incThrown)) {
                                    Remove-PhpCaughtThrown $incErrRecord
                                    Link-PhpExceptionPrevious $writeThrown $incThrown
                                }
                                throw
                            }
                        }
                        throw $incErrRecord
                    }
                    Set-LValue $updTarget $after '='
                    if ($node.Prefix) { return $after }
                    return $before
                }
                'assign_ref' {
                    $oldRefLine = $state.Line
                    if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) {
                        $state.Line = [long]$node.Line
                    }
                    try {
                        $cell=if ($node.Source.Kind -in @('call','method','static_method','invoke')) {
                            Invoke-PhpReferenceCall $node.Source $null 'Only variables should be assigned by reference' $true
                        } else {
                            Get-PhpLValueCell $node.Source
                        }
                        $refAssignVal = Set-PhpReferenceTarget $node.Target $cell
                        if ($cell.PSObject.Properties['PendingNonRefNotice'] -and -not [string]::IsNullOrEmpty([string]$cell.PendingNonRefNotice)) {
                            Write-PhpDiagnostic 8 ([string]$cell.PendingNonRefNotice)
                        }
                        return $refAssignVal
                    } finally {
                        $state.Line = $oldRefLine
                    }
                }
                'assign_expr' {
                    if ($node.Op -ceq '??=') {
                        $preTarget = Resolve-PhpPreEvaluatedTarget $node.Target
                        $current = $null
                        $state.QuietDepth++
                        try {
                            $qCoalesce = Get-PhpCliQuietPath $preTarget $true
                            $current = if ($qCoalesce.Found) { $qCoalesce.Value } else { $null }
                        }
                        catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                            $uninitThrown = Get-PhpThrown $_
                            $isTypedUninit = ($_.Exception.Message -like 'ALL PHP: Typed property *') -or
                                ($null -ne $uninitThrown -and $uninitThrown.Props.ContainsKey('message') -and (To-PhpText $uninitThrown.Props['message']) -like 'Typed property * must not be accessed before initialization')
                            if ($isTypedUninit) { $current = $null }
                            elseif ($_.Exception.Message -notlike 'ALL PHP: Undefined *') { throw }
                        }
                        finally { $state.QuietDepth-- }
                        if ($null -ne $current) { return $current }
                        $replacement = Invoke-PhpExpr $node.Value
                        $assignmentResult=[pscustomobject]@{IsStringOffset=$false;HasValue=$false;Value=$null}
                        Set-LValue $preTarget $replacement '=' $assignmentResult
                        if($assignmentResult.IsStringOffset -or $assignmentResult.HasValue){return $assignmentResult.Value}
                        return $replacement
                    }
                    $targetNode = if ($node.Op -ceq '=' -and $node.Target.Kind -cne 'array') { Resolve-PhpPreEvaluatedTarget $node.Target } else { $node.Target }
                    $replacement = if ($node.Op -ceq '=' -and $node.Target.Kind -ceq 'array' -and (Test-PhpDestructuringHasByRef $node.Target)) {
                        Resolve-PhpDestructuringRhsForByRef $node.Value
                    } else {
                        Invoke-PhpExpr $node.Value
                    }
                    $writeOp = $node.Op
                    $assignmentResult=[pscustomobject]@{IsStringOffset=$false;HasValue=$false;Value=$null}
                    $assignExprTmpRoot = $state.ReferenceTemporaryRoots.Count
                    if ($replacement -is [pscustomobject]) { [void]$state.ReferenceTemporaryRoots.Add($replacement) }
                    try {
                        Set-LValue $targetNode $replacement $writeOp $assignmentResult
                    } catch {
                        Remove-PhpReferenceTemporaryRoots $assignExprTmpRoot
                        $origAssignThrown = Get-PhpThrown $_
                        if ($null -ne $origAssignThrown -and -not ($isCli -and (Test-PhpCliExit $_)) -and -not (Test-PhpGeneratorYield $_) -and -not (Test-PhpGeneratorYieldFrom $_) -and
                            $state.TrackedObjects.Count -gt 0 -and ([bool]$state['HasDestructibleTracked'] -or $state.TrackedObjects.Count -le 64)) {
                            [void](Reclaim-PhpUnreachableObjects $null $null $false $true)
                        }
                        throw
                    } finally {
                        Remove-PhpReferenceTemporaryRoots $assignExprTmpRoot
                    }
                    if($assignmentResult.IsStringOffset -or $assignmentResult.HasValue){return $assignmentResult.Value}
                    if ($writeOp -ceq '=' -or
                        ($node.Target.Kind -eq 'index' -and $null -eq $node.Target.Key) -or
                        $node.Target.Kind -eq 'array' -or
                        ($node.Target.Kind -eq 'property' -and $node.Op -ceq '=')) {
                        return $replacement
                    }
                    return (Get-LValue $targetNode)
                }
                'double_string' {
                    $isBody=$false;$heredoc=$false;$stringLine=[long]$state.Line
                    if($node.PSObject.Properties['IsBody']){$isBody=[bool]$node.IsBody;$heredoc=[bool]$node.Heredoc;$stringLine=[long]$node.StringLine}
                    return (Expand-PhpDoubleString $node.Raw $isBody $heredoc $false $stringLine)
                }
                'shell_exec' {
                    $btLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line) { [long]$node.Line } else { [long]$state.Line }
                    $state.Line = $btLine
                    if ($isCli -or $PhpDiagnostics) {
                        Write-PhpDiagnostic 8192 'The backtick (`) operator is deprecated, use shell_exec() instead'
                    }
                    $rawBt = [string]$node.Raw
                    $innerBt = if ($rawBt.Length -ge 2) { $rawBt.Substring(1, $rawBt.Length - 2) } else { '' }
                    $cmdBytes = Expand-PhpDoubleString $innerBt $true $false $false $btLine
                    return (Invoke-PhpFunctionCore 'shell_exec' @($cmdBytes))
                }
                'variable' { return (Get-LValue $node) }
                'dynamic_variable' { return (Get-LValue $node) }
                'index' {
                    $prevIdxTracked = $state.TrackedObjects.Count
                    $idxRet = Get-LValue $node
                    if ($node.Base.Kind -notin @('variable','dynamic_variable','property','static_property','index') -and $state.TrackedObjects.Count -gt $prevIdxTracked -and $state.TrackedObjects.Count -le 64) {
                        [void](Reclaim-PhpUnreachableObjects $idxRet $null $false $false)
                    }
                    return $idxRet
                }
                'property' { return (Get-LValue $node) }
                'refcell_target' { return $node.Cell.Value }
                'array' {
                    $array = New-PhpArray
                    $arrBuildRoot = $state.ReferenceTemporaryRoots.Count
                    [void]$state.ReferenceTemporaryRoots.Add($array)
                    try {
                    foreach ($entry in $node.Entries) {
                        if ($entry.PSObject.Properties['Skipped'] -and $entry.Skipped) {
                            throw 'ALL PHP: Cannot use empty array elements in arrays'
                        }
                        if ($entry.PSObject.Properties['ByReference'] -and $entry.ByReference) {
                            $key=$null
                            if ($null -ne $entry.Key) { $key=Invoke-PhpExpr $entry.Key }
                            if ($entry.Value.Kind -ceq 'variable' -and $entry.Value.Name -ceq 'this') {
                                $thisArrVal = Invoke-PhpExpr $entry.Value
                                Set-PhpArrayItem $array $key $thisArrVal ($null -eq $entry.Key)
                            } else {
                                $cell=Get-PhpLValueCell $entry.Value
                                Set-PhpArrayItem $array $key $cell ($null -eq $entry.Key)
                            }
                            continue
                        }
                        if ($entry.Spread) {
                            $value = Invoke-PhpExpr $entry.Value
                            if ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'] -and -not (Is-PhpArray $value)) {
                                Throw-PhpError 'Error' 'Only arrays can be unpacked in constant expression'
                            }
                            if (Is-PhpArray $value) {
                                $arrStorage = $array.TraversalStorage
                                $arrItems = $array.Items
                                foreach ($sk in $value.Items.Keys) {
                                    $rawEl = $value.Items[$sk]
                                    if ($rawEl -is [pscustomobject] -and $rawEl.PSObject.Properties['PhpType'] -and $rawEl.PhpType -ceq 'refcell') {
                                        $rawEl = $rawEl.Value
                                    }
                                    if ($rawEl -is [pscustomobject] -and $rawEl.PSObject.Properties['PhpType'] -and $rawEl.PhpType -ceq 'array') {
                                        $rawEl = Copy-PhpValue $rawEl
                                    } elseif ($rawEl -is [string]) {
                                        if ([bool]$state['SourceIsRawBytes'] -or (-not [string]::IsNullOrEmpty([string]$state['SourceInternalEncoding']) -and [string]$state['SourceInternalEncoding'] -cne 'UTF-8')) {
                                            $rawEl = [AllPhp.ByteValues.PhpBytes]::FromBytes((ConvertTo-PhpLiteralBytes $rawEl))
                                        } else {
                                            $rawEl = [AllPhp.ByteValues.PhpBytes]::FromUtf8($rawEl)
                                        }
                                    }
                                    if ($sk.IsInteger) {
                                        $ni = [long]$array.NextIndex
                                        if ($ni -eq [long]::MinValue) { $ni = [long]0 }
                                        $nk = [AllPhp.ByteValues.PhpKey]::FromInteger($ni)
                                        if ($arrItems.Contains($nk)) {
                                            Throw-PhpError 'Error' 'Cannot add element to the array as the next element is already occupied'
                                        }
                                        if ($ni -lt [long]::MaxValue) { $array.NextIndex = $ni + 1 } else { $array.NextIndex = [long]::MaxValue }
                                        $arrItems[$nk] = $rawEl
                                        if ($null -ne $arrStorage -and -not $arrStorage.Live.ContainsKey($nk)) {
                                            $te = [pscustomobject]@{ Identity=[object]::new(); Key=$nk; Live=$true }
                                            [void]$arrStorage.Entries.Add($te); $arrStorage.Live[$nk] = $te
                                        }
                                    } else {
                                        $arrItems[$sk] = $rawEl
                                        if ($null -ne $arrStorage -and -not $arrStorage.Live.ContainsKey($sk)) {
                                            $te = [pscustomobject]@{ Identity=[object]::new(); Key=$sk; Live=$true }
                                            [void]$arrStorage.Entries.Add($te); $arrStorage.Live[$sk] = $te
                                        }
                                    }
                                }
                                continue
                            }
                            foreach ($unpacked in (Expand-PhpSpreadValue $value 'array')) {
                                if ($unpacked.IsInteger) {
                                    Set-PhpArrayItem $array $null $unpacked.Value $true
                                } else {
                                    $uKey = if ($null -ne $unpacked.RawKey) { Get-PhpKeyValue $unpacked.RawKey } else { $unpacked.StringKeyBytes }
                                    Set-PhpArrayItem $array $uKey $unpacked.Value $false
                                }
                            }
                            continue
                        }
                        if ($null -eq $entry.Key) {
                            $value = Invoke-PhpExpr $entry.Value
                            Set-PhpArrayItem $array $null $value $true
                        } else {
                            $key = Invoke-PhpExpr $entry.Key
                            $value = Invoke-PhpExpr $entry.Value
                            Set-PhpArrayItem $array $key $value $false
                        }
                    }
                    return $array
                    } finally {
                        Remove-PhpReferenceTemporaryRoots $arrBuildRoot
                    }
                }
                'call' {
                    $oldCallLine = $state.Line
                    if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) {
                        $state.Line = [long]$node.Line
                    }
                    try {
                    if ($node.Name -ceq 'isset' -or $node.Name -ceq 'empty') {
                        if ($node.Name -ceq 'isset' -and $node.Args.Count -lt 1) {
                            throw 'ALL PHP: isset() requires an argument'
                        }
                        if ($node.Name -ceq 'empty' -and $node.Args.Count -ne 1) {
                            throw 'ALL PHP: empty() expects one argument'
                        }
                        foreach ($arg in $node.Args) {
                            $found = $true
                            $value = $null
                            if ($arg.Kind -in @('index','property','static_property')) {
                                $quiet = Get-PhpCliQuietPath $arg ($node.Name -ceq 'empty') $true
                                $found = $quiet.Found
                                $value = $quiet.Value
                            } else {
                                $state.QuietDepth++
                                try {
                                    $value = Invoke-PhpExpr $arg
                                } catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                                    if ($_.Exception.Message -like 'ALL PHP: Undefined *') {
                                        $found = $false
                                    } else { throw }
                                }
                                finally { $state.QuietDepth-- }
                            }
                            $isset = ($found -and $null -ne $value)
                            if ($node.Name -ceq 'isset' -and -not $isset) { return $false }
                            if ($node.Name -ceq 'empty') { return (-not $found -or -not (Is-Truthy $value)) }
                        }
                        return $true
                    }
                    if ($node.Name -ceq 'unset') {
                        $resolveUnsetMid = {
                            param($uNode)
                            if ($null -eq $uNode) { return $null }
                            if ($uNode.Kind -ceq 'property' -and -not $uNode.NullSafe) {
                                $uInner = & $resolveUnsetMid $uNode.Base
                                if (-not (Is-PhpObject $uInner)) { return $null }
                                $uPName = Resolve-PhpMemberNodeName $uNode
                                $uDecl = if ($uInner.Class -cne 'stdClass') { Find-PhpPropertyForScope $uInner.Class $uPName $false } else { $null }
                                if ($null -eq $uDecl) {
                                    $uSt = Get-PhpObjectPropertyStorage $uInner $null $uPName
                                    $uHasProp = if ($uSt.Store -is [System.Collections.Specialized.OrderedDictionary]) { $uSt.Store.Contains($uSt.Key) } else { $uSt.Store.ContainsKey($uSt.Key) }
                                    if (-not $uHasProp) {
                                        if ($uInner.Class -cne 'stdClass') {
                                            if ($null -ne (Find-OptionalPhpMethod $uInner.Class '__get')) {
                                                $state.QuietDepth++
                                                try { return (Get-LValue ([pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$uInner }; Name=$uPName; NullSafe=$false })) }
                                                catch { if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }; return $null }
                                                finally { $state.QuietDepth-- }
                                            }
                                            Invoke-PhpDynamicPropCreateDeprecationIfNeeded $uInner $uPName
                                        }
                                        $uSt.Store[$uSt.Key] = $null
                                        return $null
                                    }
                                }
                                $state.QuietDepth++
                                try {
                                    $uVal = Get-LValue ([pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$uInner }; Name=$uPName; NullSafe=$false })
                                    if (Is-PhpRefCell $uVal) { $uVal = $uVal.Value }
                                    return $uVal
                                } catch {
                                    if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                                    $uMThrown = Get-PhpThrown $_
                                    $uMMsg = if ($null -ne $uMThrown -and $uMThrown.Props.ContainsKey('message')) { To-PhpText $uMThrown.Props['message'] } else { $_.Exception.Message }
                                    if ($_.Exception.Message -like 'ALL PHP: Undefined *' -or $_.Exception.Message -like 'ALL PHP: Typed *property * must not be accessed before initialization*' -or $uMMsg -like 'Typed *property * must not be accessed before initialization*') { return $null }
                                    throw
                                } finally { $state.QuietDepth-- }
                            }
                            $state.QuietDepth++
                            try {
                                $uBaseV = Invoke-PhpExpr $uNode
                                if (Is-PhpRefCell $uBaseV) { $uBaseV = $uBaseV.Value }
                                return $uBaseV
                            } catch {
                                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                                $uBThrown = Get-PhpThrown $_
                                $uBMsg = if ($null -ne $uBThrown -and $uBThrown.Props.ContainsKey('message')) { To-PhpText $uBThrown.Props['message'] } else { $_.Exception.Message }
                                if ($_.Exception.Message -like 'ALL PHP: Undefined *' -or $_.Exception.Message -like 'ALL PHP: Typed *property * must not be accessed before initialization*' -or $uBMsg -like 'Typed *property * must not be accessed before initialization*') { return $null }
                                throw
                            } finally { $state.QuietDepth-- }
                        }
                        foreach ($arg in $node.Args) {
                            if ($arg.Kind -in @('variable','dynamic_variable')) {
                                $varName=if ($arg.Kind -eq 'variable') {
                                    $arg.Name
                                } else { Resolve-PhpDynamicVariableName $arg }
                                $removedVal = $null
                                if ($state.GlobalBindings.Contains($varName)) {
                                    if ($state.CallDepth -gt 0) {
                                        [void]$state.GlobalBindings.Remove($varName)
                                        [void]$state.Vars.Remove($varName)
                                    } else {
                                        if ($state.Globals.ContainsKey($varName)) { $removedVal = $state.Globals[$varName] }
                                        [void]$state.Globals.Remove($varName)
                                    }
                                } elseif ($varName -cin @('_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and -not $state.Vars.ContainsKey($varName)) {
                                    if ($state.Globals.ContainsKey($varName)) { $removedVal = $state.Globals[$varName] }
                                    [void]$state.Globals.Remove($varName)
                                } elseif ($state.StaticBindings.Contains($varName)) {
                                    [void]$state.StaticBindings.Remove($varName)
                                    [void]$state.Vars.Remove($varName)
                                } else {
                                    if ($state.Vars.ContainsKey($varName)) { $removedVal = $state.Vars[$varName] }
                                    [void]$state.Vars.Remove($varName)
                                }
                                Try-PhpDestructUnsetValue $removedVal
                                if ((Is-PhpStringValue $removedVal) -and $removedVal.Length -ge 65536) {
                                    Free-PhpMemoryAllocation $removedVal.Length
                                } elseif ((Is-PhpArray $removedVal) -and $removedVal.PSObject.Properties['AllocatedMemoryBytes'] -and [long]$removedVal.AllocatedMemoryBytes -gt 0) {
                                    Free-PhpMemoryAllocation ([long]$removedVal.AllocatedMemoryBytes)
                                    $removedVal.AllocatedMemoryBytes = [long]0
                                }
                                if ($removedVal -is [pscustomobject]) {
                                    Add-PhpGcPossibleRoot $removedVal
                                    if ($state.TrackedObjects.Count -gt 0 -and -not $state.InReclaim) {
                                        Reclaim-PhpUnreachableObjects $null $null $false ($state.TrackedObjects.Count -gt 64)
                                    }
                                }
                            } elseif ($arg.Kind -eq 'index') {
                                $fullChain = [System.Collections.Generic.List[object]]::new()
                                $walkNode = $arg
                                while ($null -ne $walkNode -and $walkNode.Kind -eq 'index') {
                                    [void]$fullChain.Add($walkNode)
                                    $walkNode = $walkNode.Base
                                }
                                $fullChain.Reverse()
                                $array = $null
                                $startIdx = 0
                                $canWarnFalseToArr = $false
                                if ($null -ne $walkNode -and $walkNode.Kind -eq 'variable' -and $walkNode.Name -ceq 'GLOBALS') {
                                    if ($fullChain.Count -eq 1) {
                                        if ($null -eq $arg.Key) { throw 'ALL PHP: unset requires array key' }
                                        $gKey = Get-PhpHostText (To-PhpBytes (Invoke-PhpExpr $arg.Key))
                                        [void]$state.Globals.Remove($gKey)
                                        continue
                                    }
                                    if ($null -eq $fullChain[0].Key) { Throw-PhpRuntimeFatalError 'Cannot use [] for reading' 'ALL PHP: Cannot read an empty [] index' }
                                    $gKey0 = Get-PhpHostText (To-PhpBytes (Invoke-PhpExpr $fullChain[0].Key))
                                    if (-not $state.Globals.ContainsKey($gKey0)) { continue }
                                    $array = $state.Globals[$gKey0]
                                    if (Is-PhpRefCell $array) { $array = $array.Value }
                                    $startIdx = 1
                                } elseif ($null -ne $walkNode -and $walkNode.Kind -eq 'property' -and -not $walkNode.NullSafe) {
                                    $propTargetObj = & $resolveUnsetMid $walkNode.Base
                                    if ($null -eq $propTargetObj) { continue }
                                    $canWarnFalseToArr = $true
                                    if ((Is-PhpObject $propTargetObj) -and $propTargetObj.Class -ne 'stdClass') {
                                        $propRootName = Resolve-PhpMemberNodeName $walkNode
                                        $propDeclared = Find-PhpPropertyForScope $propTargetObj.Class $propRootName $false
                                        $curVal = $null
                                        if ($isCli -or $PhpDiagnostics) {
                                            $state.QuietDepth++
                                            $unsetLeafPropSkipped = $false
                                            try {
                                                $curVal = Get-LValue ([pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$propTargetObj }; Name=$propRootName; NullSafe=$false })
                                            } catch {
                                                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                                                $uLPThrown = Get-PhpThrown $_
                                                $uLPMsg = if ($null -ne $uLPThrown -and $uLPThrown.Props.ContainsKey('message')) { To-PhpText $uLPThrown.Props['message'] } else { $_.Exception.Message }
                                                if ($_.Exception.Message -like 'ALL PHP: Undefined *' -or
                                                    $_.Exception.Message -like 'ALL PHP: Typed *property * must not be accessed before initialization*' -or
                                                    $uLPMsg -like 'Typed *property * must not be accessed before initialization*') {
                                                    $unsetLeafPropSkipped = $true
                                                } else { throw }
                                            } finally {
                                                $state.QuietDepth--
                                            }
                                            if ($unsetLeafPropSkipped) { continue }
                                        } else {
                                            $curVal = Get-LValue ([pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$propTargetObj }; Name=$propRootName; NullSafe=$false })
                                        }
                                        if ($null -ne $propDeclared -and -not (Is-PhpObject $curVal)) {
                                            if ([bool]$propDeclared.Readonly) {
                                                Throw-PhpError 'Error' ('Cannot indirectly modify readonly property ' + $propDeclared.Owner + '::$' + $propRootName) ("ALL PHP: Cannot indirectly modify readonly property '$propRootName'")
                                            }
                                            Assert-PhpSetVisibility $propDeclared 'indirect'
                                        }
                                        $array = $curVal
                                    } else {
                                        $propRootName = Resolve-PhpMemberNodeName $walkNode
                                        if (Is-PhpObject $propTargetObj) {
                                            $uStdSt = Get-PhpObjectPropertyStorage $propTargetObj $null $propRootName
                                            $uStdHas = if ($uStdSt.Store -is [System.Collections.Specialized.OrderedDictionary]) { $uStdSt.Store.Contains($uStdSt.Key) } else { $uStdSt.Store.ContainsKey($uStdSt.Key) }
                                            if (-not $uStdHas) { $uStdSt.Store[$uStdSt.Key] = $null }
                                        }
                                        $array = Get-LValue ([pscustomobject]@{ Kind='property'; Base=[pscustomobject]@{ Kind='literal'; Value=$propTargetObj }; Name=$propRootName; NullSafe=$false })
                                    }
                                    if (Is-PhpRefCell $array) { $array = $array.Value }
                                } elseif ($null -ne $walkNode -and $walkNode.Kind -in @('variable','dynamic_variable') -and ($isCli -or $PhpDiagnostics)) {
                                    $canWarnFalseToArr = $true
                                    $uVarName = if ($walkNode.Kind -ceq 'variable') { $walkNode.Name } else { Resolve-PhpDynamicVariableName $walkNode }
                                    $uVarFound = $false
                                    if ($state.GlobalBindings.Contains($uVarName) -or ($uVarName -cin @('_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and -not $state.Vars.ContainsKey($uVarName))) {
                                        $uVarFound = $state.Globals.ContainsKey($uVarName)
                                        if ($uVarFound) { $array = $state.Globals[$uVarName] }
                                    } elseif ($state.StaticBindings.Contains($uVarName)) {
                                        $uCallableScope = Get-PhpStaticScopeKey
                                        $uSKey = $uCallableScope + '|' + $uVarName
                                        $uVarFound = $state.FunctionStatics.ContainsKey($uSKey)
                                        if ($uVarFound) { $array = $state.FunctionStatics[$uSKey] }
                                    } else {
                                        $uVarFound = $state.Vars.ContainsKey($uVarName)
                                        if ($uVarFound) { $array = $state.Vars[$uVarName] }
                                    }
                                    if (-not $uVarFound) {
                                        $uVarLabel = if ($uVarName -cin @('_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION','GLOBALS')) { 'Undefined global variable $' } else { 'Undefined variable $' }
                                        Write-PhpDiagnostic 2 ($uVarLabel + $uVarName)
                                        continue
                                    }
                                    if (Is-PhpRefCell $array) { $array = $array.Value }
                                } else {
                                    if ($isCli -or $PhpDiagnostics) {
                                        $state.QuietDepth++
                                        $unsetIdxSkipped = $false
                                        try {
                                            $array = Invoke-PhpExpr $walkNode
                                        } catch {
                                            if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                                            $uIdxThrown = Get-PhpThrown $_
                                            $uIdxMsg = if ($null -ne $uIdxThrown -and $uIdxThrown.Props.ContainsKey('message')) { To-PhpText $uIdxThrown.Props['message'] } else { $_.Exception.Message }
                                            if ($_.Exception.Message -like 'ALL PHP: Undefined *' -or
                                                $_.Exception.Message -like 'ALL PHP: Typed *property * must not be accessed before initialization*' -or
                                                $uIdxMsg -like 'Typed *property * must not be accessed before initialization*') {
                                                $unsetIdxSkipped = $true
                                            } else { throw }
                                        } finally {
                                            $state.QuietDepth--
                                        }
                                        if ($unsetIdxSkipped -or $null -eq $array) { continue }
                                    } else {
                                        $array = Invoke-PhpExpr $walkNode
                                    }
                                    if (Is-PhpRefCell $array) { $array = $array.Value }
                                }
                                $unsetStepDone = $false
                                for ($ci = $startIdx; $ci -lt $fullChain.Count; $ci++) {
                                    $stepNode = $fullChain[$ci]
                                    $isFinalUnset = ($ci -eq ($fullChain.Count - 1))
                                    if ($null -eq $array) { $unsetStepDone = $true; break }
                                    if ($array -is [bool] -and -not $array) {
                                        if ($ci -eq 0 -and $canWarnFalseToArr -and ($isCli -or $PhpDiagnostics)) {
                                            Write-PhpDiagnostic 8192 'Automatic conversion of false to array is deprecated'
                                        }
                                        $unsetStepDone = $true
                                        break
                                    }
                                    if ($array -is [bool] -or $array -is [long] -or $array -is [double] -or
                                        ($array -is [pscustomobject] -and $array.PSObject.Properties['IsPhpResource'] -and [bool]$array.IsPhpResource)) {
                                        Throw-PhpError 'Error' 'Cannot unset offset in a non-array variable'
                                    }
                                    if (Is-PhpStringValue $array) {
                                        if ($null -eq $stepNode.Key) { Throw-PhpError 'Error' '[] operator not supported for strings' }
                                        $strUnsetKey = Invoke-PhpExpr $stepNode.Key
                                        if ($isFinalUnset) {
                                            Throw-PhpError 'Error' 'Cannot unset string offsets'
                                        }
                                        if ($strUnsetKey -is [long]) {
                                            Throw-PhpError 'Error' 'Cannot use string offset as an array'
                                        }
                                        if ($strUnsetKey -is [double] -or $strUnsetKey -is [bool] -or $null -eq $strUnsetKey) {
                                            if ($state.QuietDepth -eq 0) { Write-PhpDiagnostic 2 'String offset cast occurred' }
                                            Throw-PhpError 'Error' 'Cannot use string offset as an array'
                                        }
                                        if (Is-PhpStringValue $strUnsetKey) {
                                            $wholeStrOff = ConvertFrom-PhpNumericString $strUnsetKey $false
                                            if ($wholeStrOff -is [long] -or ($null -eq $wholeStrOff -and (ConvertFrom-PhpNumericString $strUnsetKey $true) -is [long])) {
                                                Throw-PhpError 'Error' 'Cannot use string offset as an array'
                                            }
                                            Throw-PhpError 'Error' 'Cannot unset string offsets'
                                        }
                                        Throw-PhpError 'Error' 'Cannot unset string offsets'
                                    }
                                    if ((Is-PhpObject $array) -and -not (Test-PhpSxeObject $array) -and -not ($state.PreludeLoaded -and (Test-PhpInstanceOf $array.Class 'ArrayAccess'))) {
                                        Throw-PhpError 'Error' ('Cannot use object of type ' + (Format-PhpClassDisplayName $array.Class) + ' as array')
                                    }
                                    if ($isFinalUnset) {
                                        if (Test-PhpSxeObject $array) {
                                            $idxKey = Invoke-PhpExpr $stepNode.Key
                                            Remove-PhpSxeIndex $array $idxKey
                                            $unsetStepDone = $true
                                            break
                                        }
                                        if ((Is-PhpObject $array) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $array.Class 'ArrayAccess')) {
                                            $idxKey = Invoke-PhpExpr $stepNode.Key
                                            [void](Invoke-PhpMethod $array 'offsetUnset' @($idxKey))
                                            $unsetStepDone = $true
                                            break
                                        }
                                        if (-not (Is-PhpArray $array)) { throw 'ALL PHP: unset index requires array' }
                                        if ($null -eq $stepNode.Key) { throw 'ALL PHP: unset requires array key' }
                                        $key = To-PhpKey (Invoke-PhpExpr $stepNode.Key) $true
                                        if ($array.Items.Contains($key)) {
                                            $delPtrIdx = -1
                                            if ($array.PSObject.Properties['InternalPointer']) {
                                                $curScanIdx = 0
                                                foreach ($ek in $array.Items.Keys) {
                                                    if ($ek.Equals($key)) { $delPtrIdx = $curScanIdx; break }
                                                    $curScanIdx++
                                                }
                                            }
                                            Separate-PhpReferenceBacking $array; Remove-PhpTraversalEntry $array $key; $array.Items.Remove($key)
                                            if ($delPtrIdx -ge 0 -and $delPtrIdx -lt [int]$array.InternalPointer) {
                                                $array.InternalPointer = [int]$array.InternalPointer - 1
                                            }
                                        }
                                    } else {
                                        if ($null -eq $stepNode.Key) { Throw-PhpRuntimeFatalError 'Cannot use [] for reading' 'ALL PHP: Cannot read an empty [] index' }
                                        $stepKey = Invoke-PhpExpr $stepNode.Key
                                        if (Test-PhpSxeObject $array) {
                                            $array = Get-PhpSxeIndexValue $array $stepKey
                                            if ($null -eq $array) { $unsetStepDone = $true; break }
                                        } elseif ((Is-PhpObject $array) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $array.Class 'ArrayAccess')) {
                                            $ogU = Find-OptionalPhpMethod $array.Class 'offsetGet'
                                            if ((Test-PhpInstanceOf $array.Class 'ArrayObject') -and ($null -eq $ogU -or $ogU.Owner -ieq 'ArrayObject')) {
                                                if ((Is-PhpArray $stepKey) -or ((Is-PhpObject $stepKey) -and -not ($stepKey.PSObject.Properties['IsPhpResource'] -and [bool]$stepKey.IsPhpResource))) {
                                                    Write-PhpDiagnostic 8 ('Indirect modification of overloaded element of ' + (Format-PhpClassDisplayName $array.Class) + ' has no effect')
                                                    Throw-PhpError 'TypeError' ('Cannot unset offset of type ' + (Get-PhpBuiltinTypeName $stepKey) + ' on ' + (Format-PhpClassDisplayName $array.Class))
                                                }
                                                $tStepKeyAo = To-PhpKey $stepKey
                                                if (-not $array.ArrayData.Items.Contains($tStepKeyAo)) { $unsetStepDone = $true; break }
                                                $array = $array.ArrayData.Items[$tStepKeyAo]
                                                if (Is-PhpRefCell $array) { $array = $array.Value }
                                            } elseif ($null -ne $ogU -and $ogU.PSObject.Properties['ReturnByRef'] -and [bool]$ogU.ReturnByRef) {
                                                $uCell = Invoke-PhpCallable $ogU @($stepKey) $array $ogU.Owner $null $true
                                                $array = $uCell.Value
                                            } else {
                                                $uNext = Invoke-PhpMethod $array 'offsetGet' @($stepKey)
                                                if (-not (Is-PhpObject $uNext)) {
                                                    Write-PhpDiagnostic 8 ('Indirect modification of overloaded element of ' + (Format-PhpClassDisplayName $array.Class) + ' has no effect')
                                                    $uNext = Copy-PhpValue $uNext
                                                }
                                                $array = $uNext
                                            }
                                        } else {
                                            if (-not (Is-PhpArray $array)) { throw 'ALL PHP: unset index requires array' }
                                            $tStepKey = To-PhpKey $stepKey
                                            if (-not $array.Items.Contains($tStepKey)) { $unsetStepDone = $true; break }
                                            $array = $array.Items[$tStepKey]
                                            if (Is-PhpRefCell $array) { $array = $array.Value }
                                        }
                                    }
                                }
                                if ($unsetStepDone) { continue }
                            } elseif ($arg.Kind -eq 'property') {
                                if (Test-PhpIsStringOffsetBaseNode $arg.Base) {
                                    Throw-PhpError 'Error' 'Cannot use string offset as an object'
                                }
                                $object = $null
                                if ($isCli -or $PhpDiagnostics) {
                                    $object = & $resolveUnsetMid $arg.Base
                                    if ($null -eq $object) { continue }
                                } else {
                                    $object = Invoke-PhpExpr $arg.Base
                                }
                                if (-not (Is-PhpObject $object)) {
                                    if ($isCli -or $PhpDiagnostics) { continue }
                                    throw 'ALL PHP: unset property requires object'
                                }
                                $propName = Resolve-PhpMemberNodeName $arg
                                if ($object.PSObject.Properties['EnumCase']) {
                                    Throw-PhpError 'Error' ('Cannot unset readonly property ' + (Format-PhpClassDisplayName $object.Class) + '::$' + $propName) 'ALL PHP: Cannot unset enum case property'
                                }
                                $declared = $null
                                if ($object.Class -ne 'stdClass') {
                                    $declared=Find-PhpPropertyForScope $object.Class $propName $false
                                }
                                if ($null -ne $declared -and (($declared.PSObject.Properties['GetHook'] -and $null -ne $declared.GetHook) -or ($declared.PSObject.Properties['SetHook'] -and $null -ne $declared.SetHook))) {
                                    if ($declared.Owner -ceq 'XMLReader') {
                                        Throw-PhpError 'Error' ('Cannot unset ' + (Format-PhpClassDisplayName $object.Class) + '::$' + $propName)
                                    }
                                    Throw-PhpError 'Error' ('Cannot unset hooked property ' + (Format-PhpClassDisplayName $object.Class) + '::$' + $propName)
                                }
                                if ($null -eq $declared -and (Test-PhpSxeObject $object)) {
                                    $sxU = Get-PhpSxeState $object
                                    if ($null -ne $sxU) { $sxU.UnsetProperty($propName) }
                                    continue
                                }
                                $storageObj = Ensure-PhpPropertyTargetReady $object $declared $propName 'unset'
                                if ($null -eq $declared -and $storageObj.Class -ne 'stdClass' -and -not (Test-PhpNameEqual $storageObj.Class $object.Class)) {
                                    $declared = Find-PhpPropertyForScope $storageObj.Class $propName $false
                                }
                                $storageInfo = Get-PhpObjectPropertyStorage $storageObj $declared $propName
                                $rawUnsetPresent=if ($storageInfo.Store -is [System.Collections.Specialized.OrderedDictionary]) {
                                    $storageInfo.Store.Contains($storageInfo.Key)
                                } else { $storageInfo.Store.ContainsKey($storageInfo.Key) }
                                $present = ($rawUnsetPresent -and -not (Test-PhpTypedCellUninitialized $storageInfo.Store[$storageInfo.Key] $storageInfo.Store $storageInfo.Key))
                                if ($present -and (Test-PhpIsUninitializedLazy $storageObj) -and $null -ne $storageObj.LazyState.LazyProps -and $storageObj.LazyState.LazyProps.Contains($storageInfo.Key)) { $present = $false }
                                $unsetTrackKey = if ($null -ne $declared -and $declared.Visibility -eq 'private') { $declared.Owner + '::' + $propName } else { $propName }
                                if ($present) {
                                    if ($null -ne $declared) {
                                        Assert-PhpVisibility $declared.Visibility $declared.Owner 'property' $propName
                                        if ([bool]$declared.Readonly) {
                                            $canCloneUnset = ($storageObj.PSObject.Properties['CloneReadonlyUnlocked'] -and $null -ne $storageObj.CloneReadonlyUnlocked -and $storageObj.CloneReadonlyUnlocked.Contains($unsetTrackKey))
                                            if (-not $canCloneUnset) {
                                                Throw-PhpError 'Error' ('Cannot unset readonly property ' + (Format-PhpClassDisplayName $declared.Owner) + '::$' + $propName) "ALL PHP: Cannot unset readonly property '$propName'"
                                            }
                                        }
                                        Assert-PhpSetVisibility $declared 'unset'
                                    }
                                    $oldRemovedProp = $storageInfo.Store[$storageInfo.Key]
                                    [void]$storageInfo.Store.Remove($storageInfo.Key)
                                    if ($null -ne $declared -and $storageObj.PSObject.Properties['UnsetProps'] -and $null -ne $storageObj.UnsetProps) {
                                        [void]$storageObj.UnsetProps.Add($unsetTrackKey)
                                    }
                                    $prevUnsetCnt = if ($storageObj.PSObject.Properties['UnsettingPropCount']) { [int]$storageObj.UnsettingPropCount } else { 0 }
                                    $storageObj | Add-Member -NotePropertyName UnsettingPropCount -NotePropertyValue ($prevUnsetCnt + 1) -Force
                                    try {
                                        Try-PhpDestructUnsetValue $oldRemovedProp
                                    } finally {
                                        $storageObj | Add-Member -NotePropertyName UnsettingPropCount -NotePropertyValue $prevUnsetCnt -Force
                                    }
                                } else {
                                    if ($rawUnsetPresent) { [void]$storageInfo.Store.Remove($storageInfo.Key) }
                                    $wasExplicitlyUnset = ($storageObj.PSObject.Properties['UnsetProps'] -and $null -ne $storageObj.UnsetProps -and $storageObj.UnsetProps.Contains($unsetTrackKey))
                                    $magic = Find-OptionalPhpMethod $object.Class '__unset'
                                    $unsetGuardKey = if ($null -ne $magic -and ($null -eq $declared -or $wasExplicitlyUnset -or -not (Test-PhpVisibilityAllowed $declared.Visibility $declared.Owner 'property' $propName))) { Enter-PhpMagicGuard '__unset' $object $propName } else { $null }
                                    $calledMagicUnset = $false
                                    if ($null -ne $unsetGuardKey) {
                                        $calledMagicUnset = $true
                                        try {
                                            [void](Invoke-PhpMethod $object '__unset' @($propName))
                                        } finally { Exit-PhpMagicGuard '__unset' $unsetGuardKey }
                                    }
                                    if (-not $calledMagicUnset -and $propName.Length -gt 0 -and $propName[0] -ceq [char]0) {
                                        Throw-PhpError 'Error' 'Cannot access property starting with "\0"'
                                    }
                                    if (-not $calledMagicUnset -and $null -ne $declared) {
                                        Assert-PhpVisibility $declared.Visibility $declared.Owner 'property' $propName
                                        if ([bool]$declared.Readonly) {
                                            $canCloneUnset2 = ($storageObj.PSObject.Properties['CloneReadonlyUnlocked'] -and $null -ne $storageObj.CloneReadonlyUnlocked -and $storageObj.CloneReadonlyUnlocked.Contains($unsetTrackKey))
                                            if (-not $canCloneUnset2) {
                                                # Unsetting an uninitialized readonly property outside allowed scope checks set visibility
                                            }
                                        }
                                        Assert-PhpSetVisibility $declared 'unset'
                                        if ($storageObj.PSObject.Properties['UnsetProps'] -and $null -ne $storageObj.UnsetProps) {
                                            [void]$storageObj.UnsetProps.Add($unsetTrackKey)
                                        }
                                    } elseif (-not $calledMagicUnset -and $null -eq $declared -and $storageObj.Class -ne 'stdClass') {
                                        $staticShadowUnset = Find-PhpPropertyForScope $storageObj.Class $propName $true
                                        if ($null -ne $staticShadowUnset) {
                                            Assert-PhpVisibility $staticShadowUnset.Visibility $staticShadowUnset.Owner 'property' $propName
                                            Write-PhpDiagnostic 8 ('Accessing static property ' + (Format-PhpClassDisplayName $storageObj.Class) + '::$' + $propName + ' as non static')
                                        }
                                    }
                                }
                            } elseif ($arg.Kind -eq 'static_property') {
                                $uKlass = Resolve-PhpClassNode $arg.Base
                                $uPropName = Resolve-PhpMemberNodeName $arg
                                if ($phpPreludeTriggers.Contains($uKlass)) { Ensure-PhpPrelude }
                                if (-not $state.Classes.ContainsKey($uKlass)) { [void](Invoke-PhpAutoload $uKlass) }
                                Throw-PhpError 'Error' ('Attempt to unset static property ' + (Format-PhpClassDisplayName $uKlass) + '::$' + $uPropName) 'ALL PHP: Cannot unset static property'
                            } else { throw 'ALL PHP: unset() requires variable or element' }
                        }
                        return $null
                    }
                    $isDiscardedCall = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                    if ($isDiscardedCall) { $state['DiscardReturnTarget'] = $null }
                    $callName = Resolve-PhpFunctionNodeName $node
                    $callbackName=(ConvertTo-PhpAsciiLower $callName)
                    if ($state.ContainsKey('DisabledFunctions') -and $null -ne $state['DisabledFunctions'] -and $state['DisabledFunctions'].Contains($callName)) {
                        Throw-PhpError 'Error' ('Call to undefined function ' + $callName + '()') ("ALL PHP: Undefined function '$callName'")
                    }
                    if ($callbackName -ceq 'assert' -and -not $state.Functions.ContainsKey($callName)) {
                        $zendAssertions = if ($state.Ini.ContainsKey('zend.assertions')) { [long]$state.Ini['zend.assertions'] } else { [long]1 }
                        if ($zendAssertions -le 0) { return $true }
                        $condAstNode = $null
                        $condIsNamed = $false
                        foreach ($rawA in @($node.Args)) {
                            if ($rawA.PSObject.Properties['Kind'] -and $rawA.Kind -ceq 'named_argument') {
                                if ($rawA.Name -ceq 'assertion') { $condAstNode = $rawA.Expr; $condIsNamed = $true; break }
                            } elseif (-not ($rawA.PSObject.Properties['Kind'] -and $rawA.Kind -ceq 'spread_argument')) {
                                $condAstNode = $rawA; break
                            }
                        }
                        $astAssertPrefix = if ($condIsNamed) { 'assert(assertion: ' } else { 'assert(' }
                        $astDescBytes = if ($null -ne $condAstNode) { To-PhpBytes ($astAssertPrefix + (Format-PhpAstExpression $condAstNode) + ')') } else { To-PhpBytes 'assert(false)' }
                        $assertArgs = Evaluate-PhpBuiltinArguments $node.Args 'assert'
                        $condVal = $null; $hasCond = $false; $descVal = $null; $hasDesc = $false
                        $aPos = 0
                        foreach ($aa in $assertArgs) {
                            if ($null -ne $aa -and $aa.PSObject.Properties['PhpType'] -and $aa.PhpType -ceq 'named_argument') {
                                if ($aa.Name -ceq 'assertion') {
                                    if ($hasCond) { Throw-PhpError 'Error' 'Named parameter $assertion overwrites previous argument' }
                                    $condVal = $aa.Value; $hasCond = $true
                                } elseif ($aa.Name -ceq 'description') {
                                    if ($hasDesc) { Throw-PhpError 'Error' 'Named parameter $description overwrites previous argument' }
                                    $descVal = $aa.Value; $hasDesc = $true
                                } else { Throw-PhpError 'Error' ('Unknown named parameter $' + $aa.Name) }
                            } else {
                                if ($aPos -eq 0) { $condVal = $aa; $hasCond = $true }
                                elseif ($aPos -eq 1) { $descVal = $aa; $hasDesc = $true }
                                $aPos++
                            }
                        }
                        if ($hasDesc -and -not $hasCond) {
                            if ($assertArgs.Count -eq 1) {
                                Throw-PhpError 'Error' 'Named parameter $description overwrites previous argument'
                            }
                            Throw-PhpError 'ArgumentCountError' 'assert(): Argument #1 ($assertion) not passed'
                        }
                        if (-not $hasCond) { Throw-PhpError 'ArgumentCountError' 'assert() expects at least 1 argument, 0 given' }
                        return (Invoke-PhpAssert $condVal $hasDesc $descVal $astDescBytes)
                    }
                    if ((Test-PhpNameEqual $node.Name $callName) -and
                        -not $state.Functions.ContainsKey($callName) -and
                        (($callbackName -ceq 'call_user_func' -and $node.Args.Count -ge 1) -or
                         ($callbackName -ceq 'call_user_func_array' -and $node.Args.Count -eq 2))) {
                        $plainArguments=$true
                        foreach ($expression in $node.Args) { if ($expression.Kind -in @('named_argument','spread_argument')) { $plainArguments=$false } }
                        if ($plainArguments) {
                            $boundCallback=Assert-PhpValueCallable (Invoke-PhpExpr $node.Args[0]) $callbackName
                            $earlyArgs=[System.Collections.Generic.List[object]]::new()
                            [void]$earlyArgs.Add($boundCallback)
                            for ($argumentIndex=1;$argumentIndex -lt $node.Args.Count;$argumentIndex++) {
                                [void]$earlyArgs.Add((Invoke-PhpExpr $node.Args[$argumentIndex]))
                            }
                            $state['DiscardPendingCall'] = $isDiscardedCall
                            $state['PreValidatedCallableCall'] = $true
                            try {
                                return (Invoke-PhpFunction $callName ($earlyArgs.ToArray()))
                            } finally {
                                $state['PreValidatedCallableCall'] = $false
                                $state['DiscardPendingCall'] = $false
                            }
                        }
                    }
                    if ($callbackName -ceq 'array_key_exists' -and -not $state.Functions.ContainsKey($callName) -and $node.Args.Count -eq 2 -and
                        $node.Args[0].Kind -notin @('named_argument','spread_argument') -and
                        $node.Args[1].Kind -in @('variable','dynamic_variable')) {
                        $akeKeyVal = Invoke-PhpExpr $node.Args[0]
                        $akeArrVal = Invoke-PhpExpr $node.Args[1]
                        if (-not (Is-PhpArray $akeArrVal)) {
                            Throw-PhpError 'TypeError' ('array_key_exists(): Argument #2 ($array) must be of type array, ' + (Get-PhpBuiltinTypeName $akeArrVal) + ' given')
                        }
                        if ($null -eq $akeKeyVal) {
                            Write-PhpDiagnostic 8192 'Using null as the key parameter for array_key_exists() is deprecated, use an empty string instead'
                            $akeKey = To-PhpKey ''
                        } else {
                            $akeKey = To-PhpKey $akeKeyVal
                        }
                        if ($akeKeyVal -is [double] -or $null -eq $akeKeyVal) {
                            $akeRecheck = Get-PhpCliQuietPath $node.Args[1] $true $false
                            if (-not $akeRecheck.Found -or -not (Is-PhpArray $akeRecheck.Value)) { return $false }
                            $akeArrVal = $akeRecheck.Value
                        }
                        return $akeArrVal.Items.Contains($akeKey)
                    }
                    if ($state.Functions.ContainsKey($callName)) {
                        $args=Evaluate-PhpUserArguments $node.Args $state.Functions[$callName]
                        $state['DiscardPendingCall'] = $isDiscardedCall
                        try {
                            return (Invoke-PhpCallable $state.Functions[$callName] $args $null)
                        } finally {
                            $state['DiscardPendingCall'] = $false
                        }
                    }
                    $prevBuiltinCallAlloc = [long]$state['ObjAllocCount']
                    $callArgs = Evaluate-PhpBuiltinArguments $node.Args $callName
                    $state['DiscardPendingCall'] = $isDiscardedCall
                    try {
                        $fnRet = Invoke-PhpFunction $callName $callArgs
                        if ($state.TrackedObjects.Count -gt 0 -and $state.TrackedObjects.Count -le 64 -and [long]$state['ObjAllocCount'] -ne $prevBuiltinCallAlloc) {
                            [void](Reclaim-PhpUnreachableObjects $fnRet $null $false $false)
                        }
                        return $fnRet
                    } finally {
                        $state['DiscardPendingCall'] = $false
                    }
                    } finally {
                        $state.Line = $oldCallLine
                    }
                }
                'method' {
                    $isDiscardedMethod = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                    if ($isDiscardedMethod) { $state['DiscardReturnTarget'] = $null }
                    $oldCallLine = $state.Line
                    if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) {
                        $state.Line = [long]$node.Line
                    }
                    try {
                    $base = Invoke-PhpChainBaseExpr $node.Base
                    if ([object]::ReferenceEquals($base, $script:ALLPhpNullsafeSentinel)) { return (Return-PhpNullsafeShortCircuit) }
                    if ($node.NullSafe -and $null -eq $base) { return (Return-PhpNullsafeShortCircuit) }
                    $prevMethNsD = [int]$state['NullsafeChainDepth']
                    $state['NullsafeChainDepth'] = 0
                    $methodBaseTempRoot = $state.ReferenceTemporaryRoots.Count
                    if ($null -ne $base -and $base -is [pscustomobject]) { [void]$state.ReferenceTemporaryRoots.Add($base) }
                    try {
                    if ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr) {
                        $rawInstMName = Invoke-PhpExpr $node.NameExpr
                        if (-not (Is-PhpStringValue $rawInstMName)) { Throw-PhpError 'Error' 'Method name must be a string' }
                        $methodName = To-PhpText $rawInstMName
                        $instNulIdx = $methodName.IndexOf([char]0)
                        if ($instNulIdx -ge 0) { $methodName = $methodName.Substring(0, $instNulIdx) }
                    } else {
                        $methodName = [string]$node.Name
                    }
                    if ($null -ne $base -and $base.PSObject.Properties['PhpType'] -and $base.PhpType -in @('closure','first_class_callable') -and
                        (Test-PhpNameEqual $methodName '__invoke')) {
                        $state['DiscardPendingCall'] = $isDiscardedMethod
                        $invCurStrict = ($null -ne $state.ActiveSourceUnit -and [bool]$state.ActiveSourceUnit.StrictTypes)
                        $invPolicy = New-PhpCallPolicy $invCurStrict 'InternalCallback' $false
                        if ($base.PhpType -ceq 'first_class_callable') {
                            $fccDefInv = Get-PhpFccSignatureDef $base
                            $invArgs = if ($null -ne $fccDefInv) { Evaluate-PhpUserArguments $node.Args $fccDefInv } else { @($node.Args | ForEach-Object { Invoke-PhpExpr $_ }) }
                            return (Invoke-PhpValueCallable $base $invArgs '' $invPolicy $true)
                        }
                        $invArgs = Evaluate-PhpUserArguments $node.Args $base.Definition
                        return (Invoke-PhpCallable $base.Definition $invArgs $base.BoundThis '' $base $false $invPolicy)
                    }
                    if ($null -ne $base -and $base.PSObject.Properties['PhpType'] -and $base.PhpType -in @('closure','first_class_callable') -and
                        (Test-PhpNameEqual $methodName 'bindTo')) {
                        $bindArgs = @()
                        foreach ($argNode in $node.Args) {
                            $bindArgs += ,(Invoke-PhpExpr $argNode)
                        }
                        if ($bindArgs.Count -lt 1 -or $bindArgs.Count -gt 2) {
                            Throw-PhpError 'ArgumentCountError' ('Closure::bindTo() expects between 1 and 2 arguments, ' + $bindArgs.Count + ' given')
                        }
                        return (Invoke-PhpClosureRebind $base $bindArgs[0] ($bindArgs.Count -ge 2) $(if ($bindArgs.Count -ge 2) { $bindArgs[1] } else { $null }) 'Closure::bindTo')
                    }
                    if ($null -ne $base -and $base.PSObject.Properties['PhpType'] -and $base.PhpType -in @('closure','first_class_callable') -and
                        (Test-PhpNameEqual $methodName 'call')) {
                        $callTargetDef = if ($base.PhpType -ceq 'closure') { $base.Definition } else { Get-PhpFccSignatureDef $base }
                        if ($node.Args.Count -ge 1 -and $node.Args[0].Kind -cne 'spread_argument') {
                            $firstArgNode = $node.Args[0]
                            $newThis = if ($firstArgNode.Kind -ceq 'named_argument') { Invoke-PhpExpr $firstArgNode.Expr } else { Invoke-PhpExpr $firstArgNode }
                            $ntIsObj = (Is-PhpObject $newThis) -or ($null -ne $newThis -and $newThis -is [pscustomobject] -and $newThis.PSObject.Properties['PhpType'] -and $newThis.PhpType -in @('closure','first_class_callable'))
                            if (-not $ntIsObj) {
                                Throw-PhpError 'TypeError' ('Closure::call(): Argument #1 ($newThis) must be of type object, ' + (Get-PhpBuiltinTypeName $newThis) + ' given')
                            }
                            $restAst = if ($node.Args.Count -gt 1) { @($node.Args[1..($node.Args.Count - 1)]) } else { @() }
                            $fwdArgs = if ($restAst.Count -gt 0) {
                                if ($null -ne $callTargetDef) { Evaluate-PhpUserArguments $restAst $callTargetDef } else { @($restAst | ForEach-Object { Invoke-PhpExpr $_ }) }
                            } else { @() }
                        } else {
                            $callRawArgs = Evaluate-PhpBuiltinArguments $node.Args 'Closure::call'
                            if ($callRawArgs.Count -lt 1) {
                                Throw-PhpError 'ArgumentCountError' 'Closure::call() expects at least 1 argument, 0 given'
                            }
                            $newThis = $callRawArgs[0]
                            $ntIsObj = (Is-PhpObject $newThis) -or ($null -ne $newThis -and $newThis -is [pscustomobject] -and $newThis.PSObject.Properties['PhpType'] -and $newThis.PhpType -in @('closure','first_class_callable'))
                            if (-not $ntIsObj) {
                                Throw-PhpError 'TypeError' ('Closure::call(): Argument #1 ($newThis) must be of type object, ' + (Get-PhpBuiltinTypeName $newThis) + ' given')
                            }
                            $fwdArgs = if ($callRawArgs.Count -gt 1) { @($callRawArgs[1..($callRawArgs.Count - 1)]) } else { @() }
                        }
                        if ($base.PhpType -ceq 'closure') {
                            $reboundCl = Invoke-PhpClosureRebind $base $newThis $true $newThis 'Closure::call'
                            if ($null -eq $reboundCl) { return $null }
                            $state['DiscardPendingCall'] = $isDiscardedMethod
                            return (Invoke-PhpCallable $reboundCl.Definition $fwdArgs $reboundCl.BoundThis '' $reboundCl)
                        }
                        $hasScopeForFccCall = ($base.Mode -cne 'method')
                        $reboundFcc = Invoke-PhpClosureRebind $base $newThis $hasScopeForFccCall $(if ($hasScopeForFccCall) { $newThis } else { $null }) 'Closure::call'
                        if ($null -eq $reboundFcc) { return $null }
                        $state['DiscardPendingCall'] = $isDiscardedMethod
                        return (Invoke-PhpValueCallable $reboundFcc $fwdArgs)
                    }
                    if (-not (Is-PhpObject $base)) {
                        $nonObjInstType = if ($base -is [bool]) { if ($base) { 'true' } else { 'false' } } else { Get-PhpBuiltinTypeName $base }
                        Throw-PhpError 'Error' ('Call to a member function ' + $methodName + '() on ' + $nonObjInstType) 'ALL PHP: Method call requires object'
                    }
                    $def=Find-OptionalPhpMethodForScope $base.Class $methodName
                    if ($null -ne $def -and -not (Test-PhpVisibilityAllowed $def.Visibility $def.Owner 'method' $def.Name)) {
                        if ($null -ne (Find-OptionalPhpMethod $base.Class '__call')) { $def = $null }
                    }
                    if ($null -ne $def) {
                        if ([bool]$def.Abstract) {
                            Throw-PhpError 'Error' ('Cannot call abstract method ' + (Format-PhpClassDisplayName $def.Owner) + '::' + $def.Name + '()') 'ALL PHP: Cannot invoke an abstract method'
                        }
                        $args=Evaluate-PhpUserArguments $node.Args $def
                        $state['DiscardPendingCall'] = $isDiscardedMethod
                        $mRet = Invoke-PhpMethod $base $methodName $args
                        if ($node.Base.Kind -notin @('variable','dynamic_variable','property','static_property','index') -and $state.TrackedObjects.Count -gt 0) {
                            [void](Reclaim-PhpUnreachableObjects $mRet $null $false $true)
                        }
                        return $mRet
                    }
                    $magic=Find-OptionalPhpMethod $base.Class '__call'
                    if ($null -eq $magic) {
                        $rawAnyM = Find-OptionalPhpMethod $base.Class $methodName
                        if ($null -ne $rawAnyM -and -not (Test-PhpVisibilityAllowed $rawAnyM.Visibility $rawAnyM.Owner 'method' $rawAnyM.Name)) {
                            Assert-PhpVisibility $rawAnyM.Visibility $rawAnyM.Owner 'method' $rawAnyM.Name
                        }
                        if ($state.PreludeLoaded -and (Test-PhpInstanceOf $base.Class 'IteratorIterator') -and $base.PSObject.Properties['InnerIterator'] -and $null -ne $base.InnerIterator) {
                            $itInnerCur = $base
                            $itGuard = 0
                            while ($itGuard -lt 64 -and $null -ne $itInnerCur -and (Is-PhpObject $itInnerCur) -and (Test-PhpInstanceOf $itInnerCur.Class 'IteratorIterator') -and $itInnerCur.PSObject.Properties['InnerIterator'] -and $null -ne $itInnerCur.InnerIterator) {
                                $itInnerCur = $itInnerCur.InnerIterator
                                $itGuard++
                                if (-not (Is-PhpObject $itInnerCur)) { break }
                                $itInnerDef = Find-OptionalPhpMethodForScope $itInnerCur.Class $methodName
                                if ($null -ne $itInnerDef -and -not (Test-PhpVisibilityAllowed $itInnerDef.Visibility $itInnerDef.Owner 'method' $itInnerDef.Name)) {
                                    if (-not (Test-PhpNameEqual $methodName '__call') -and $null -ne (Find-OptionalPhpMethod $itInnerCur.Class '__call')) { $itInnerDef = $null }
                                }
                                if ($null -ne $itInnerDef) {
                                    if ([bool]$itInnerDef.Abstract) {
                                        Throw-PhpError 'Error' ('Cannot call abstract method ' + (Format-PhpClassDisplayName $itInnerDef.Owner) + '::' + $itInnerDef.Name + '()') 'ALL PHP: Cannot invoke an abstract method'
                                    }
                                    $itArgs = Evaluate-PhpUserArguments $node.Args $itInnerDef
                                    $state['DiscardPendingCall'] = $isDiscardedMethod
                                    $itRet = Invoke-PhpMethod $itInnerCur $methodName $itArgs
                                    if ($node.Base.Kind -notin @('variable','dynamic_variable','property','static_property','index') -and $state.TrackedObjects.Count -gt 0) {
                                        [void](Reclaim-PhpUnreachableObjects $itRet $null $false $true)
                                    }
                                    return $itRet
                                }
                                if (-not (Test-PhpNameEqual $methodName '__call') -and $null -ne (Find-OptionalPhpMethod $itInnerCur.Class '__call')) {
                                    $itCollected = ConvertTo-PhpCallCollectedArray $node.Args
                                    $state['DiscardPendingCall'] = $isDiscardedMethod
                                    $state['DiscardMagicMethodName'] = $methodName
                                    return (Invoke-PhpMethod $itInnerCur '__call' @($methodName, $itCollected))
                                }
                            }
                        }
                        Throw-PhpError 'Error' ('Call to undefined method ' + (Format-PhpClassDisplayName $base.Class) + '::' + $methodName + '()') "ALL PHP: Undefined method '$methodName'"
                    }
                    $collected=ConvertTo-PhpCallCollectedArray $node.Args
                    $state['DiscardPendingCall'] = $isDiscardedMethod
                    $state['DiscardMagicMethodName'] = $methodName
                    return (Invoke-PhpMethod $base '__call' @($methodName,$collected))
                    } finally {
                        Remove-PhpReferenceTemporaryRoots $methodBaseTempRoot
                        $state['NullsafeChainDepth'] = $prevMethNsD
                    }
                    } finally {
                        $state['DiscardPendingCall'] = $false
                        $state.Line = $oldCallLine
                    }
                }
                'new' {
                    if ($node.PSObject.Properties['AnonymousClass'] -and $null -ne $node.AnonymousClass) {
                        if (-not $state.Classes.ContainsKey($node.AnonymousClass.Name)) {
                            Register-PhpClass $node.AnonymousClass
                        }
                        $className = [string]$node.AnonymousClass.Name
                    } elseif ($node.PSObject.Properties['ClassExpr'] -and $null -ne $node.ClassExpr) {
                        $rawClass = Invoke-PhpExpr $node.ClassExpr
                        if (Is-PhpObject $rawClass) { $className = [string]$rawClass.Class }
                        elseif (Is-PhpStringValue $rawClass) { $className = (To-PhpText $rawClass).TrimStart('\') }
                        else { Throw-PhpError 'Error' 'Class name must be a valid object or a string' }
                    } else {
                        $className=Resolve-PhpClass $node.Name
                    }
                    if ($phpPreludeTriggers.Contains($className)) { Ensure-PhpPrelude }
                    if ($className -ine 'stdClass' -and -not $state.Classes.ContainsKey($className) -and -not $state.Interfaces.ContainsKey($className) -and -not $state.Traits.ContainsKey($className)) {
                        [void](Invoke-PhpAutoload $className)
                    }
                    if ($state.Interfaces.ContainsKey($className)) {
                        Throw-PhpError 'Error' ('Cannot instantiate interface ' + (Format-PhpClassDisplayName $className)) "ALL PHP: Cannot instantiate interface '$className'"
                    }
                    if ($state.Traits.ContainsKey($className)) {
                        Throw-PhpError 'Error' ('Cannot instantiate trait ' + (Format-PhpClassDisplayName $className)) "ALL PHP: Cannot instantiate trait '$className'"
                    }
                    if ($className -ine 'stdClass' -and -not $state.Classes.ContainsKey($className)) {
                        Throw-PhpError 'Error' ('Class "' + $className + '" not found') "ALL PHP: Undefined class '$className'"
                    }
                    if ($state.Classes.ContainsKey($className)) { $className=[string]$state.Classes[$className].Name }
                    if ($className -ceq 'Closure') {
                        Throw-PhpError 'Error' 'Instantiation of class Closure is not allowed' 'ALL PHP: Instantiation of class Closure is not allowed'
                    }
                    if ($className -ceq 'Generator') {
                        Throw-PhpError 'Error' 'The "Generator" class is reserved for internal use and cannot be manually instantiated' 'ALL PHP: Cannot instantiate Generator'
                    }
                    if ($state.Classes.ContainsKey($className) -and
                        $state.Classes[$className].PSObject.Properties['Enum'] -and
                        $state.Classes[$className].Enum) {
                        Throw-PhpError 'Error' ('Cannot instantiate enum ' + (Format-PhpClassDisplayName $className)) 'ALL PHP: Cannot instantiate enum'
                    }
                    if ($className -eq 'stdClass') {
                        $stdObj = New-PhpStdObject
                        if ($node.Args.Count -gt 0) {
                            $stdRoot = $state.ReferenceTemporaryRoots.Count
                            [void]$state.ReferenceTemporaryRoots.Add($stdObj)
                            $stdSucceeded = $false
                            try {
                                if ($isCli -or $PhpDiagnostics) {
                                    try {
                                        $stdCollected = ConvertTo-PhpCallCollectedArray $node.Args
                                    } catch {
                                        if ($state.TrackedObjects.Count -gt 0 -and $state.TrackedObjects.Count -le 64 -and -not [bool]$state.DestructorsRan -and -not ($isCli -and (Test-PhpCliExit $_)) -and -not (Test-PhpGeneratorYield $_) -and -not (Test-PhpGeneratorYieldFrom $_)) {
                                            Reclaim-PhpUnreachableObjects $null $null $false $false
                                        }
                                        throw
                                    }
                                    foreach ($sk in $stdCollected.Items.Keys) {
                                        if (-not $sk.IsInteger) {
                                            Throw-PhpError 'Error' ('Unknown named parameter $' + (Get-PhpHostText $sk.BytesValue))
                                        }
                                    }
                                } else {
                                    throw 'ALL PHP: stdClass constructor takes no arguments'
                                }
                                $stdSucceeded = $true
                            } finally {
                                Remove-PhpReferenceTemporaryRoots $stdRoot
                                if (-not $stdSucceeded) {
                                    $stdObj | Add-Member -NotePropertyName Destructed -NotePropertyValue $true -Force
                                    [void]$state.TrackedObjects.Remove($stdObj)
                                    if ($stdObj.Id -gt 0) { $state.FreeObjectIds.Push([long]$stdObj.Id) }
                                }
                            }
                        }
                        return $stdObj
                    }
                    $chain=Get-PhpClassChain $className
                    if ($state.Classes[$className].Abstract) {
                        Throw-PhpError 'Error' ('Cannot instantiate abstract class ' + (Format-PhpClassDisplayName $className)) "ALL PHP: Cannot instantiate abstract class '$className'"
                    }
                    if (-not $state.ParsingInternalPrelude) {
                        for ($ciConst = $chain.Count - 1; $ciConst -ge 0; $ciConst--) {
                            foreach ($ck in @($chain[$ciConst].Constants.Keys)) {
                                [void](Evaluate-PhpLazyConstantEntry $chain[$ciConst].Constants[$ck] $ck)
                            }
                        }
                        Ensure-PhpClassStaticsInitialized $className
                    }
                    $construct=$null
                    try { $construct=Find-PhpMethod $className '__construct' }
                    catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        if ($_.Exception.Message -notlike 'ALL PHP: Undefined method*') { throw }
                    }
                    if ($null -ne $construct -and -not (Test-PhpVisibilityAllowed $construct.Visibility $construct.Owner 'method' '__construct')) {
                        $scope = if ([string]::IsNullOrEmpty([string]$state.ClassContext)) { 'global scope' } else { 'scope ' + (Format-PhpClassDisplayName $state.ClassContext) }
                        Throw-PhpError 'Error' ('Call to ' + $construct.Visibility + ' ' + (Format-PhpClassDisplayName $construct.Owner) + '::__construct() from ' + $scope) ('ALL PHP: Cannot access ' + $construct.Visibility + ' member')
                    }
                    $object=[pscustomobject]@{
                        PhpType='object'; Id=[long]0; Class=$className
                        Props=[System.Collections.Generic.Dictionary[string,object]]::new(
                            [System.StringComparer]::Ordinal)
                        PrivateProps=[System.Collections.Generic.Dictionary[string,object]]::new(
                            [System.StringComparer]::Ordinal)
                        UnsetProps=[System.Collections.Generic.HashSet[string]]::new(
                            [System.StringComparer]::Ordinal)
                    }
                    if (-not $state.ParsingInternalPrelude) {
                        if ($state.GeneratorReplayMute -gt 0) {
                            $object | Add-Member -NotePropertyName ReplayMutedAlloc -NotePropertyValue $true -Force
                        }
                        [void]$state.TrackedObjects.Add($object)
                        $state['ObjAllocCount'] = [long]$state['ObjAllocCount'] + 1
                    }
                    $newObjRoot = $state.ReferenceTemporaryRoots.Count
                    [void]$state.ReferenceTemporaryRoots.Add($object)
                    $ctorSucceeded = $false
                    try {
                        Initialize-PhpObjectProperties $object $chain $true
                        $object.Id = New-PhpObjectId
                        if ($state.PreludeLoaded -and (Test-PhpInstanceOf $className 'Throwable')) {
                            Initialize-PhpThrowable $object
                        }
                        if ($null -ne $construct) {
                            try {
                                $callArgs=Evaluate-PhpUserArguments $node.Args $construct
                            } catch {
                                if ($state.TrackedObjects.Count -gt 0 -and $state.TrackedObjects.Count -le 64 -and -not [bool]$state.DestructorsRan -and -not ($isCli -and (Test-PhpCliExit $_)) -and -not (Test-PhpGeneratorYield $_) -and -not (Test-PhpGeneratorYieldFrom $_)) {
                                    Reclaim-PhpUnreachableObjects $null $null $false $false
                                }
                                throw
                            }
                            $prevNewCtorLine = $state.Line
                            if ($node.PSObject.Properties['CtorLine'] -and $null -ne $node.CtorLine -and [long]$node.CtorLine -gt 0) {
                                $state.Line = [long]$node.CtorLine
                            }
                            try {
                                [void](Invoke-PhpCallable $construct $callArgs $object $construct.Owner $null $false (Get-PhpDirectCallPolicy) 'Only variables should be assigned by reference' $false $className)
                            } finally {
                                $state.Line = $prevNewCtorLine
                            }
                        } elseif ($node.Args.Count -gt 0) {
                            try {
                                $expandedCtorArgs=ConvertTo-PhpCallCollectedArray $node.Args
                            } catch {
                                if ($state.TrackedObjects.Count -gt 0 -and $state.TrackedObjects.Count -le 64 -and -not [bool]$state.DestructorsRan -and -not ($isCli -and (Test-PhpCliExit $_)) -and -not (Test-PhpGeneratorYield $_) -and -not (Test-PhpGeneratorYieldFrom $_)) {
                                    Reclaim-PhpUnreachableObjects $null $null $false $false
                                }
                                throw
                            }
                            foreach ($ck in $expandedCtorArgs.Items.Keys) {
                                if (-not $ck.IsInteger) {
                                    Throw-PhpError 'Error' ('Unknown named parameter $' + (Get-PhpHostText $ck.BytesValue))
                                }
                            }
                            if (-not $isCli -and -not $PhpDiagnostics -and $expandedCtorArgs.Items.Count -gt 0) {
                                throw 'ALL PHP: Constructor arguments without __construct are not supported'
                            }
                        }
                        $ctorSucceeded = $true
                    } finally {
                        Remove-PhpReferenceTemporaryRoots $newObjRoot
                        if (-not $ctorSucceeded) {
                            $object | Add-Member -NotePropertyName Destructed -NotePropertyValue $true -Force
                            [void]$state.TrackedObjects.Remove($object)
                            if ($object.Id -gt 0) { $state.FreeObjectIds.Push([long]$object.Id) }
                        }
                    }
                    if ($null -ne (Find-OptionalPhpMethod $className '__destruct')) {
                        $object | Add-Member -NotePropertyName Destructed -NotePropertyValue $false -Force
                        [void]$state.LiveObjects.Add($object)
                        $state['HasDestructibleTracked'] = $true
                        Add-PhpGcPossibleRoot $object
                    } elseif ($className -cne 'stdClass' -and $className -cne 'WeakReference' -and ($object.Props.Count -gt 0 -or $object.PrivateProps.Count -gt 0)) {
                        Add-PhpGcPossibleRoot $object
                    }
                    return $object
                }
                'unary' {
                    $value = Invoke-PhpExpr $node.Arg
                    switch ($node.Op) {
                        '!' { return (-not (Is-Truthy $value)) }
                        '+' {
                            if (Test-PhpBcMathNumber $value) { return (Invoke-PhpBcMathUnaryOp $value '+') }
                            if (Test-PhpGmpObject $value) { return (Invoke-PhpGmpUnaryOp $value '+') }
                            return (Convert-PhpUnaryNumericOperand $value '+')
                        }
                        '-' {
                            if (Test-PhpBcMathNumber $value) { return (Invoke-PhpBcMathUnaryOp $value '-') }
                            if (Test-PhpGmpObject $value) { return (Invoke-PhpGmpUnaryOp $value '-') }
                            return (Php-Neg (Convert-PhpUnaryNumericOperand $value '-'))
                        }
                        '~' {
                            if (Test-PhpGmpObject $value) { return (Invoke-PhpGmpUnaryOp $value '~') }
                            if (Is-PhpStringValue $value) { return (To-PhpBytes $value).BitwiseNot() };return [long](-bnot (ConvertTo-PhpModOperandInt (Convert-PhpUnaryNumericOperand $value '~')))
                        }
                    }
                }
                'ternary' {
                    $testValue = Invoke-PhpExpr $node.Test
                    if (Is-Truthy $testValue) {
                        if ($null -eq $node.Yes) { return $testValue }
                        return (Invoke-PhpExpr $node.Yes)
                    }
                    return (Invoke-PhpExpr $node.No)
                }
                'match' {
                    $subjectValue = Invoke-PhpExpr $node.Subject
                    $defaultArm = $null
                    foreach ($arm in $node.Arms) {
                        if ($arm.IsDefault) {
                            $defaultArm = $arm
                            continue
                        }
                        foreach ($pattern in $arm.Patterns) {
                            if (Is-StrictEqual $subjectValue (Invoke-PhpExpr $pattern)) {
                                return (Invoke-PhpExpr $arm.Value)
                            }
                        }
                    }
                    if ($null -ne $defaultArm) { return (Invoke-PhpExpr $defaultArm.Value) }
                    Throw-PhpError 'UnhandledMatchError' ('Unhandled match case ' + (Format-PhpMatchValue $subjectValue)) 'ALL PHP: UnhandledMatchError'
                }
                'binary' {
                    if ($node.Op -ceq '??') {
                        if ($node.Left.Kind -in @('index','property')) {
                            $quiet = Get-PhpCliQuietPath $node.Left $true
                            if ($quiet.Found -and $null -ne $quiet.Value) { return $quiet.Value }
                            return (Invoke-PhpExpr $node.Right)
                        }
                        $leftValue = $null
                        $state.QuietDepth++
                        try { $leftValue = Invoke-PhpExpr $node.Left }
                        catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                            if ($_.Exception.Message -notlike 'ALL PHP: Undefined *') { throw }
                        }
                        finally { $state.QuietDepth-- }
                        if ($null -ne $leftValue) { return $leftValue }
                        return (Invoke-PhpExpr $node.Right)
                    }
                    if ($node.Op -in @('&&','and')) {
                        if (-not (Is-Truthy (Invoke-PhpExpr $node.Left))) { return $false }
                        return (Is-Truthy (Invoke-PhpExpr $node.Right))
                    }
                    if ($node.Op -in @('||','or')) {
                        if (Is-Truthy (Invoke-PhpExpr $node.Left)) { return $true }
                        return (Is-Truthy (Invoke-PhpExpr $node.Right))
                    }
                    if ($node.Op -ceq '|>') {
                        $isDiscardedPipe = [object]::ReferenceEquals($node, $state['DiscardReturnTarget'])
                        if ($isDiscardedPipe) { $state['DiscardReturnTarget'] = $null }
                        $lhsVal = Invoke-PhpExpr $node.Left
                        $rhsVal = Invoke-PhpExpr $node.Right
                        $oldPipeLine = $state.Line
                        if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) {
                            $state.Line = [long]$node.Line
                        }
                        try {
                            return (Invoke-PhpPipeOperator $lhsVal $rhsVal $isDiscardedPipe)
                        } finally {
                            $state.Line = $oldPipeLine
                        }
                    }
                    if ($node.Op -ceq 'instanceof') {
                        $a = Invoke-PhpExpr $node.Left
                        $targetCls = ''
                        if ($node.Right.Kind -ceq 'class_name') {
                            $targetCls = (Resolve-PhpClass ([string]$node.Right.Name)).TrimStart('\')
                        } else {
                            $b = Invoke-PhpExpr $node.Right
                            if (-not (Is-PhpStringValue $b) -and -not (Is-PhpObject $b)) { throw 'ALL PHP: instanceof class name required' }
                            $targetCls = if (Is-PhpObject $b) { [string]$b.Class } else { (Get-PhpHostText $b).TrimStart('\') }
                        }
                        if ($null -ne $a -and $a.PSObject.Properties['PhpType'] -and $a.PhpType -in @('closure','first_class_callable')) {
                            return (Test-PhpNameEqual $targetCls 'Closure')
                        }
                        if (-not (Is-PhpObject $a)) { return $false }
                        return (Test-PhpInstanceOf $a.Class $targetCls)
                    }
                    $binChain = $null
                    $accVal = $null
                    $firstChainLeft = $null
                    $isFirstChainStep = $false
                    if ($node.Left -is [pscustomobject] -and $node.Left.Kind -ceq 'binary' -and
                        $node.Left.Op -notin @('??','&&','and','||','or','|>','instanceof','<','<=','>','>=','==','!=','<>','===','!==')) {
                        $binChain = [System.Collections.Generic.Stack[object]]::new()
                        $curBin = $node
                        while ($curBin -is [pscustomobject] -and $curBin.Kind -ceq 'binary' -and
                               $curBin.Op -notin @('??','&&','and','||','or','|>','instanceof','<','<=','>','>=','==','!=','<>','===','!==')) {
                            $binChain.Push($curBin)
                            $curBin = $curBin.Left
                        }
                        $firstChainLeft = $curBin
                        $isFirstChainStep = $true
                        $accVal = Invoke-PhpExpr $curBin
                    }
                    while ($true) {
                        if ($null -ne $binChain) {
                            $curNode = $binChain.Pop()
                            $a = $accVal
                            $b = Invoke-PhpExpr $curNode.Right
                            $curOp = $curNode.Op
                            $concatLeftNode = if ($isFirstChainStep) { $firstChainLeft } else { $null }
                            $concatRightNode = $curNode.Right
                            $isFirstChainStep = $false
                        } else {
                            $curOp = $node.Op
                            $concatLeftNode = $node.Left
                            $concatRightNode = $node.Right
                            if ($node.Left.Kind -ceq 'variable' -and $node.Left.Name -cne 'this' -and $node.Left.Name -cne 'GLOBALS' -and
                                $node.Right.Kind -notin @('literal','variable','class_name','class_const')) {
                                $b = Invoke-PhpExpr $node.Right
                                $a = Invoke-PhpExpr $node.Left
                            } else {
                                $a = Invoke-PhpExpr $node.Left
                                $b = Invoke-PhpExpr $node.Right
                            }
                        }
                        $stepRes = switch ($curOp) {
                            'xor' { ([bool](Is-Truthy $a) -ne [bool](Is-Truthy $b)) }
                            '**' {
                                if ((Test-PhpBcMathNumber $a) -or (Test-PhpBcMathNumber $b)) { Invoke-PhpBcMathBinaryOp $a $b '**' }
                                elseif ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) { Invoke-PhpGmpBinaryOp $a $b '**' }
                                else { $nums = Convert-PhpBinaryNumericOperands $a $b '**'; (Php-Pow $nums[0] $nums[1]) }
                            }
                            '.' {
                                $ba = To-PhpBytes $a
                                $bb = To-PhpBytes $b
                                if ($state.MemoryLimitBytes -ge 0 -and ($ba.Length + $bb.Length) -gt 65536) {
                                    Add-PhpMemoryAllocation ($ba.Length + $bb.Length) $true
                                    $keepKinds = @('variable','dynamic_variable','property','static_property','index','const','class_const')
                                    if ($ba.Length -gt 65536 -and ($null -eq $concatLeftNode -or $concatLeftNode.Kind -notin $keepKinds)) {
                                        Free-PhpMemoryAllocation $ba.Length
                                    }
                                    if ($bb.Length -gt 65536 -and ($null -eq $concatRightNode -or $concatRightNode.Kind -notin $keepKinds)) {
                                        Free-PhpMemoryAllocation $bb.Length
                                    }
                                }
                                $ba.Concat($bb)
                            }
                            '+' {
                                if ((Is-PhpArray $a) -and (Is-PhpArray $b)) {
                                    $union = Copy-PhpValue $a
                                    foreach ($key in $b.Items.Keys) {
                                        if (-not $union.Items.Contains($key)) {
                                            [void](Set-PhpArrayItem $union (Get-PhpKeyValue $key) $b.Items[$key] $false)
                                        }
                                    }
                                    $union
                                } elseif ((Test-PhpBcMathNumber $a) -or (Test-PhpBcMathNumber $b)) {
                                    Invoke-PhpBcMathBinaryOp $a $b '+'
                                } elseif ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) {
                                    Invoke-PhpGmpBinaryOp $a $b '+'
                                } else {
                                    $nums = Convert-PhpBinaryNumericOperands $a $b '+'
                                    (Php-Add $nums[0] $nums[1])
                                }
                            }
                            '-' {
                                if ((Test-PhpBcMathNumber $a) -or (Test-PhpBcMathNumber $b)) { Invoke-PhpBcMathBinaryOp $a $b '-' }
                                elseif ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) { Invoke-PhpGmpBinaryOp $a $b '-' }
                                else { $nums = Convert-PhpBinaryNumericOperands $a $b '-'; (Php-Sub $nums[0] $nums[1]) }
                            }
                            '*' {
                                if ((Test-PhpBcMathNumber $a) -or (Test-PhpBcMathNumber $b)) { Invoke-PhpBcMathBinaryOp $a $b '*' }
                                elseif ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) { Invoke-PhpGmpBinaryOp $a $b '*' }
                                else { $nums = Convert-PhpBinaryNumericOperands $a $b '*'; (Php-Mul $nums[0] $nums[1]) }
                            }
                            '/' {
                                if ((Test-PhpBcMathNumber $a) -or (Test-PhpBcMathNumber $b)) { Invoke-PhpBcMathBinaryOp $a $b '/' }
                                elseif ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) { Invoke-PhpGmpBinaryOp $a $b '/' }
                                else { $nums = Convert-PhpBinaryNumericOperands $a $b '/'; (Php-Div $nums[0] $nums[1]) }
                            }
                            '%' {
                                if ((Test-PhpBcMathNumber $a) -or (Test-PhpBcMathNumber $b)) { Invoke-PhpBcMathBinaryOp $a $b '%' }
                                elseif ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) { Invoke-PhpGmpBinaryOp $a $b '%' }
                                else { Assert-PhpBinaryNumericOperands $a $b '%'; (Php-Mod $a $b) }
                            }
                            '==' { (Php-Equal $a $b $false) }
                            '!=' { (-not (Php-Equal $a $b $false)) }
                            '<>' { (-not (Php-Equal $a $b $false)) }
                            '===' { (Is-StrictEqual $a $b) }
                            '!==' { (-not (Is-StrictEqual $a $b)) }
                            '<' { (Test-PhpRelation $a $b '<') }
                            '<=' { (Test-PhpRelation $a $b '<=') }
                            '>' { (Test-PhpRelation $a $b '>') }
                            '>=' { (Test-PhpRelation $a $b '>=') }
                            '<=>' { $spCmp = Compare-Values $a $b; if ($spCmp -eq [int]::MaxValue) { [long]1 } else { [long]$spCmp } }
                            '<<' {
                                if ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) { Invoke-PhpGmpBinaryOp $a $b '<<' }
                                else { Assert-PhpBinaryNumericOperands $a $b '<<'; (Php-Shift $a $b $true) }
                            }
                            '>>' {
                                if ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) { Invoke-PhpGmpBinaryOp $a $b '>>' }
                                else { Assert-PhpBinaryNumericOperands $a $b '>>'; (Php-Shift $a $b $false) }
                            }
                            '&' {
                                if ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) { Invoke-PhpGmpBinaryOp $a $b '&' }
                                elseif ((Is-PhpStringValue $a) -and (Is-PhpStringValue $b)) { (To-PhpBytes $a).Bitwise((To-PhpBytes $b),[char]'&') }
                                else {
                                    Assert-PhpBinaryNumericOperands $a $b '&'
                                    [long]((ConvertTo-PhpModOperandInt $a) -band (ConvertTo-PhpModOperandInt $b))
                                }
                            }
                            '|' {
                                if ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) { Invoke-PhpGmpBinaryOp $a $b '|' }
                                elseif ((Is-PhpStringValue $a) -and (Is-PhpStringValue $b)) { (To-PhpBytes $a).Bitwise((To-PhpBytes $b),[char]'|') }
                                else {
                                    Assert-PhpBinaryNumericOperands $a $b '|'
                                    [long]((ConvertTo-PhpModOperandInt $a) -bor (ConvertTo-PhpModOperandInt $b))
                                }
                            }
                            '^' {
                                if ((Test-PhpGmpObject $a) -or (Test-PhpGmpObject $b)) { Invoke-PhpGmpBinaryOp $a $b '^' }
                                elseif ((Is-PhpStringValue $a) -and (Is-PhpStringValue $b)) { (To-PhpBytes $a).Bitwise((To-PhpBytes $b),[char]'^') }
                                else {
                                    Assert-PhpBinaryNumericOperands $a $b '^'
                                    [long]((ConvertTo-PhpModOperandInt $a) -bxor (ConvertTo-PhpModOperandInt $b))
                                }
                            }
                            'instanceof' {
                                if (-not (Is-PhpStringValue $b) -and -not (Is-PhpObject $b)) { throw 'ALL PHP: instanceof class name required' }
                                $targetCls = if (Is-PhpObject $b) { [string]$b.Class } else { (Get-PhpHostText $b).TrimStart('\') }
                                if ($null -ne $a -and $a.PSObject.Properties['PhpType'] -and $a.PhpType -in @('closure','first_class_callable')) {
                                    (Test-PhpNameEqual $targetCls 'Closure')
                                } elseif (-not (Is-PhpObject $a)) { $false }
                                else { (Test-PhpInstanceOf $a.Class $targetCls) }
                            }
                        }
                        if ($null -eq $binChain -or $binChain.Count -eq 0) { return $stepRes }
                        $accVal = $stepRes
                    }
                }
            }
            throw 'ALL PHP: Internal expression error'
        }
        function Invoke-PhpStatementList($stmtArray) {
            $stmtCount = $stmtArray.Count
            $idx = 0
            while ($idx -lt $stmtCount) {
                if ($state.Flow.Returned -or $null -ne $state.Flow.LoopControl) { return }
                $seekLbl = if ($state.Flow.ContainsKey('GotoLabel')) { $state.Flow['GotoLabel'] } else { $null }
                if ($null -ne $seekLbl) {
                    $foundIdx = -1
                    for ($si = 0; $si -lt $stmtCount; $si++) {
                        $cand = $stmtArray[$si]
                        if ($cand.Kind -ceq 'label' -and $cand.Name -ceq $seekLbl) {
                            $state.Flow['GotoLabel'] = $null
                            $foundIdx = $si + 1
                            break
                        }
                        if ($cand.PSObject.Properties['ContainsLabels'] -and $null -ne $cand.ContainsLabels -and $cand.ContainsLabels.Contains($seekLbl)) {
                            $foundIdx = $si
                            break
                        }
                    }
                    if ($foundIdx -lt 0) { return }
                    $idx = $foundIdx
                    if ($idx -ge $stmtCount) { return }
                }
                Invoke-PhpStatement $stmtArray[$idx]
                $idx++
            }
        }
        function Invoke-PhpTickIfDue {
            if ($null -eq $state -or [long]$state['TickInterval'] -le 0 -or [bool]$state['InTickFunction']) { return }
            $tfs = $state['TickFunctions']
            if ($null -eq $tfs -or $tfs.Count -eq 0) { return }
            $cnt = [long]$state['TickCounter'] + 1
            $state['TickCounter'] = $cnt
            if (($cnt % [long]$state['TickInterval']) -eq 0) {
                $state['InTickFunction'] = $true
                try {
                    foreach ($tf in @($tfs)) {
                        $state.NextCallbackInternalFrame = $false
                        [void](Invoke-PhpValueCallable $tf.Callback $tf.Args '' (Get-PhpDirectCallPolicy))
                    }
                } finally {
                    $state['InTickFunction'] = $false
                }
            }
        }
        function Complete-PhpSimpleAssign($targetNode, $value, [long]$prevAlloc) {
            $hadCompoundOld = ($targetNode.Kind -ceq 'variable' -and $state.Vars.ContainsKey($targetNode.Name) -and $null -ne $state.Vars[$targetNode.Name] -and $state.Vars[$targetNode.Name] -is [pscustomobject])
            $assignStmtTmpRoot = $state.ReferenceTemporaryRoots.Count
            if ($value -is [pscustomobject]) { [void]$state.ReferenceTemporaryRoots.Add($value) }
            try {
                Set-LValue $targetNode $value '='
            } catch {
                Remove-PhpReferenceTemporaryRoots $assignStmtTmpRoot
                $origStmtThrown = Get-PhpThrown $_
                if ($null -ne $origStmtThrown -and -not ($isCli -and (Test-PhpCliExit $_)) -and -not (Test-PhpGeneratorYield $_) -and -not (Test-PhpGeneratorYieldFrom $_) -and
                    $state.TrackedObjects.Count -gt 0 -and ([bool]$state['HasDestructibleTracked'] -or $state.TrackedObjects.Count -le 64)) {
                    [void](Reclaim-PhpUnreachableObjects $null $null $false $true)
                }
                throw
            } finally {
                Remove-PhpReferenceTemporaryRoots $assignStmtTmpRoot
            }
            if ($state.TrackedObjects.Count -gt 0) {
                if ([bool]$state.GcEnabled -and [long]$state['GcRootBufferCount'] -ge 10000) {
                    [void](Reclaim-PhpUnreachableObjects $null $null $false $true)
                } elseif (([bool]$state['HasDestructibleTracked'] -or $state.TrackedObjects.Count -le 64) -and
                    ([bool]$state['HasDestructibleTracked'] -or $state.ActiveWeakMaps.Count -gt 0 -or $state.WeakRefSingletons.Count -gt 0 -or $hadCompoundOld -or [long]$state['ObjAllocCount'] -ne [long]$state['LastAutoReclaimAlloc'] -or [long]$state['LastGcCollected'] -ne 0) -and
                    $state.ReferenceTemporaryRoots.Count -le [int]$state['ForeachTempRootCount'] -and ($hadCompoundOld -or [long]$state['ObjAllocCount'] -ne $prevAlloc)) {
                    [void](Reclaim-PhpUnreachableObjects $null $null $false (-not ($hadCompoundOld -and $state.TrackedObjects.Count -le 64)))
                }
            }
        }
        function Invoke-PhpStatement($node) {
            if ([long]$state['TickInterval'] -eq 0 -and $state.MaxSteps -eq [long]::MaxValue -and (($state.Steps + 1) -band 1023) -ne 0) {
                $sk = $node.Kind
                if ($sk -ceq 'block') {
                    $state.Steps++
                    if ($null -ne $node.Line) { $state.Line = $node.Line }
                    Invoke-PhpStatementList $node.Body
                    return
                }
                if ($sk -ceq 'echo') {
                    $state.Steps++
                    if ($null -ne $node.Line) { $state.Line = $node.Line }
                    foreach ($e in $node.Args) { Write-PhpBytes (Invoke-PhpExpr $e) }
                    return
                }
                if ($sk -ceq 'assign' -and $node.Op -ceq '=' -and $node.Target.Kind -ceq 'variable' -and $node.Target.Name -cne 'this' -and $node.Target.Name -cnotin @('_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0) {
                    $state.Steps++
                    if ($null -ne $node.Line) { $state.Line = $node.Line }
                    $prevA = [long]$state['ObjAllocCount']
                    $fv = Invoke-PhpExpr $node.Value
                    $fn = $node.Target.Name
                    if (-not ($fv -is [pscustomobject]) -and $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and (-not $state.Vars.ContainsKey($fn) -or -not ($state.Vars[$fn] -is [pscustomobject]))) {
                        $state.Vars[$fn] = if ($fv -is [string]) { [AllPhp.ByteValues.PhpBytes]::FromUtf8($fv) } else { $fv }
                        if ($state.TrackedObjects.Count -gt 0) {
                            if ([bool]$state.GcEnabled -and [long]$state['GcRootBufferCount'] -ge 10000) {
                                [void](Reclaim-PhpUnreachableObjects $null $null $false $true)
                            } elseif ([long]$state['ObjAllocCount'] -ne $prevA -and ([bool]$state['HasDestructibleTracked'] -or $state.TrackedObjects.Count -le 64) -and
                                ([bool]$state['HasDestructibleTracked'] -or $state.ActiveWeakMaps.Count -gt 0 -or $state.WeakRefSingletons.Count -gt 0 -or [long]$state['ObjAllocCount'] -ne [long]$state['LastAutoReclaimAlloc'] -or [long]$state['LastGcCollected'] -ne 0) -and
                                $state.ReferenceTemporaryRoots.Count -le [int]$state['ForeachTempRootCount']) {
                                [void](Reclaim-PhpUnreachableObjects $null $null $false $true)
                            }
                        }
                        return
                    }
                    Complete-PhpSimpleAssign $node.Target $fv $prevA
                    return
                }
                if ($sk -ceq 'exprstmt') {
                    $ek = $node.Expr.Kind
                    if ($ek -ceq 'variable') {
                        $state.Steps++
                        if ($null -ne $node.Line) { $state.Line = $node.Line }
                        return
                    }
                    if ($ek -ceq 'update' -and $node.Expr.Target.Kind -ceq 'variable' -and $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and
                        -not ([bool]$state.GcEnabled -and [long]$state['GcRootBufferCount'] -ge 10000) -and
                        ($state.TrackedObjects.Count -eq 0 -or (-not [bool]$state['HasDestructibleTracked'] -and $state.ActiveWeakMaps.Count -eq 0 -and $state.WeakRefSingletons.Count -eq 0 -and [long]$state['ObjAllocCount'] -eq [long]$state['LastAutoReclaimAlloc'] -and [long]$state['LastGcCollected'] -eq 0))) {
                        $un = $node.Expr.Target.Name
                        if ($un -cne 'this' -and $un -cnotin @('GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and $state.Vars.ContainsKey($un)) {
                            $uc = $state.Vars[$un]
                            if ($uc -is [long]) {
                                if ($node.Expr.Op -ceq '++' -and $uc -lt [long]::MaxValue) {
                                    $state.Steps++; if ($null -ne $node.Line) { $state.Line = $node.Line }; $state.Vars[$un] = [long]($uc + 1); return
                                }
                                if ($node.Expr.Op -ceq '--' -and $uc -gt [long]::MinValue) {
                                    $state.Steps++; if ($null -ne $node.Line) { $state.Line = $node.Line }; $state.Vars[$un] = [long]($uc - 1); return
                                }
                            }
                        }
                    }
                    if ($ek -ceq 'call') {
                        $state.Steps++
                        if ($null -ne $node.Line) { $state.Line = $node.Line }
                        $prevDT = $state['DiscardReturnTarget']
                        $state['DiscardReturnTarget'] = $node.Expr
                        try { [void](Invoke-PhpExpr $node.Expr) }
                        finally { $state['DiscardReturnTarget'] = $prevDT }
                        if ($state.TrackedObjects.Count -gt 0) {
                            if ([bool]$state.GcEnabled -and [long]$state['GcRootBufferCount'] -ge 10000) {
                                [void](Reclaim-PhpUnreachableObjects $null $null $false $true)
                            } elseif (([bool]$state['HasDestructibleTracked'] -or $state.TrackedObjects.Count -le 64) -and
                                ([bool]$state['HasDestructibleTracked'] -or $state.ActiveWeakMaps.Count -gt 0 -or $state.WeakRefSingletons.Count -gt 0 -or [long]$state['ObjAllocCount'] -ne [long]$state['LastAutoReclaimAlloc'] -or [long]$state['LastGcCollected'] -ne 0) -and
                                $state.ReferenceTemporaryRoots.Count -le [int]$state['ForeachTempRootCount']) {
                                [void](Reclaim-PhpUnreachableObjects $null $null $false $true)
                            }
                        }
                        return
                    }
                }
            }
            Invoke-PhpStatementCore $node
            if ([long]$state['TickInterval'] -gt 0 -and -not [bool]$state['InTickFunction'] -and $state['TickFunctions'].Count -gt 0) {
                if ($node.Kind -in @('echo','print','exprstmt','assign','return','loopcontrol','unset','globaldecl','staticdecl','constdecl')) {
                    Invoke-PhpTickIfDue
                }
            }
        }
        function Invoke-PhpStatementCore($node) {
            $state.Steps++
            if ($state.MaxSteps -lt [long]::MaxValue -and $state.Steps -gt $state.MaxSteps) {
                throw "ALL PHP: Statement limit reached ($($state.MaxSteps))"
            }
            if (($state.Steps -band 1023) -eq 0) {
                Check-PhpExecutionTimeout
            }
            if ($null -ne $node.Line) { $state.Line = $node.Line }
            switch ($node.Kind) {
                'label' {
                    if ($state.Flow.ContainsKey('GotoLabel') -and $state.Flow['GotoLabel'] -ceq $node.Name) {
                        $state.Flow['GotoLabel'] = $null
                    }
                    return
                }
                'goto' {
                    $state.Flow['GotoLabel'] = [string]$node.Label
                    return
                }
                'strict_declare' {
                    $tickSet = $false
                    $oldTick = [long]$state['TickInterval']
                    foreach ($entry in $node.Entries) {
                        if (Test-PhpNameEqual $entry.Name 'ticks') {
                            $tickExpr = $entry.Expression
                            if ($tickExpr.Kind -ceq 'literal' -and $tickExpr.Value -is [long]) {
                                $state['TickInterval'] = [long]$tickExpr.Value
                                $tickSet = $true
                            } else {
                                $state['TickInterval'] = To-PhpInt (To-Number (Invoke-PhpExpr $tickExpr))
                                $tickSet = $true
                            }
                        }
                    }
                    if ($node.PSObject.Properties['BlockMode'] -and [bool]$node.BlockMode -and $null -ne $node.Body) {
                        try {
                            Invoke-PhpStatementList $node.Body
                        } finally {
                            if ($tickSet) { $state['TickInterval'] = $oldTick }
                        }
                    }
                    return
                }
                'inline_html' { Write-PhpBytes $node.Text; return }
                'constdecl' {
                    foreach ($decl in $node.Decls) {
                        if ($state.Constants.ContainsKey($decl.Name) -or $phpConstants.ContainsKey($decl.Name)) {
                            if ($isCli -or $PhpDiagnostics) {
                                Write-PhpDiagnostic 2 ('Constant ' + $decl.Name + ' already defined, this will be an error in PHP 9')
                                continue
                            }
                            throw "ALL PHP: Constant already declared '$($decl.Name)'"
                        }
                        $prevConstExpr = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
                        $state['InConstExpr'] = $true
                        try {
                            $declVal = Invoke-PhpExpr $decl.Value
                        } finally {
                            $state['InConstExpr'] = $prevConstExpr
                        }
                        $state.Constants[$decl.Name] = Copy-PhpValue $declVal
                        if ($node.PSObject.Properties['Attributes'] -and $null -ne $node.Attributes -and $node.Attributes.Count -gt 0) {
                            $state.ConstantAttributes[$decl.Name] = @($node.Attributes)
                        }
                    }
                    return
                }
                'try' {
                    # $pending holds an error that is still propagating once try/catch has finished;
                    # it is re-raised after finally unless finally itself returns, breaks or continues.
                    $pending = $null
                    $pendingThrown = $null
                    try {
                        $tryMore = $true
                        $firstTryEntry = $true
                        while ($tryMore -and -not $state.Flow.Returned -and $null -eq $state.Flow.LoopControl) {
                            $tryMore = $false
                            $curSeek = if ($state.Flow.ContainsKey('GotoLabel')) { $state.Flow['GotoLabel'] } else { $null }
                            try {
                                if ($null -ne $curSeek) {
                                    if (Test-PhpStmtHasLabel $node.Body $curSeek) {
                                        Invoke-PhpStatement $node.Body
                                    } else {
                                        foreach ($candCatch in $node.Catches) {
                                            if (Test-PhpStmtHasLabel $candCatch.Body $curSeek) {
                                                Invoke-PhpStatement $candCatch.Body
                                                break
                                            }
                                        }
                                    }
                                } elseif ($firstTryEntry) {
                                    $firstTryEntry = $false
                                    Invoke-PhpStatement $node.Body
                                }
                            } catch {
                                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_)) -or (Test-PhpFiberForceClose $_) -or (Test-PhpGeneratorForceClose $_)) { throw }
                                $thrown = Get-PhpThrown $_
                                if ($null -eq $thrown) { throw }
                                $handler = $null
                                foreach ($candidate in $node.Catches) {
                                    foreach ($typeName in $candidate.Types) {
                                        if (Test-PhpInstanceOf $thrown.Class $typeName) { $handler = $candidate; break }
                                    }
                                    if ($null -ne $handler) { break }
                                }
                                if ($null -eq $handler) { throw }
                                Remove-PhpCaughtThrown $_
                                $state.Flow.Returned = $false
                                $state.Flow.LoopControl = $null
                                $state.Flow['GotoLabel'] = $null
                                if ($handler.PSObject.Properties['Line'] -and $null -ne $handler.Line) {
                                    $state.Line = [long]$handler.Line
                                }
                                if ($null -ne $handler.Var) { Set-PhpVariableValue $handler.Var $thrown $true }
                                if ($state.TrackedObjects.Count -gt 0) {
                                    $catchReclaimAuto = ($state.TrackedObjects.Count -gt 64)
                                    Reclaim-PhpUnreachableObjects $null $null $false $catchReclaimAuto
                                }
                                Invoke-PhpStatement $handler.Body
                            }
                            $postSeek = if ($state.Flow.ContainsKey('GotoLabel')) { $state.Flow['GotoLabel'] } else { $null }
                            if ($null -ne $postSeek) {
                                if (Test-PhpStmtHasLabel $node.Body $postSeek) { $tryMore = $true }
                                else {
                                    foreach ($candCatch in $node.Catches) {
                                        if (Test-PhpStmtHasLabel $candCatch.Body $postSeek) { $tryMore = $true; break }
                                    }
                                }
                            }
                        }
                    } catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        $pending = $_
                        $pendingThrown = Get-PhpThrown $pending
                        if ($null -ne $state.ActiveGenerator -and $null -ne $pendingThrown) {
                            $gFrame = $state.ActiveGenerator
                            $capIdx = $gFrame.TryCaptureIndex
                            $gFrame.TryCaptureIndex++
                            if ($state.GeneratorReplayMute -gt 0 -and $gFrame.State.CapturedTryPendings.ContainsKey($capIdx)) {
                                Remove-PhpCaughtThrown $pending
                                $pending = $null
                                $pendingThrown = $gFrame.State.CapturedTryPendings[$capIdx]
                            } elseif ($state.GeneratorReplayMute -eq 0) {
                                $gFrame.State.CapturedTryPendings[$capIdx] = $pendingThrown
                            }
                        }
                    }
                    if ($null -ne $node.Finally) {
                        # finally runs with a clean control-flow state; a return/break/continue/goto that
                        # was already under way resumes afterwards unless finally issues its own.
                        $flow = $state.Flow
                        $saved = @{}
                        foreach ($name in @($flow.Keys)) { $saved[$name] = $flow[$name] }
                        $flow.Returned = $false
                        $flow.LoopControl = $null
                        $flow['GotoLabel'] = $null
                        try { Invoke-PhpStatement $node.Finally }
                        catch {
                            if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_)) -or (Test-PhpFiberForceClose $_)) { throw }
                            if (Test-PhpGeneratorForceClose $_) {
                                if ($null -ne $pending) { Remove-PhpCaughtThrown $pending }
                                throw
                            }
                            # An exception raised by finally replaces the pending one and keeps it
                            # reachable at the end of its "previous" chain.
                            $replacement = Get-PhpThrown $_
                            $original = if ($null -ne $pendingThrown) { $pendingThrown } elseif ($null -ne $pending) { Get-PhpThrown $pending } else { $null }
                            Link-PhpExceptionPrevious $replacement $original
                            throw
                        }
                        if ($flow.Returned -or $null -ne $flow.LoopControl -or $null -ne $flow['GotoLabel']) {
                            if ($flow.Returned) {
                                $ovEx = if ($null -ne $pendingThrown) { $pendingThrown } elseif ($null -ne $pending) { Get-PhpThrown $pending } else { $null }
                                if ($null -ne $ovEx) {
                                    if ($flow.ContainsKey('OverriddenPendingException') -and $null -ne $flow['OverriddenPendingException']) {
                                        Link-PhpExceptionPrevious $ovEx $flow['OverriddenPendingException']
                                    }
                                    $flow['OverriddenPendingException'] = $ovEx
                                }
                            }
                            if ($null -ne $pending) { Remove-PhpCaughtThrown $pending }
                            $pending = $null; $pendingThrown = $null
                        } else { foreach ($name in @($saved.Keys)) { $flow[$name] = $saved[$name] } }
                    }
                    if ($null -ne $pending) { throw $pending }
                    if ($null -ne $pendingThrown) { Throw-PhpObject $pendingThrown }
                    return
                }
                'block' {
                    Invoke-PhpStatementList $node.Body
                    return
                }
                'globaldecl' {
                    if ($state.CallDepth -le 0 -and -not ($isCli -or $PhpDiagnostics)) {
                        throw 'ALL PHP: Global declaration outside function'
                    }
                    $bindNames = [System.Collections.Generic.List[string]]::new()
                    if ($node.PSObject.Properties['Targets'] -and $null -ne $node.Targets) {
                        foreach ($gTarget in $node.Targets) {
                            $gn = if ($gTarget.Kind -ceq 'variable') { [string]$gTarget.Name } else { Resolve-PhpDynamicVariableName $gTarget }
                            [void]$bindNames.Add($gn)
                        }
                    } else {
                        foreach ($name in $node.Names) {
                            [void]$bindNames.Add([string]$name)
                        }
                    }
                    if ($state.CallDepth -gt 0) {
                        if ($null -ne $state.ActiveGenerator) {
                            $ags = $state.ActiveGenerator.State
                            foreach ($gName in $bindNames) {
                                [void]$state.StaticBindings.Remove($gName)
                                [void]$state.GlobalBindings.Remove($gName)
                                if ($ags.CapturedGlobals.ContainsKey($gName)) {
                                    $gCell = $ags.CapturedGlobals[$gName]
                                } else {
                                    if ($state.Globals.ContainsKey($gName)) {
                                        $existingG = $state.Globals[$gName]
                                        if (Is-PhpRefCell $existingG) {
                                            $gCell = $existingG
                                        } else {
                                            $gCell = [pscustomobject]@{ PhpType='refcell'; Value=$existingG }
                                            $state.Globals[$gName] = $gCell
                                        }
                                    } else {
                                        $gCell = [pscustomobject]@{ PhpType='refcell'; Value=$null }
                                        $state.Globals[$gName] = $gCell
                                    }
                                    $ags.CapturedGlobals[$gName] = $gCell
                                }
                                $state.Vars[$gName] = $gCell
                            }
                        } else {
                            foreach ($gName in $bindNames) {
                                [void]$state.StaticBindings.Remove($gName)
                                [void]$state.GlobalBindings.Add($gName)
                            }
                        }
                    }
                    return
                }
                'staticdecl' {
                    $callableScope = Get-PhpStaticScopeKey
                    foreach ($decl in $node.Decls) {
                        $key = $callableScope + '|' + $decl.Name
                        $init = $null
                        $needsStaticInit = $false
                        if (-not $state.FunctionStatics.ContainsKey($key)) {
                            if ($null -ne $decl.Init) { $init = Invoke-PhpExpr $decl.Init }
                            $needsStaticInit = (-not $state.FunctionStatics.ContainsKey($key))
                        }
                        $removedLocalStatic = $null
                        $hadRemovedLocalStatic = $false
                        if (-not $state.StaticBindings.Contains($decl.Name) -and -not $state.GlobalBindings.Contains($decl.Name)) {
                            if ($state.Vars.ContainsKey($decl.Name)) {
                                $removedLocalStatic = $state.Vars[$decl.Name]
                                [void]$state.Vars.Remove($decl.Name)
                                $hadRemovedLocalStatic = $true
                            }
                        }
                        [void]$state.GlobalBindings.Remove($decl.Name)
                        if ($needsStaticInit -and -not $state.FunctionStatics.ContainsKey($key)) {
                            $initCopy = Copy-PhpValue $init
                            if ($state.CallDepth -le 0) {
                                $cell = [pscustomobject]@{ PhpType='refcell'; Value=$initCopy }
                                $state.FunctionStatics[$key] = $cell
                                $state.Globals[$decl.Name] = $cell
                            } else {
                                $state.FunctionStatics[$key] = $initCopy
                            }
                        }
                        [void]$state.StaticBindings.Add($decl.Name)
                        if ($hadRemovedLocalStatic) {
                            Try-PhpDestructUnsetValue $removedLocalStatic
                            if ($removedLocalStatic -is [pscustomobject]) { Add-PhpGcPossibleRoot $removedLocalStatic }
                        }
                    }
                    return
                }
                'functiondef' {
                    if ($node.PSObject.Properties['Hoisted'] -and [bool]$node.Hoisted) { return }
                    if (Test-PhpRegisteredPublicFunction $node.Name) {
                        Throw-PhpRegisteredFunctionRedeclaration $node
                    }
                    if ($state.Functions.ContainsKey($node.Name)) {
                        Throw-PhpUserFunctionRedeclaration $node
                    }
                    if (-not $node.PSObject.Properties['SourcePath'] -or [string]::IsNullOrEmpty([string]$node.SourcePath)) {
                        $node | Add-Member -NotePropertyName SourcePath -NotePropertyValue ([string]$state.ScriptName) -Force
                    }
                    $state.Functions[$node.Name] = $node
                    return
                }
                'enumdef' {
                    if ($node.PSObject.Properties['Hoisted'] -and [bool]$node.Hoisted) { return }
                    $clsErrLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line) { [long]$node.Line } else { [long]$state.Line }
                    if ($state.Classes.ContainsKey($node.Name) -or
                        $state.Interfaces.ContainsKey($node.Name) -or
                        $state.Traits.ContainsKey($node.Name)) {
                        Throw-PhpTypeRedeclaration $node.Name $clsErrLine
                    }
                    $seenEnumIfaces = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    foreach ($iface in $node.Interfaces) {
                        if ($phpPreludeTriggers.Contains($iface)) { Ensure-PhpPrelude }
                        if (-not $state.Interfaces.ContainsKey($iface) -and -not $state.Classes.ContainsKey($iface) -and -not $state.Traits.ContainsKey($iface)) {
                            [void](Invoke-PhpAutoload $iface)
                        }
                        if ($state.Classes.ContainsKey($iface) -or $state.Traits.ContainsKey($iface)) {
                            Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + ' cannot implement ' + (Format-PhpClassDisplayName $iface) + ' - it is not an interface') $clsErrLine "ALL PHP: Undefined interface '$iface'"
                        }
                        if (-not $state.Interfaces.ContainsKey($iface)) {
                            Throw-PhpError 'Error' ('Interface "' + $iface + '" not found') "ALL PHP: Undefined interface '$iface'"
                        }
                        if (-not $seenEnumIfaces.Add($iface)) {
                            Throw-PhpStrictCompileError ('Enum ' + (Format-PhpClassDisplayName $node.Name) + ' cannot implement previously implemented interface ' + (Format-PhpClassDisplayName $iface)) $clsErrLine
                        }
                        if (Test-PhpNameEqual $iface 'UnitEnum') {
                            Throw-PhpStrictCompileError ('Enum ' + (Format-PhpClassDisplayName $node.Name) + ' cannot implement previously implemented interface UnitEnum') $clsErrLine
                        }
                        if (Test-PhpNameEqual $iface 'BackedEnum') {
                            if ($null -eq $node.BackingType) {
                                Throw-PhpStrictCompileError ('Non-backed enum ' + (Format-PhpClassDisplayName $node.Name) + ' cannot implement interface BackedEnum') $clsErrLine
                            }
                            Throw-PhpStrictCompileError ('Enum ' + (Format-PhpClassDisplayName $node.Name) + ' cannot implement previously implemented interface BackedEnum') $clsErrLine
                        }
                        foreach ($ifNode in (Get-PhpInterfaceChain $iface)) {
                            if ($ifNode.Name -ieq 'Throwable') {
                                Throw-PhpStrictCompileError ('Enum ' + (Format-PhpClassDisplayName $node.Name) + ' cannot implement interface Throwable') $clsErrLine
                            }
                        }
                    }
                    $traitUses = if ($node.PSObject.Properties['TraitUses']) { @($node.TraitUses) } else { @() }
                    foreach ($tu in $traitUses) {
                        foreach ($tn in @($tu.Names)) {
                            if (-not $state.Traits.ContainsKey($tn)) { [void](Invoke-PhpAutoload $tn) }
                            if (-not $state.Traits.ContainsKey($tn)) {
                                Throw-PhpError 'Error' ('Trait "' + $tn + '" not found') "ALL PHP: Undefined trait '$tn'"
                            }
                        }
                    }
                    Invoke-PhpDirectTraitUseDeprecations $node $clsErrLine
                    $methods=[System.Collections.Generic.Dictionary[string,object]]::new(
                        [AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    foreach ($method in $node.Methods) {
                        $mErrLine = if ($method.PSObject.Properties['DefinitionLine'] -and $null -ne $method.DefinitionLine) { [long]$method.DefinitionLine } else { $clsErrLine }
                        if ($methods.ContainsKey($method.Name)) {
                            Throw-PhpStrictCompileError ('Cannot redeclare ' + (Format-PhpClassDisplayName $node.Name) + '::' + $method.Name + '()') $mErrLine 'ALL PHP: Reserved or duplicate enum method'
                        }
                        $mLow = ConvertTo-PhpAsciiLower ([string]$method.Name)
                        if ($mLow -ceq 'cases' -or ($null -ne $node.BackingType -and $mLow -in @('from','tryfrom'))) {
                            Throw-PhpStrictCompileError ('Cannot redeclare ' + (Format-PhpClassDisplayName $node.Name) + '::' + $method.Name + '()') $mErrLine 'ALL PHP: Reserved or duplicate enum method'
                        }
                        $methods[$method.Name]=$method
                    }
                    $composition = $null
                    if ($traitUses.Count -gt 0) {
                        $composition = Get-PhpTraitComposition $node
                        if ($composition.Properties.Count -gt 0) {
                            Throw-PhpStrictCompileError ('Enum ' + (Format-PhpClassDisplayName $node.Name) + ' cannot include properties') $clsErrLine 'ALL PHP: Enum cannot include properties from trait'
                        }
                        $forbiddenEnumMagic = @('__construct','__destruct','__clone','__debuginfo','__get','__isset','__serialize','__set','__set_state','__sleep','__tostring','__unserialize','__unset','__wakeup')
                        foreach ($tm in @($composition.Methods)) {
                            $tmLow = ConvertTo-PhpAsciiLower ([string]$tm.Name)
                            if ($tmLow -in $forbiddenEnumMagic) {
                                Throw-PhpStrictCompileError ('Enum ' + (Format-PhpClassDisplayName $node.Name) + ' cannot include magic method ' + $tm.Name) $clsErrLine 'ALL PHP: Enum cannot include forbidden magic method from trait'
                            }
                            if ($tmLow -ceq 'cases' -or ($null -ne $node.BackingType -and $tmLow -in @('from','tryfrom'))) { continue }
                            if (-not $methods.ContainsKey($tm.Name)) {
                                $imported = Copy-PhpTraitMethod $tm $tm.Name $tm.Visibility
                                $imported.Owner = $node.Name
                                $methods[$tm.Name] = $imported
                            }
                        }
                    }
                    $constants=[System.Collections.Generic.Dictionary[string,object]]::new(
                        [System.StringComparer]::Ordinal)
                    $caseSet=[System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    $enumCases=[System.Collections.Generic.List[object]]::new()
                    foreach ($case in $node.Cases) {
                        if ($constants.ContainsKey($case.Name)) {
                            $cLine = if ($case.PSObject.Properties['Line'] -and $null -ne $case.Line) { [long]$case.Line } else { $clsErrLine }
                            Throw-PhpStrictCompileError ('Cannot redefine class constant ' + (Format-PhpClassDisplayName $node.Name) + '::' + $case.Name) $cLine "ALL PHP: Duplicate enum case '$($case.Name)'"
                        }
                        [void]$caseSet.Add($case.Name)
                        $props=[System.Collections.Specialized.OrderedDictionary]::new(
                            [System.StringComparer]::Ordinal)
                        $props['name']=To-PhpBytes $case.Name
                        $caseObject=[pscustomobject]@{
                            PhpType='object'; Id=[long]0; Class=$node.Name; Props=$props
                            EnumCase=$case.Name
                            EnumValueExpr=$(if($case.PSObject.Properties['Value']){$case.Value}else{$null})
                        }
                        [void]$enumCases.Add($caseObject)
                        $constants[$case.Name]=[pscustomobject]@{
                            Value=$caseObject; Owner=$node.Name; Visibility='public'; IsEnumCase=$true
                            Attributes=$(if($case.PSObject.Properties['Attributes']){$case.Attributes}else{@()})
                        }
                    }
                    if ($null -ne $composition) {
                        foreach ($tc in @($composition.Constants)) {
                            if ($caseSet.Contains($tc.Name)) {
                                Throw-PhpStrictCompileError ('Cannot use trait ' + (Format-PhpClassDisplayName $tc.TraitOwner) + ', because ' + (Format-PhpClassDisplayName $tc.TraitOwner) + '::' + $tc.Name + ' conflicts with enum case ' + (Format-PhpClassDisplayName $node.Name) + '::' + $tc.Name) $clsErrLine
                            }
                            if ($constants.ContainsKey($tc.Name)) { continue }
                            $constants[$tc.Name]=[pscustomobject]@{
                                Value=$null; Expr=$tc.Value; Evaluated=$false; Evaluating=$false
                                Visibility=$tc.Visibility; Owner=$node.Name
                                Final=$(if($tc.PSObject.Properties['Final']){[bool]$tc.Final}else{$false})
                                TypeName=$(if($tc.PSObject.Properties['TypeName']){[string]$tc.TypeName}else{''})
                                Attributes=$(if($tc.PSObject.Properties['Attributes']){$tc.Attributes}else{@()})
                                DocComment=$(if($tc.PSObject.Properties['DocComment']){[string]$tc.DocComment}else{''})
                            }
                        }
                    }
                    $ownConsts = if ($node.PSObject.Properties['Constants']) { @($node.Constants) } else { @() }
                    foreach ($const in $ownConsts) {
                        $cErrLine = if ($const.PSObject.Properties['Line'] -and $null -ne $const.Line) { [long]$const.Line } else { $clsErrLine }
                        if ($constants.ContainsKey($const.Name)) {
                            Throw-PhpStrictCompileError ('Cannot redefine class constant ' + (Format-PhpClassDisplayName $node.Name) + '::' + $const.Name) $cErrLine "ALL PHP: Duplicate constant '$($const.Name)'"
                        }
                        $eConstType = if ($const.PSObject.Properties['TypeName']) { [string]$const.TypeName } else { '' }
                        Assert-PhpLiteralClassConstantValue $node.Name $const.Name $eConstType $const.Value $cErrLine
                        $constants[$const.Name]=[pscustomobject]@{
                            Value=$null; Expr=$const.Value; Evaluated=$false; Evaluating=$false
                            Visibility=$const.Visibility; Owner=$node.Name
                            Final=$(if($const.PSObject.Properties['Final']){[bool]$const.Final}else{$false})
                            TypeName=$eConstType
                            Attributes=$(if($const.PSObject.Properties['Attributes']){$const.Attributes}else{@()})
                            Line=$cErrLine
                            DocComment=$(if($const.PSObject.Properties['DocComment']){[string]$const.DocComment}else{''})
                        }
                    }
                    $ifaceConstOwners = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::Ordinal)
                    foreach ($ifN in $node.Interfaces) {
                        foreach ($ifObj in (Get-PhpInterfaceChain $ifN)) {
                            foreach ($icKey in $ifObj.Constants.Keys) {
                                $icEntry = $ifObj.Constants[$icKey]
                                if ($constants.ContainsKey($icKey)) {
                                    $ownEnumConst = $constants[$icKey]
                                    if (-not ($ownEnumConst.PSObject.Properties['IsEnumCase'] -and [bool]$ownEnumConst.IsEnumCase)) {
                                        $ownEnCType = if ($ownEnumConst.PSObject.Properties['TypeName']) { [string]$ownEnumConst.TypeName } else { '' }
                                        $ownEnCLine = if ($ownEnumConst.PSObject.Properties['Line'] -and $null -ne $ownEnumConst.Line) { [long]$ownEnumConst.Line } else { $clsErrLine }
                                        Assert-PhpClassConstantInheritance $node.Name $icKey $ownEnCType $icEntry ([string]$ifObj.Name) $ownEnCLine
                                    }
                                    continue
                                }
                                if ($ifaceConstOwners.ContainsKey($icKey) -and $ifaceConstOwners[$icKey] -cne $ifObj.Name) {
                                    Throw-PhpStrictCompileError ('Enum ' + (Format-PhpClassDisplayName $node.Name) + ' inherits both ' + (Format-PhpClassDisplayName $ifaceConstOwners[$icKey]) + '::' + $icKey + ' and ' + (Format-PhpClassDisplayName $ifObj.Name) + '::' + $icKey + ', which is ambiguous') $clsErrLine
                                }
                                $ifaceConstOwners[$icKey] = [string]$ifObj.Name
                            }
                        }
                    }
                    if (-not $methods.ContainsKey('cases')) {
                        $methods['cases'] = [pscustomobject]@{
                            Kind='functiondef'; Name='cases'; Params=@(); ReturnType='array'; ReturnByRef=$false
                            Visibility='public'; Static=$true; Final=$false; Abstract=$false; Owner=$node.Name
                            Attributes=@(); IsInternal=$true
                        }
                    }
                    if ($null -ne $node.BackingType) {
                        $enumValParam = [pscustomobject]@{
                            Name='value'; TypeName='int|string'; ByRef=$false; Variadic=$false; Default=$null
                            Optional=$false; Promoted=$false; Attributes=@()
                        }
                        if (-not $methods.ContainsKey('from')) {
                            $methods['from'] = [pscustomobject]@{
                                Kind='functiondef'; Name='from'; Params=@($enumValParam); ReturnType='static'; ReturnByRef=$false
                                Visibility='public'; Static=$true; Final=$false; Abstract=$false; Owner=$node.Name
                                Attributes=@(); IsInternal=$true
                            }
                        }
                        if (-not $methods.ContainsKey('tryFrom')) {
                            $methods['tryFrom'] = [pscustomobject]@{
                                Kind='functiondef'; Name='tryFrom'; Params=@($enumValParam); ReturnType='?static'; ReturnByRef=$false
                                Visibility='public'; Static=$true; Final=$false; Abstract=$false; Owner=$node.Name
                                Attributes=@(); IsInternal=$true
                            }
                        }
                    }
                    $enumProps = [System.Collections.Generic.List[object]]::new()
                    [void]$enumProps.Add([pscustomobject]@{
                        Name='name'; Default=$null; Visibility='public'; SetVisibility='protected'; Static=$false
                        Owner=$node.Name; TypeName='string'; Readonly=$true; GetHook=$null; SetHook=$null
                        HookBacked=$true; Attributes=@(); Promoted=$false
                    })
                    if ($null -ne $node.BackingType) {
                        [void]$enumProps.Add([pscustomobject]@{
                            Name='value'; Default=$null; Visibility='public'; SetVisibility=''; Static=$false
                            Owner=$node.Name; TypeName=[string]$node.BackingType; Readonly=$true; GetHook=$null; SetHook=$null
                            HookBacked=$true; Attributes=@(); Promoted=$false
                        })
                    }
                    $enumIfsOut = [System.Collections.Generic.List[string]]::new()
                    foreach ($ifx in @($node.Interfaces)) { [void]$enumIfsOut.Add($ifx) }
                    if ($null -ne $node.BackingType) { [void]$enumIfsOut.Add('BackedEnum') }
                    [void]$enumIfsOut.Add('UnitEnum')
                    $enumClsObj = [pscustomobject]@{
                        Name=$node.Name; Parent=$null; Methods=$methods
                        Properties=$enumProps.ToArray(); StaticValues=[System.Collections.Generic.Dictionary[string,object]]::new(
                            [System.StringComparer]::Ordinal)
                        Constants=$constants; Interfaces=$enumIfsOut.ToArray()
                        Abstract=$false; Final=$true; Enum=$true; StaticsNeedRuntimeInit=$false
                        BackingType=$node.BackingType; EnumCases=$enumCases.ToArray()
                        EnumCasesInitialized=($null -eq $node.BackingType)
                        Attributes=$(if($node.PSObject.Properties['Attributes']){$node.Attributes}else{@()})
                        SourcePath=([string]$state.ScriptName)
                        Line=$clsErrLine
                        DefinitionLine=$clsErrLine
                        EndLine=$clsErrLine
                    }
                    $state.Classes[$node.Name]=$enumClsObj
                    if (-not $state.ParsingInternalPrelude) {
                        foreach ($ovM in $methods.Values) {
                            if (-not ($ovM.PSObject.Properties['Attributes'] -and (Test-PhpHasAttrName $ovM.Attributes 'Override'))) { continue }
                            $hasEnumParentM = $false
                            foreach ($eIfn in $enumIfsOut) {
                                foreach ($eIfObj in (Get-PhpInterfaceChain $eIfn)) {
                                    if ($eIfObj.Methods.ContainsKey($ovM.Name)) { $hasEnumParentM = $true; break }
                                }
                                if ($hasEnumParentM) { break }
                            }
                            if (-not $hasEnumParentM) {
                                $ovMLine = if ($ovM.PSObject.Properties['DefinitionLine'] -and $null -ne $ovM.DefinitionLine) { [long]$ovM.DefinitionLine } else { $clsErrLine }
                                [void]$state.Classes.Remove($node.Name)
                                Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + '::' + $ovM.Name + '() has #[\Override] attribute, but no matching parent method exists') $ovMLine
                            }
                        }
                    }
                    if (-not $state.ParsingInternalPrelude) {
                        if ($state.Interfaces.ContainsKey('Serializable') -and (Test-PhpImplements $node.Name 'Serializable')) {
                            if (-not ($state.ContainsKey('InTypeHoist') -and [bool]$state['InTypeHoist'])) {
                                $savedSerLine = $state.Line
                                $state.Line = $clsErrLine
                                try {
                                    Write-PhpDiagnostic 8192 ((Format-PhpClassDisplayName $node.Name) + ' implements the Serializable interface, which is deprecated. Implement __serialize() and __unserialize() instead (or in addition, if support for old PHP versions is necessary)')
                                } finally { $state.Line = $savedSerLine }
                            }
                            [void]$state.Classes.Remove($node.Name)
                            Throw-PhpStrictCompileError ('Enum ' + (Format-PhpClassDisplayName $node.Name) + ' cannot implement the Serializable interface') $clsErrLine
                        }
                        if ($state.Interfaces.ContainsKey('Traversable') -and (Test-PhpImplements $node.Name 'Traversable') -and
                            -not (Test-PhpImplements $node.Name 'Iterator') -and -not (Test-PhpImplements $node.Name 'IteratorAggregate')) {
                            [void]$state.Classes.Remove($node.Name)
                            $savedSn = $state.ScriptName
                            $state.ScriptName = 'Unknown'
                            try {
                                Throw-PhpStrictCompileError ('Enum ' + (Format-PhpClassDisplayName $node.Name) + ' must implement interface Traversable as part of either Iterator or IteratorAggregate') ([long]0)
                            } finally { $state.ScriptName = $savedSn }
                        }
                        $missingAbstracts = [System.Collections.Generic.List[string]]::new()
                        $missingAbstractSet = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                        foreach ($ifaceName in $node.Interfaces) {
                            foreach ($iface in (Get-PhpInterfaceChain $ifaceName)) {
                                foreach ($required in $iface.Methods.Values) {
                                    $rLow = ConvertTo-PhpAsciiLower ([string]$required.Name)
                                    if ($rLow -ceq 'cases' -or ($null -ne $node.BackingType -and $rLow -in @('from','tryfrom'))) { continue }
                                    $implementation = Find-OptionalPhpMethod $node.Name $required.Name
                                    if ($null -eq $implementation -or $implementation.Abstract) {
                                        if ($missingAbstractSet.Add([string]$required.Name)) {
                                            [void]$missingAbstracts.Add((Format-PhpClassDisplayName $iface.Name) + '::' + $required.Name)
                                        }
                                    } else {
                                        Assert-PhpMethodSignature $implementation $required $required.Name $node.Name
                                    }
                                }
                            }
                        }
                        if ($missingAbstracts.Count -gt 0) {
                            [void]$state.Classes.Remove($node.Name)
                            $mCnt = $missingAbstracts.Count
                            $mWord = if ($mCnt -eq 1) { 'method' } else { 'methods' }
                            $mList = $missingAbstracts -join ', '
                            Throw-PhpStrictCompileError ('Enum ' + (Format-PhpClassDisplayName $node.Name) + ' must implement ' + $mCnt + ' abstract ' + $mWord + ' (' + $mList + ')') $clsErrLine
                        }
                    }
                    if (-not $isCli -and -not $PhpDiagnostics) {
                        Ensure-PhpEnumCasesInitialized $enumClsObj
                    }
                    return
                }
                'interfacedef' {
                    if ($node.PSObject.Properties['Hoisted'] -and [bool]$node.Hoisted) { return }
                    $ifErrLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line) { [long]$node.Line } else { [long]$state.Line }
                    if (-not $state.ParsingInternalPrelude -and $node.Name -ieq 'stdClass') {
                        Throw-PhpStrictCompileError 'Cannot redeclare class stdClass' $ifErrLine "ALL PHP: Type already declared 'stdClass'"
                    }
                    if ($state.Classes.ContainsKey($node.Name) -or
                        $state.Interfaces.ContainsKey($node.Name) -or
                        $state.Traits.ContainsKey($node.Name)) {
                        Throw-PhpTypeRedeclaration $node.Name $ifErrLine
                    }
                    $seenIfParents = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    foreach ($parent in $node.Parents) {
                        if ($phpPreludeTriggers.Contains($parent)) { Ensure-PhpPrelude }
                        if (-not $state.Interfaces.ContainsKey($parent) -and -not $state.Classes.ContainsKey($parent) -and -not $state.Traits.ContainsKey($parent)) {
                            [void](Invoke-PhpAutoload $parent)
                        }
                        if ($state.Classes.ContainsKey($parent) -or $state.Traits.ContainsKey($parent)) {
                            Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + ' cannot implement ' + (Format-PhpClassDisplayName $parent) + ' - it is not an interface') $ifErrLine "ALL PHP: Undefined parent interface '$parent'"
                        }
                        if (-not $state.Interfaces.ContainsKey($parent)) {
                            Throw-PhpError 'Error' ('Interface "' + $parent + '" not found') "ALL PHP: Undefined parent interface '$parent'"
                        }
                        $canonParent = [string]$state.Interfaces[$parent].Name
                        if (-not $seenIfParents.Add($canonParent)) {
                            Throw-PhpStrictCompileError ('Interface ' + (Format-PhpClassDisplayName $node.Name) + ' cannot implement previously implemented interface ' + (Format-PhpClassDisplayName $canonParent)) $ifErrLine
                        }
                    }
                    $methods=[System.Collections.Generic.Dictionary[string,object]]::new(
                        [AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    $inheritedIfMethods=[System.Collections.Generic.Dictionary[string,object]]::new(
                        [AllPhp.ValidTextSymbols.Comparers]::Ascii)
                    foreach ($parent in $node.Parents) {
                        foreach ($pIface in (Get-PhpInterfaceChain $parent)) {
                            foreach ($pmEntry in $pIface.Methods.GetEnumerator()) {
                                $pm = $pmEntry.Value
                                if ($inheritedIfMethods.ContainsKey($pm.Name)) {
                                    $firstM = $inheritedIfMethods[$pm.Name]
                                    if (-not (Test-PhpNameEqual ([string]$firstM.Owner) ([string]$pm.Owner))) {
                                        if ([bool]$firstM.Static -ne [bool]$pm.Static) {
                                            if ([bool]$firstM.Static) {
                                                $staticErrLine = if ($firstM.PSObject.Properties['DefinitionLine'] -and $null -ne $firstM.DefinitionLine) { [long]$firstM.DefinitionLine } else { $ifErrLine }
                                                Throw-PhpStrictCompileError ('Cannot make non static method ' + (Format-PhpClassDisplayName ([string]$pm.Owner)) + '::' + $firstM.Name + '() static in class ' + (Format-PhpClassDisplayName ([string]$firstM.Owner))) $staticErrLine "ALL PHP: Static/non-static method mismatch between interfaces"
                                            } else {
                                                $staticErrLine = if ($pm.PSObject.Properties['DefinitionLine'] -and $null -ne $pm.DefinitionLine) { [long]$pm.DefinitionLine } else { $ifErrLine }
                                                Throw-PhpStrictCompileError ('Cannot make non static method ' + (Format-PhpClassDisplayName ([string]$firstM.Owner)) + '::' + $pm.Name + '() static in class ' + (Format-PhpClassDisplayName ([string]$pm.Owner))) $staticErrLine "ALL PHP: Static/non-static method mismatch between interfaces"
                                            }
                                        }
                                    }
                                } else {
                                    $inheritedIfMethods[$pm.Name] = $pm
                                }
                            }
                        }
                    }
                    foreach ($method in $node.Methods) {
                        $mLine = if ($method.PSObject.Properties['DefinitionLine'] -and $null -ne $method.DefinitionLine) { [long]$method.DefinitionLine } else { $ifErrLine }
                        if ($methods.ContainsKey($method.Name)) {
                            Throw-PhpStrictCompileError ('Cannot redeclare ' + (Format-PhpClassDisplayName $node.Name) + '::' + $method.Name + '()') $mLine "ALL PHP: Duplicate interface method '$($method.Name)'"
                        }
                        foreach ($parent in $node.Parents) {
                            foreach ($pIface in (Get-PhpInterfaceChain $parent)) {
                                if ($pIface.Methods.ContainsKey($method.Name)) {
                                    Assert-PhpMethodSignature $method $pIface.Methods[$method.Name] $method.Name $node.Name
                                }
                            }
                        }
                        $methods[$method.Name]=$method
                    }
                    foreach ($ifProp in @($node.Properties)) {
                        $ipErrLine = if ($ifProp.PSObject.Properties['DefinitionLine'] -and $null -ne $ifProp.DefinitionLine) { [long]$ifProp.DefinitionLine } else { $ifErrLine }
                        Assert-PhpPropSetHookParamCompat $ifProp $node.Name $ipErrLine
                        if (-not $state.ParsingInternalPrelude -and $ifProp.PSObject.Properties['Attributes'] -and (Test-PhpHasAttrName $ifProp.Attributes 'Override')) {
                            $hasParentIfP = $false
                            foreach ($pIfN in $node.Parents) {
                                foreach ($pIfObj in (Get-PhpInterfaceChain $pIfN)) {
                                    if ($pIfObj.PSObject.Properties['Properties'] -and $null -ne $pIfObj.Properties) {
                                        foreach ($pIfP in $pIfObj.Properties) {
                                            if (Test-PhpRawNameEqual $pIfP.Name $ifProp.Name) { $hasParentIfP = $true; break }
                                        }
                                    }
                                    if ($hasParentIfP) { break }
                                }
                                if ($hasParentIfP) { break }
                            }
                            if (-not $hasParentIfP) {
                                Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + '::$' + $ifProp.Name + ' has #[\Override] attribute, but no matching parent property exists') $ipErrLine
                            }
                        }
                    }
                    if (-not $state.ParsingInternalPrelude) {
                        foreach ($ovM in $methods.Values) {
                            if (-not ($ovM.PSObject.Properties['Attributes'] -and (Test-PhpHasAttrName $ovM.Attributes 'Override'))) { continue }
                            $hasParentIfM = $false
                            foreach ($pIfN in $node.Parents) {
                                foreach ($pIfObj in (Get-PhpInterfaceChain $pIfN)) {
                                    if ($pIfObj.Methods.ContainsKey($ovM.Name)) { $hasParentIfM = $true; break }
                                }
                                if ($hasParentIfM) { break }
                            }
                            if (-not $hasParentIfM) {
                                $ovMLine = if ($ovM.PSObject.Properties['DefinitionLine'] -and $null -ne $ovM.DefinitionLine) { [long]$ovM.DefinitionLine } else { $ifErrLine }
                                Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + '::' + $ovM.Name + '() has #[\Override] attribute, but no matching parent method exists') $ovMLine
                            }
                        }
                    }
                    $constants=[System.Collections.Generic.Dictionary[string,object]]::new(
                        [System.StringComparer]::Ordinal)
                    foreach ($const in $node.Constants) {
                        $cLine = if ($const.PSObject.Properties['Line'] -and $null -ne $const.Line) { [long]$const.Line } else { $ifErrLine }
                        if ($constants.ContainsKey($const.Name)) {
                            Throw-PhpStrictCompileError ('Cannot redefine class constant ' + (Format-PhpClassDisplayName $node.Name) + '::' + $const.Name) $cLine 'ALL PHP: Duplicate interface constant'
                        }
                        $ifConstTypeOwn = if ($const.PSObject.Properties['TypeName']) { [string]$const.TypeName } else { '' }
                        Assert-PhpLiteralClassConstantValue $node.Name $const.Name $ifConstTypeOwn $const.Value $cLine
                        $ifDocStr = if ($const.PSObject.Properties['DocComment']) { [string]$const.DocComment } else { '' }
                        if ($state.ParsingInternalPrelude -or (-not $isCli -and -not $PhpDiagnostics)) {
                            $prevConstExpr = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
                            $state['InConstExpr'] = $true
                            try {
                                $ifConstVal = Invoke-PhpExpr $const.Value
                            } finally {
                                $state['InConstExpr'] = $prevConstExpr
                            }
                            $constants[$const.Name]=[pscustomobject]@{
                                Value=$ifConstVal; Owner=$node.Name
                                Visibility='public'
                                Final=$(if ($const.PSObject.Properties['Final']) { [bool]$const.Final } else { $false })
                                TypeName=$ifConstTypeOwn
                                Attributes=$(if ($const.PSObject.Properties['Attributes']) { $const.Attributes } else { @() })
                                Line=$cLine
                                DocComment=$ifDocStr
                            }
                        } else {
                            $constants[$const.Name]=[pscustomobject]@{
                                Value=$null; Expr=$const.Value; Evaluated=$false; Evaluating=$false
                                Owner=$node.Name; Visibility='public'
                                Final=$(if ($const.PSObject.Properties['Final']) { [bool]$const.Final } else { $false })
                                TypeName=$ifConstTypeOwn
                                Attributes=$(if ($const.PSObject.Properties['Attributes']) { $const.Attributes } else { @() })
                                Line=$cLine
                                DocComment=$ifDocStr
                            }
                        }
                    }
                    if (-not $state.ParsingInternalPrelude -and $node.Parents.Count -gt 0) {
                        $seenIfaceConsts = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::Ordinal)
                        foreach ($pIfName in $node.Parents) {
                            foreach ($pIfObj in (Get-PhpInterfaceChain $pIfName)) {
                                foreach ($cKey in $pIfObj.Constants.Keys) {
                                    $cEntry = $pIfObj.Constants[$cKey]
                                    $cOwner = if ($cEntry.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$cEntry.Owner)) { [string]$cEntry.Owner } else { [string]$pIfObj.Name }
                                    if ($constants.ContainsKey($cKey)) {
                                        $ownIfConst = $constants[$cKey]
                                        $ownIfCType = if ($ownIfConst.PSObject.Properties['TypeName']) { [string]$ownIfConst.TypeName } else { '' }
                                        $ownIfCLine = if ($ownIfConst.PSObject.Properties['Line'] -and $null -ne $ownIfConst.Line) { [long]$ownIfConst.Line } else { $ifErrLine }
                                        Assert-PhpClassConstantInheritance $node.Name $cKey $ownIfCType $cEntry $cOwner $ownIfCLine
                                        continue
                                    }
                                    if ($seenIfaceConsts.ContainsKey($cKey)) {
                                        if (-not (Test-PhpNameEqual $seenIfaceConsts[$cKey] $cOwner)) {
                                            Throw-PhpStrictCompileError ('Interface ' + (Format-PhpClassDisplayName $node.Name) + ' inherits both ' + (Format-PhpClassDisplayName $seenIfaceConsts[$cKey]) + '::' + $cKey + ' and ' + (Format-PhpClassDisplayName $cOwner) + '::' + $cKey + ', which is ambiguous') $ifErrLine
                                        }
                                    } else {
                                        $seenIfaceConsts[$cKey] = $cOwner
                                    }
                                }
                            }
                        }
                    }
                    $state.Interfaces[$node.Name]=[pscustomobject]@{
                        Name=$node.Name; Parents=$node.Parents
                        Methods=$methods
                        Properties=$(if($node.PSObject.Properties['Properties']){@($node.Properties)}else{@()})
                        Constants=$constants
                        Attributes=$(if($node.PSObject.Properties['Attributes']){$node.Attributes}else{@()})
                        SourcePath=([string]$state.ScriptName)
                        Line=$ifErrLine
                        DefinitionLine=$ifErrLine
                        EndLine=$ifErrLine
                        DocComment=$(if($node.PSObject.Properties['DocComment']){[string]$node.DocComment}else{''})
                    }
                    Resolve-PhpDelayedVarianceObligations $false $null
                    return
                }
                'traitdef' {
                    if ($node.PSObject.Properties['Hoisted'] -and [bool]$node.Hoisted) { return }
                    $trErrLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line) { [long]$node.Line } else { [long]$state.Line }
                    if ($state.Classes.ContainsKey($node.Name) -or
                        $state.Interfaces.ContainsKey($node.Name) -or
                        $state.Traits.ContainsKey($node.Name)) {
                        Throw-PhpTypeRedeclaration $node.Name $trErrLine
                    }
                    if ($null -ne $node.Parent -or $node.Interfaces.Count -gt 0) {
                        throw "ALL PHP: Expected '{' after trait name; traits cannot extend classes or implement interfaces"
                    }
                    $traitUses = if ($node.PSObject.Properties['TraitUses']) { @($node.TraitUses) } else { @() }
                    foreach ($tu in $traitUses) {
                        foreach ($tn in @($tu.Names)) {
                            if (-not $state.Traits.ContainsKey($tn) -and -not $state.Classes.ContainsKey($tn) -and -not $state.Interfaces.ContainsKey($tn)) { [void](Invoke-PhpAutoload $tn) }
                            if ($state.Classes.ContainsKey($tn) -or $state.Interfaces.ContainsKey($tn)) {
                                Throw-PhpError 'Error' ((Format-PhpClassDisplayName $node.Name) + ' cannot use ' + (Format-PhpClassDisplayName $tn) + ' - it is not a trait') "ALL PHP: Undefined trait '$tn'"
                            }
                            if (-not $state.Traits.ContainsKey($tn)) {
                                Throw-PhpError 'Error' ('Trait "' + $tn + '" not found') "ALL PHP: Undefined trait '$tn'"
                            }
                        }
                    }
                    $mergedConsts = [System.Collections.Generic.List[object]]::new()
                    $trConstDict = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    foreach ($tc in @($node.Constants)) {
                        if ($trConstDict.ContainsKey($tc.Name)) {
                            $tcLine = if ($tc.PSObject.Properties['Line'] -and $null -ne $tc.Line) { [long]$tc.Line } else { $trErrLine }
                            Throw-PhpStrictCompileError ('Cannot redefine class constant ' + (Format-PhpClassDisplayName $node.Name) + '::' + $tc.Name) $tcLine
                        }
                        [void]$mergedConsts.Add($tc)
                        $tcDocStr = if ($tc.PSObject.Properties['DocComment']) { [string]$tc.DocComment } else { '' }
                        $trConstDict[$tc.Name] = [pscustomobject]@{
                            Value=$null; Expr=$tc.Value; Evaluated=$false; Evaluating=$false
                            Visibility=$tc.Visibility; Owner=$node.Name
                            Final=$(if($tc.PSObject.Properties['Final']){[bool]$tc.Final}else{$false})
                            TypeName=$(if($tc.PSObject.Properties['TypeName']){[string]$tc.TypeName}else{''})
                            Attributes=$(if($tc.PSObject.Properties['Attributes']){$tc.Attributes}else{@()})
                            Line=$(if($tc.PSObject.Properties['Line']){$tc.Line}else{$null})
                            DocComment=$tcDocStr; TraitOwner=$node.Name
                        }
                    }
                    if ($node.Traits.Count -gt 0) {
                        Invoke-PhpDirectTraitUseDeprecations $node $trErrLine
                        $composition=Get-PhpTraitComposition $node
                        $names=[System.Collections.Generic.HashSet[string]]::new(
                            [AllPhp.ValidTextSymbols.Comparers]::Ascii)
                        $merged=[System.Collections.Generic.List[object]]::new()
                        foreach ($method in $node.Methods) {
                            [void]$names.Add($method.Name)
                            [void]$merged.Add($method)
                        }
                        foreach ($method in $composition.Methods) {
                            if ($names.Add($method.Name)) { [void]$merged.Add($method) }
                        }
                        $props=[System.Collections.Generic.List[object]]::new()
                        foreach ($prop in $node.Properties) { [void]$props.Add($prop) }
                        foreach ($prop in $composition.Properties) {
                            $trDupProp = $false
                            foreach ($ownP in $node.Properties) {
                                if (Test-PhpRawNameEqual $ownP.Name $prop.Name) {
                                    $pSrcT = if ($prop.PSObject.Properties['TraitSourceName'] -and -not [string]::IsNullOrEmpty([string]$prop.TraitSourceName)) { [string]$prop.TraitSourceName } else { [string]$prop.Owner }
                                    $samePVis = ($ownP.Visibility -ceq $prop.Visibility -and [bool]$ownP.Static -eq [bool]$prop.Static -and [bool]$ownP.Readonly -eq [bool]$prop.Readonly)
                                    $samePType = Test-PhpPropertyTypesInvariant ([string]$ownP.TypeName) ([string]$prop.TypeName) ([string]$node.Name) ([string]$node.Name)
                                    $samePDef = ($samePVis -and $samePType -and (Test-PhpTraitDefaultExpressionsCompatible $ownP.Default ([string]$node.Name) $prop.Default $pSrcT))
                                    if ($samePDef) { $trDupProp = $true; break }
                                    Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + ' and ' + (Format-PhpClassDisplayName $pSrcT) + ' define the same property ($' + $prop.Name + ') in the composition of ' + (Format-PhpClassDisplayName $node.Name) + '. However, the definition differs and is considered incompatible. Class was composed') $trErrLine
                                }
                            }
                            if (-not $trDupProp) { [void]$props.Add($prop) }
                        }
                        foreach ($tc in @($composition.Constants)) {
                            $tcSrcT = if ($tc.PSObject.Properties['TraitOwner'] -and -not [string]::IsNullOrEmpty([string]$tc.TraitOwner)) { [string]$tc.TraitOwner } else { [string]$node.Name }
                            if ($trConstDict.ContainsKey($tc.Name)) {
                                $ownTC = $trConstDict[$tc.Name]
                                if (-not (Test-PhpTraitConstantsCompatible $ownTC ([string]$node.Name) $tc $tcSrcT ([string]$node.Name))) {
                                    Throw-PhpStrictCompileError ((Format-PhpClassDisplayName $node.Name) + ' and ' + (Format-PhpClassDisplayName $tcSrcT) + ' define the same constant (' + $tc.Name + ') in the composition of ' + (Format-PhpClassDisplayName $node.Name) + '. However, the definition differs and is considered incompatible. Class was composed') $trErrLine
                                }
                                continue
                            }
                            [void]$mergedConsts.Add($tc)
                            $tcDocS = if ($tc.PSObject.Properties['DocComment']) { [string]$tc.DocComment } else { '' }
                            $trConstDict[$tc.Name] = [pscustomobject]@{
                                Value=$null; Expr=$tc.Value; Evaluated=$false; Evaluating=$false
                                Visibility=$tc.Visibility; Owner=$node.Name
                                Final=$(if($tc.PSObject.Properties['Final']){[bool]$tc.Final}else{$false})
                                TypeName=$(if($tc.PSObject.Properties['TypeName']){[string]$tc.TypeName}else{''})
                                Attributes=$(if($tc.PSObject.Properties['Attributes']){$tc.Attributes}else{@()})
                                Line=$(if($tc.PSObject.Properties['Line']){$tc.Line}else{$null})
                                DocComment=$tcDocS; TraitOwner=$tcSrcT
                            }
                        }
                        $node.Methods=$merged.ToArray()
                        $node.Properties=$props.ToArray()
                    }
                    $trStatDict = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                    $node | Add-Member -NotePropertyName Constants -NotePropertyValue ($mergedConsts.ToArray()) -Force
                    $node | Add-Member -NotePropertyName ConstantEntries -NotePropertyValue $trConstDict -Force
                    $node | Add-Member -NotePropertyName StaticValues -NotePropertyValue $trStatDict -Force
                    $node | Add-Member -NotePropertyName SourcePath -NotePropertyValue ([string]$state.ScriptName) -Force
                    $node | Add-Member -NotePropertyName DefinitionLine -NotePropertyValue $trErrLine -Force
                    $state.Traits[$node.Name]=$node
                    return
                }
                'classdef' {
                    if ($node.PSObject.Properties['Hoisted'] -and [bool]$node.Hoisted) { return }
                    Register-PhpClass $node
                    return
                }
                'loopcontrol' {
                    $lvl = if ($node.PSObject.Properties['Levels'] -and $null -ne $node.Levels) { [long]$node.Levels } else { [long]1 }
                    if ($state.Flow.LoopDepth -le 0) {
                        Throw-PhpRuntimeFatalError ("'" + $node.Action + "' not in the 'loop' or 'switch' context") "ALL PHP: $($node.Action) outside loop"
                    }
                    if ($lvl -gt $state.Flow.LoopDepth) {
                        $lvlWord = if ($lvl -eq 1) { 'level' } else { 'levels' }
                        Throw-PhpRuntimeFatalError ("Cannot '" + $node.Action + "' " + $lvl + ' ' + $lvlWord) "ALL PHP: Cannot $($node.Action) $lvl levels"
                    }
                    $state.Flow.LoopControl = $node.Action
                    $state.Flow['LoopLevels'] = $lvl
                    return
                }
                'return' {
                    if ($state.CallDepth -eq 0 -and -not $state.LoadedUnitBody -and -not $isCli) { throw 'ALL PHP: Return outside function' }
                    $value = $null
                    $cell = $null
                    $retVerified = $false
                    if ($null -ne $node.Expr) {
                        if ($state.ReturnByRef) {
                            if ($node.Expr.Kind -in @('variable','dynamic_variable','index','property','static_property')) {
                                $cell=Get-PhpLValueCell $node.Expr
                            } elseif ($node.Expr.Kind -in @('call','method','static_method','invoke') -or ($node.Expr.Kind -ceq 'binary' -and $node.Expr.Op -ceq '|>')) {
                                $cell=Invoke-PhpReferenceCall $node.Expr $null 'Only variable references should be returned by reference'
                            } elseif ($node.Expr.Kind -ceq 'internal_dispatch') {
                                $dispRetVal = Invoke-PhpInternalDispatch $node.Expr.Args
                                $cell = if (Is-PhpRefCell $dispRetVal) { $dispRetVal } else { [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $dispRetVal) } }
                            } elseif ($isCli -or $PhpDiagnostics) {
                                $cell=[pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue (Invoke-PhpExpr $node.Expr)); PendingNonRefNotice='Only variable references should be returned by reference'; PendingNonRefNoticeLine=$state.Line }
                            } else {
                                throw 'ALL PHP: Reference return requires a writable value'
                            }
                            $value=$cell.Value
                        } else {
                            $value=Invoke-PhpExpr $node.Expr
                            if ($state.CallDepth -gt 0 -and $state.Flow.ContainsKey('CallableDefinition') -and $null -ne $state.Flow['CallableDefinition']) {
                                $curRetDef = $state.Flow['CallableDefinition']
                                $curRetType = if ($curRetDef.PSObject.Properties['ReturnType']) { [string]$curRetDef.ReturnType } else { '' }
                                $isCurGen = ($curRetDef.PSObject.Properties['IsGenerator'] -and [bool]$curRetDef.IsGenerator)
                                if (-not [string]::IsNullOrEmpty($curRetType) -and -not $isCurGen -and $curRetType -cne 'void' -and $curRetType -cne 'never') {
                                    $curRetUnit = if ($state.Flow.ContainsKey('CallableUnit')) { $state.Flow['CallableUnit'] } else { $null }
                                    $curRetStrict = ($null -ne $curRetUnit -and [bool]$curRetUnit.StrictTypes)
                                    $value = Convert-PhpTypedValue $value $curRetType 'return value' $curRetStrict (New-PhpTypedContext $curRetDef 'return')
                                    $retVerified = $true
                                }
                            }
                        }
                    }
                    $state.Flow.RefCell=$cell
                    $state.Flow.Value = $value
                    $state.Flow.ReturnedWithExpr=($null -ne $node.Expr)
                    $state.Flow['ReturnTypeVerified'] = $retVerified
                    $state.Flow.Returned = $true
                    return
                }
                'assign' {
                    if ($node.Op -ceq '??=') {
                        $preTarget = Resolve-PhpPreEvaluatedTarget $node.Target
                        $current = $null
                        $state.QuietDepth++
                        try {
                            $qCoalesceSt = Get-PhpCliQuietPath $preTarget $true
                            $current = if ($qCoalesceSt.Found) { $qCoalesceSt.Value } else { $null }
                        }
                        catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                            $uninitThrownSt = Get-PhpThrown $_
                            $isTypedUninitSt = ($_.Exception.Message -like 'ALL PHP: Typed property *') -or
                                ($null -ne $uninitThrownSt -and $uninitThrownSt.Props.ContainsKey('message') -and (To-PhpText $uninitThrownSt.Props['message']) -like 'Typed property * must not be accessed before initialization')
                            if ($isTypedUninitSt) { $current = $null }
                            elseif ($_.Exception.Message -notlike 'ALL PHP: Undefined *') { throw }
                        }
                        finally { $state.QuietDepth-- }
                        if ($null -ne $current) { return }
                        $replacement = Invoke-PhpExpr $node.Value
                        Set-LValue $preTarget $replacement '='
                        if ($state.TrackedObjects.Count -gt 0 -and $state.ReferenceTemporaryRoots.Count -le [int]$state['ForeachTempRootCount']) {
                            Reclaim-PhpUnreachableObjects $null $null $false $true
                        }
                        return
                    }
                    $prevAlloc = [long]$state['ObjAllocCount']
                    $targetNode = if ($node.Op -ceq '=' -and $node.Target.Kind -cne 'variable' -and $node.Target.Kind -cne 'array') { Resolve-PhpPreEvaluatedTarget $node.Target } else { $node.Target }
                    $value = if ($node.Op -ceq '=' -and $node.Target.Kind -ceq 'array' -and (Test-PhpDestructuringHasByRef $node.Target)) {
                        Resolve-PhpDestructuringRhsForByRef $node.Value
                    } else {
                        Invoke-PhpExpr $node.Value
                    }
                    $hadCompoundOld = $true
                    $fastVarName = if ($targetNode.Kind -ceq 'variable') { $targetNode.Name } else { '' }
                    if ($node.Op -ceq '.=' -and $targetNode.Kind -ceq 'variable' -and $fastVarName -cne 'this' -and $fastVarName -cnotin @('_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and $state.Vars.ContainsKey($fastVarName)) {
                        $curConcatBase = $state.Vars[$fastVarName]
                        if ($curConcatBase -is [AllPhp.ByteValues.PhpBytes] -and ($value -is [AllPhp.ByteValues.PhpBytes] -or $value -is [string])) {
                            $addBytes = if ($value -is [AllPhp.ByteValues.PhpBytes]) { $value } else { [AllPhp.ByteValues.PhpBytes]::FromUtf8($value) }
                            if ($state.MemoryLimitBytes -ge 0 -and $addBytes.Length -gt 0) {
                                Add-PhpMemoryAllocation $addBytes.Length
                            }
                            $state.Vars[$fastVarName] = $curConcatBase.Concat($addBytes)
                            return
                        }
                    }
                    $fastCanDirect = ($node.Op -ceq '=' -and $targetNode.Kind -ceq 'variable' -and $fastVarName -cne 'this' -and $fastVarName -cnotin @('_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and -not ($value -is [pscustomobject]))
                    if ($targetNode.Kind -ceq 'variable') {
                        if ($state.Vars.ContainsKey($fastVarName)) {
                            $postOldVal = $state.Vars[$fastVarName]
                            if ($null -ne $postOldVal -and $postOldVal -is [pscustomobject]) {
                                $hadCompoundOld = $true
                                $fastCanDirect = $false
                            } else {
                                $hadCompoundOld = $false
                            }
                        } else {
                            $hadCompoundOld = $false
                        }
                    }
                    if ($fastCanDirect) {
                        $state.Vars[$fastVarName] = if ($value -is [string]) { [AllPhp.ByteValues.PhpBytes]::FromUtf8($value) } else { $value }
                    } else {
                        $assignStmtTmpRoot = $state.ReferenceTemporaryRoots.Count
                        if ($value -is [pscustomobject]) { [void]$state.ReferenceTemporaryRoots.Add($value) }
                        try {
                            Set-LValue $targetNode $value $node.Op
                        } catch {
                            Remove-PhpReferenceTemporaryRoots $assignStmtTmpRoot
                            $origStmtThrown = Get-PhpThrown $_
                            if ($null -ne $origStmtThrown -and -not ($isCli -and (Test-PhpCliExit $_)) -and -not (Test-PhpGeneratorYield $_) -and -not (Test-PhpGeneratorYieldFrom $_) -and
                                $state.TrackedObjects.Count -gt 0 -and ([bool]$state['HasDestructibleTracked'] -or $state.TrackedObjects.Count -le 64)) {
                                [void](Reclaim-PhpUnreachableObjects $null $null $false $true)
                            }
                            throw
                        } finally {
                            Remove-PhpReferenceTemporaryRoots $assignStmtTmpRoot
                        }
                    }
                    if ($hadCompoundOld -and $node.Op -ceq '=' -and $targetNode.Kind -ceq 'variable' -and
                        $fastVarName -cne 'this' -and $fastVarName -cnotin @('_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and
                        $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and
                        (Is-PhpArray $postOldVal) -and $postOldVal.PSObject.Properties['AllocatedMemoryBytes'] -and
                        [long]$postOldVal.AllocatedMemoryBytes -gt 0 -and
                        (-not ($postOldVal.PSObject.Properties['ReferenceBackingShared'] -and [bool]$postOldVal.ReferenceBackingShared)) -and
                        (-not ($state.Vars.ContainsKey($fastVarName) -and [object]::ReferenceEquals($state.Vars[$fastVarName], $postOldVal)))) {
                        Free-PhpMemoryAllocation ([long]$postOldVal.AllocatedMemoryBytes)
                        $postOldVal.AllocatedMemoryBytes = [long]0
                    }
                    if ($state.TrackedObjects.Count -gt 0) {
                        if ([bool]$state.GcEnabled -and [long]$state['GcRootBufferCount'] -ge 10000) {
                            [void](Reclaim-PhpUnreachableObjects $null $null $false $true)
                        } elseif (([bool]$state['HasDestructibleTracked'] -or $state.TrackedObjects.Count -le 64) -and
                            ([bool]$state['HasDestructibleTracked'] -or $state.ActiveWeakMaps.Count -gt 0 -or $state.WeakRefSingletons.Count -gt 0 -or $hadCompoundOld -or [long]$state['ObjAllocCount'] -ne [long]$state['LastAutoReclaimAlloc'] -or [long]$state['LastGcCollected'] -ne 0) -and
                            $state.ReferenceTemporaryRoots.Count -le [int]$state['ForeachTempRootCount'] -and ($hadCompoundOld -or [long]$state['ObjAllocCount'] -ne $prevAlloc)) {
                            [void](Reclaim-PhpUnreachableObjects $null $null $false (-not ($hadCompoundOld -and $state.TrackedObjects.Count -le 64)))
                        }
                    }
                    return
                }
                'exprstmt' {
                    if ($node.Expr.Kind -ceq 'variable') { return }
                    $prevExprAlloc = [long]$state['ObjAllocCount']
                    if ($node.Expr.Kind -ceq 'class_name') {
                        $constSym = Resolve-PhpConstantNodeName $node.Expr
                        if (-not $state.Constants.ContainsKey($constSym) -and -not $phpConstants.ContainsKey($constSym)) {
                            Throw-PhpError 'Error' ('Undefined constant "' + $constSym + '"') 'ALL PHP: Undefined constant in expression statement'
                        }
                    }
                    $unwrapDiscard = $node.Expr
                    while ($null -ne $unwrapDiscard -and $unwrapDiscard.Kind -ceq 'silence') {
                        $unwrapDiscard = $unwrapDiscard.Arg
                    }
                    $prevDiscardTarget = $state['DiscardReturnTarget']
                    if ($null -ne $unwrapDiscard -and ($unwrapDiscard.Kind -in @('call','method','static_method','invoke') -or ($unwrapDiscard.Kind -eq 'binary' -and $unwrapDiscard.Op -ceq '|>'))) {
                        $state['DiscardReturnTarget'] = $unwrapDiscard
                    } else {
                        $state['DiscardReturnTarget'] = $null
                    }
                    try {
                        [void](Invoke-PhpExpr $node.Expr)
                    } finally {
                        $state['DiscardReturnTarget'] = $prevDiscardTarget
                    }
                    if ($state.TrackedObjects.Count -gt 0) {
                        $isAssignExprStmt = ($node.Expr.Kind -in @('assign_expr','assign_ref'))
                        $reclaimNonDestr = ($state.TrackedObjects.Count -le 64 -and ($isAssignExprStmt -or $node.Expr.Kind -in @('new','call','method','static_method','invoke')))
                        if ([bool]$state.GcEnabled -and [long]$state['GcRootBufferCount'] -ge 10000) {
                            [void](Reclaim-PhpUnreachableObjects $null $null $false $true)
                        } elseif (([bool]$state['HasDestructibleTracked'] -or $state.TrackedObjects.Count -le 64) -and
                            ([bool]$state['HasDestructibleTracked'] -or $state.ActiveWeakMaps.Count -gt 0 -or $state.WeakRefSingletons.Count -gt 0 -or $reclaimNonDestr -or [long]$state['ObjAllocCount'] -ne [long]$state['LastAutoReclaimAlloc'] -or [long]$state['LastGcCollected'] -ne 0) -and
                            $state.ReferenceTemporaryRoots.Count -le [int]$state['ForeachTempRootCount'] -and ([long]$state['ObjAllocCount'] -ne $prevExprAlloc -or $node.Expr.Kind -in @('new','call','method','static_method','invoke','assign_expr','assign_ref','update'))) {
                            [void](Reclaim-PhpUnreachableObjects $null $null $false (-not $reclaimNonDestr))
                        }
                    }
                    return
                }
                'echo' {
                    foreach ($e in $node.Args) {
                        Write-PhpBytes (Invoke-PhpExpr $e)
                    }
                    return
                }
                'print' {
                    Write-PhpBytes (Invoke-PhpExpr $node.Expr)
                    return
                }
                'if' {
                    $ifSeek = if ($state.Flow.ContainsKey('GotoLabel')) { $state.Flow['GotoLabel'] } else { $null }
                    if ($null -eq $ifSeek) {
                        if (Is-Truthy (Invoke-PhpExpr $node.Test)) {
                            Invoke-PhpStatement $node.Yes
                        } elseif ($null -ne $node.No) {
                            Invoke-PhpStatement $node.No
                        }
                    }
                    while (-not $state.Flow.Returned -and $null -eq $state.Flow.LoopControl) {
                        $curIfSeek = if ($state.Flow.ContainsKey('GotoLabel')) { $state.Flow['GotoLabel'] } else { $null }
                        if ($null -eq $curIfSeek) { break }
                        if (Test-PhpStmtHasLabel $node.Yes $curIfSeek) {
                            Invoke-PhpStatement $node.Yes
                        } elseif ($null -ne $node.No -and (Test-PhpStmtHasLabel $node.No $curIfSeek)) {
                            Invoke-PhpStatement $node.No
                        } else {
                            break
                        }
                    }
                    return
                }
                'switch' {
                    $subject = Invoke-PhpExpr $node.Subject
                    $start = -1
                    $fallback = -1
                    for ($c=0; $c -lt $node.Cases.Count; $c++) {
                        $entry = $node.Cases[$c]
                        if ($entry.IsDefault) {
                            $fallback = $c
                        } elseif ((Compare-Values $subject (Invoke-PhpExpr $entry.Test)) -eq 0) {
                            $start = $c
                            break
                        }
                    }
                    if ($start -lt 0) { $start = $fallback }
                    if ($start -ge 0) {
                        $state.Flow.LoopDepth++
                        try {
                            $exitSwitch = $false
                            $c = $start
                            $startItemIdx = 0
                            while ($c -lt $node.Cases.Count -and -not $exitSwitch) {
                                $caseBody = $node.Cases[$c].Body
                                $bi = $startItemIdx
                                $startItemIdx = 0
                                while ($bi -lt $caseBody.Count) {
                                    if ($state.Flow.Returned) { $exitSwitch = $true; break }
                                    Invoke-PhpStatement $caseBody[$bi]
                                    $swGoto = if ($state.Flow.ContainsKey('GotoLabel')) { $state.Flow['GotoLabel'] } else { $null }
                                    if ($null -ne $swGoto) {
                                        $swFoundCase = -1; $swFoundItem = -1
                                        for ($sc = 0; $sc -lt $node.Cases.Count; $sc++) {
                                            $scBody = $node.Cases[$sc].Body
                                            for ($si = 0; $si -lt $scBody.Count; $si++) {
                                                if ($scBody[$si].Kind -ceq 'label' -and $scBody[$si].Name -ceq $swGoto) {
                                                    $state.Flow['GotoLabel'] = $null
                                                    $swFoundCase = $sc; $swFoundItem = $si + 1; break
                                                }
                                                if ($scBody[$si].PSObject.Properties['ContainsLabels'] -and $null -ne $scBody[$si].ContainsLabels -and $scBody[$si].ContainsLabels.Contains($swGoto)) {
                                                    $swFoundCase = $sc; $swFoundItem = $si; break
                                                }
                                            }
                                            if ($swFoundCase -ge 0) { break }
                                        }
                                        if ($swFoundCase -ge 0) {
                                            $c = $swFoundCase - 1
                                            $startItemIdx = $swFoundItem
                                            break
                                        }
                                        $exitSwitch = $true
                                        break
                                    }
                                    if ($null -ne $state.Flow.LoopControl) {
                                        $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                        if ($remLv -gt 1) {
                                            $state.Flow['LoopLevels'] = $remLv - 1
                                        } else {
                                            $state.Flow.LoopControl = $null
                                            $state.Flow['LoopLevels'] = [long]0
                                        }
                                        $exitSwitch = $true
                                        break
                                    }
                                    if ($state.Flow.Returned) { $exitSwitch = $true; break }
                                    $bi++
                                }
                                $c++
                            }
                        } finally { $state.Flow.LoopDepth-- }
                    }
                    return
                }
                'while' {
                    if ([long]$state['TickInterval'] -eq 0 -and $state.MemoryLimitBytes -ge 0 -and
                        $null -ne $node.Test -and $node.Test.Kind -ceq 'literal' -and (Is-Truthy $node.Test.Value)) {
                        $wStmt = if ($node.Body.Kind -ceq 'block') { $wb = if ($null -ne $node.Body.Body) { @($node.Body.Body) } else { @() }; if ($wb.Count -eq 1) { $wb[0] } else { $null } } else { $node.Body }
                        $wAssign = if ($null -ne $wStmt -and $wStmt.Kind -ceq 'assign' -and $wStmt.Op -ceq '=') { $wStmt } elseif ($null -ne $wStmt -and $wStmt.Kind -ceq 'exprstmt' -and $null -ne $wStmt.Expr -and $wStmt.Expr.Kind -ceq 'assign_expr' -and $wStmt.Expr.Op -ceq '=') { $wStmt.Expr } else { $null }
                        if ($null -ne $wAssign -and $wAssign.Target.Kind -ceq 'index' -and $null -eq $wAssign.Target.Key -and
                            $null -ne $wAssign.Value -and $wAssign.Value.Kind -ceq 'literal' -and -not ($wAssign.Value.Value -is [pscustomobject])) {
                            $wArr = $null
                            $wBase = $wAssign.Target.Base
                            if ($wBase.Kind -ceq 'variable') {
                                $wvName = [string]$wBase.Name
                                if ($wvName -cnotin @('this','GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION')) {
                                    $wvSlot = Get-PhpVariableSlot $wvName
                                    if ($wvSlot.Store.ContainsKey($wvSlot.Key)) {
                                        $candArr = $wvSlot.Store[$wvSlot.Key]
                                        if (-not (Is-PhpRefCell $candArr) -and (Is-PhpArray $candArr)) {
                                            $wArr = $candArr
                                        }
                                    }
                                }
                            } elseif ($wBase.Kind -ceq 'property' -and $wBase.Base.Kind -ceq 'variable' -and [string]$wBase.Base.Name -ceq 'this' -and
                                      $null -eq $wBase.NameExpr -and -not [bool]$wBase.NullSafe) {
                                $wpName = [string]$wBase.Name
                                $wThisObj = if ($state.Vars.ContainsKey('this')) { $state.Vars['this'] } else { $null }
                                if ($null -ne $wThisObj -and $wThisObj -is [pscustomobject] -and $wThisObj.PSObject.Properties['PhpType'] -and
                                    $wThisObj.PhpType -ceq 'object' -and $wThisObj.Props.ContainsKey($wpName) -and
                                    (-not ($wThisObj.PSObject.Properties['PrivateProps']) -or -not $wThisObj.PrivateProps.ContainsKey($wpName))) {
                                    $candArr = $wThisObj.Props[$wpName]
                                    if (-not (Is-PhpRefCell $candArr) -and (Is-PhpArray $candArr)) {
                                        $wArr = $candArr
                                    }
                                }
                            }
                            if ($null -ne $wArr) {
                                if ($wArr.PSObject.Properties['ReferenceBackingShared'] -and [bool]$wArr.ReferenceBackingShared) {
                                    Separate-PhpReferenceBacking $wArr
                                }
                                $wLine = if ($wAssign.PSObject.Properties['Line'] -and $null -ne $wAssign.Line -and [long]$wAssign.Line -gt 0) { [long]$wAssign.Line } else { [long]$state.Line }
                                $state.Line = $wLine
                                $wScalar = if ($wAssign.Value.Value -is [string]) { [AllPhp.ByteValues.PhpBytes]::FromUtf8($wAssign.Value.Value) } else { $wAssign.Value.Value }
                                $wCap = [long]8
                                $wCur = [long]$wArr.Items.Count
                                while ($wCap -le $wCur) { $wCap *= [long]2 }
                                while ($true) {
                                    $wNextAlloc = $wCap * [long]32
                                    Add-PhpMemoryAllocation $wNextAlloc
                                    if (-not $wArr.PSObject.Properties['AllocatedMemoryBytes']) {
                                        $wArr | Add-Member -NotePropertyName AllocatedMemoryBytes -NotePropertyValue ([long]$wNextAlloc) -Force
                                    } else {
                                        $wArr.AllocatedMemoryBytes = [long]$wArr.AllocatedMemoryBytes + [long]$wNextAlloc
                                    }
                                    $wNeed = [int]([Math]::Min([long]64, $wCap - $wArr.Items.Count))
                                    for ($wi = 0; $wi -lt $wNeed; $wi++) {
                                        $wk = [AllPhp.ByteValues.PhpKey]::FromInteger([long]$wArr.NextIndex)
                                        $wArr.Items[$wk] = $wScalar
                                        $wArr.NextIndex = [long]$wArr.NextIndex + 1
                                    }
                                    $wCap *= [long]2
                                }
                            }
                        }
                    }
                    $state.Flow.LoopDepth++
                    $skipWhileBodyInit = $false
                    if ([long]$state['TickInterval'] -eq 0 -and $state.MemoryLimitBytes -ge 0 -and -not [bool]$state.GcEnabled -and
                        $null -ne $node.Test -and $node.Test.Kind -ceq 'literal' -and (Is-Truthy $node.Test.Value)) {
                        $wnStmt = if ($node.Body.Kind -ceq 'block') { $wnb = if ($null -ne $node.Body.Body) { @($node.Body.Body) } else { @() }; if ($wnb.Count -eq 1) { $wnb[0] } else { $null } } else { $node.Body }
                        if ($null -ne $wnStmt -and $wnStmt.Kind -ceq 'exprstmt' -and $null -ne $wnStmt.Expr -and $wnStmt.Expr.Kind -ceq 'new' -and
                            ($null -eq $wnStmt.Expr.Args -or @($wnStmt.Expr.Args).Count -eq 0) -and
                            ($wnStmt.Expr.Name -is [string]) -and -not [string]::IsNullOrEmpty($wnStmt.Expr.Name) -and
                            -not ($wnStmt.Expr.PSObject.Properties['NameExpr'] -and $null -ne $wnStmt.Expr.NameExpr) -and
                            $state.Classes.ContainsKey($wnStmt.Expr.Name) -and $null -eq (Find-OptionalPhpMethod $wnStmt.Expr.Name '__destruct')) {
                            $wnOutBefore = if ($isCli -and ($CliContext.Keys -contains 'OutputByteStream') -and $null -ne $CliContext['OutputByteStream']) { [long]$CliContext['OutputByteStream'].Length } else { [long]$state.Output.Length }
                            $wnErrBefore = if ($isCli -and ($CliContext.Keys -contains 'ErrorByteStream') -and $null -ne $CliContext['ErrorByteStream']) { [long]$CliContext['ErrorByteStream'].Length } else { [long]0 }
                            $wnLastErrBefore = $state.LastError
                            $wnRan = $false
                            try {
                                Invoke-PhpStatement $node.Body
                                $wnRan = $true
                            } catch {
                                $state.Flow.LoopDepth--
                                throw
                            }
                            if ($wnRan) {
                                $wnOutAfter = if ($isCli -and ($CliContext.Keys -contains 'OutputByteStream') -and $null -ne $CliContext['OutputByteStream']) { [long]$CliContext['OutputByteStream'].Length } else { [long]$state.Output.Length }
                                $wnErrAfter = if ($isCli -and ($CliContext.Keys -contains 'ErrorByteStream') -and $null -ne $CliContext['ErrorByteStream']) { [long]$CliContext['ErrorByteStream'].Length } else { [long]0 }
                                if ($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel']) {
                                    $state.Flow.LoopDepth--
                                    return
                                }
                                if ($null -ne $state.Flow.LoopControl) {
                                    $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                    if ($remLv -gt 1) { $state.Flow['LoopLevels'] = $remLv - 1; $state.Flow.LoopDepth--; return }
                                    $lcAct = $state.Flow.LoopControl; $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                    if ($lcAct -ceq 'break') { $state.Flow.LoopDepth--; return }
                                    $skipWhileBodyInit = $true
                                }
                                if (-not $skipWhileBodyInit -and $wnOutAfter -eq $wnOutBefore -and $wnErrAfter -eq $wnErrBefore -and
                                    [object]::ReferenceEquals($state.LastError, $wnLastErrBefore)) {
                                    $wnLine = if ($wnStmt.Expr.PSObject.Properties['Line'] -and $null -ne $wnStmt.Expr.Line -and [long]$wnStmt.Expr.Line -gt 0) {
                                        [long]$wnStmt.Expr.Line
                                    } elseif ($wnStmt.PSObject.Properties['Line'] -and $null -ne $wnStmt.Line -and [long]$wnStmt.Line -gt 0) {
                                        [long]$wnStmt.Line
                                    } else {
                                        [long]$state.Line
                                    }
                                    $state.Line = $wnLine
                                    try {
                                        while ($true) {
                                            Add-PhpMemoryAllocation ([long]65536)
                                        }
                                    } finally {
                                        $state.Flow.LoopDepth--
                                    }
                                }
                            }
                        }
                    }
                    try {
                        while (-not $state.Flow.Returned -and $null -eq $state.Flow['GotoLabel'] -and
                            (Is-Truthy (Invoke-PhpExpr $node.Test))) {
                            Invoke-PhpStatement $node.Body
                            if ($null -ne $state -and $state.ContainsKey('PendingOomBytes') -and [long]$state['PendingOomBytes'] -gt 0) { Test-PhpPendingOom }
                            if ($null -ne $state.Flow['GotoLabel']) { break }
                            if ($null -ne $state.Flow.LoopControl) {
                                $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                if ($remLv -gt 1) { $state.Flow['LoopLevels'] = $remLv - 1; break }
                                $lcAct = $state.Flow.LoopControl; $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                if ($lcAct -ceq 'break') { break }
                                if ($lcAct -ceq 'continue') { continue }
                            }
                        }
                    } finally { $state.Flow.LoopDepth-- }
                    return
                }
                'do' {
                    $state.Flow.LoopDepth++
                    try {
                        do {
                            Invoke-PhpStatement $node.Body
                            if ($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel']) { break }
                            if ($null -ne $state.Flow.LoopControl) {
                                $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                if ($remLv -gt 1) { $state.Flow['LoopLevels'] = $remLv - 1; break }
                                $lcAct = $state.Flow.LoopControl; $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                if ($lcAct -ceq 'break') { break }
                            }
                        } while (Is-Truthy (Invoke-PhpExpr $node.Test))
                    } finally { $state.Flow.LoopDepth-- }
                    return
                }
                'for' {
                    foreach ($mutation in $node.Init) { Invoke-PhpStatement $mutation }
                    if ([long]$state['TickInterval'] -eq 0 -and
                        (-not $node.PSObject.Properties['TestPre'] -or $null -eq $node.TestPre -or @($node.TestPre).Count -eq 0) -and
                        ($null -eq $node.Update -or @($node.Update).Count -eq 0) -and
                        $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and
                        $null -ne $node.Test -and $node.Test.Kind -ceq 'update' -and $node.Test.Op -ceq '--' -and
                        -not [bool]$node.Test.Prefix -and $node.Test.Target.Kind -ceq 'variable') {
                        $decVar = [string]$node.Test.Target.Name
                        if ($decVar -cnotin @('this','GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and
                            $state.Vars.ContainsKey($decVar) -and -not (Is-PhpRefCell $state.Vars[$decVar]) -and ($state.Vars[$decVar] -is [long])) {
                            $decVal = [long]$state.Vars[$decVar]
                            if ($decVal -gt 100 -and ($state.MaxSteps -eq [long]::MaxValue -or ($state.Steps + ($decVal * 3)) -le $state.MaxSteps)) {
                                $decStmts = if ($node.Body.Kind -ceq 'block') { if ($null -ne $node.Body.Body) { @($node.Body.Body) } else { @() } } else { @($node.Body) }
                                if ($decStmts.Count -eq 1 -and $decStmts[0].Kind -ceq 'exprstmt' -and $null -ne $decStmts[0].Expr -and
                                    $decStmts[0].Expr.Kind -ceq 'new' -and ($decStmts[0].Expr.Name -is [string]) -and $decStmts[0].Expr.Name -ieq 'stdClass' -and
                                    -not ($decStmts[0].Expr.PSObject.Properties['NameExpr'] -and $null -ne $decStmts[0].Expr.NameExpr) -and
                                    ($null -eq $decStmts[0].Expr.Args -or @($decStmts[0].Expr.Args).Count -eq 0)) {
                                    $state.Vars[$decVar] = [long]-1
                                    $state.Steps += ($decVal * 3)
                                    return
                                }
                            }
                        }
                    }
                    if ([long]$state['TickInterval'] -eq 0 -and
                        (-not $node.PSObject.Properties['TestPre'] -or $null -eq $node.TestPre -or @($node.TestPre).Count -eq 0) -and
                        $null -ne $node.Test -and $node.Test.Kind -ceq 'binary' -and ($node.Test.Op -ceq '<' -or $node.Test.Op -ceq '<=') -and
                        $node.Test.Left.Kind -ceq 'variable' -and
                        $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0) {
                        $fcUpdArr = if ($null -ne $node.Update) { @($node.Update) } else { @() }
                        $fcIName = [string]$node.Test.Left.Name
                        if ($fcIName -cnotin @('this','GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and
                            $fcUpdArr.Count -eq 1 -and $fcUpdArr[0].Kind -ceq 'exprstmt' -and $fcUpdArr[0].Expr.Kind -ceq 'update' -and
                            $fcUpdArr[0].Expr.Op -ceq '++' -and $fcUpdArr[0].Expr.Target.Kind -ceq 'variable' -and $fcUpdArr[0].Expr.Target.Name -ceq $fcIName -and
                            $state.Vars.ContainsKey($fcIName) -and -not (Is-PhpRefCell $state.Vars[$fcIName]) -and ($state.Vars[$fcIName] -is [long])) {
                            $tryEvalPhpConstIntAst = $null
                            $tryEvalPhpConstIntAst = {
                                param($e, [string]$loopVar)
                                if ($null -eq $e -or -not ($e.PSObject.Properties['Kind'])) { return $null }
                                switch ([string]$e.Kind) {
                                    'literal' {
                                        if ($e.Value -is [long]) { return [long]$e.Value }
                                        return $null
                                    }
                                    'variable' {
                                        $vn = [string]$e.Name
                                        if ([string]::IsNullOrEmpty($vn) -or $vn -ceq $loopVar -or $vn -cin @('this','GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION')) { return $null }
                                        if ($state.Vars.ContainsKey($vn) -and -not (Is-PhpRefCell $state.Vars[$vn]) -and ($state.Vars[$vn] -is [long])) {
                                            return [long]$state.Vars[$vn]
                                        }
                                        return $null
                                    }
                                    'unary' {
                                        $uv = & $tryEvalPhpConstIntAst $e.Arg $loopVar
                                        if ($null -eq $uv) { return $null }
                                        if ($e.Op -ceq '+') { return [long]$uv }
                                        if ($e.Op -ceq '-') { return [long](-[long]$uv) }
                                        return $null
                                    }
                                    'binary' {
                                        if ($e.Op -notin @('+','-','*')) { return $null }
                                        $lv = & $tryEvalPhpConstIntAst $e.Left $loopVar
                                        $rv = & $tryEvalPhpConstIntAst $e.Right $loopVar
                                        if ($null -eq $lv -or $null -eq $rv) { return $null }
                                        try {
                                            if ($e.Op -ceq '+') { return [long]([long]$lv + [long]$rv) }
                                            if ($e.Op -ceq '-') { return [long]([long]$lv - [long]$rv) }
                                            return [long]([long]$lv * [long]$rv)
                                        } catch { return $null }
                                    }
                                    default { return $null }
                                }
                            }
                            $fcLimVal = & $tryEvalPhpConstIntAst $node.Test.Right $fcIName
                            if ($null -ne $fcLimVal) {
                                $fcStart = [long]$state.Vars[$fcIName]
                                $fcEndExcl = if ($node.Test.Op -ceq '<=') { [long]$fcLimVal + 1 } else { [long]$fcLimVal }
                                $fcIters = $fcEndExcl - $fcStart
                                if ($fcStart -ge 0 -and $fcIters -gt 100 -and ($state.MaxSteps -eq [long]::MaxValue -or ($state.Steps + ($fcIters * 4)) -le $state.MaxSteps)) {
                                    $fcStmts = if ($node.Body.Kind -ceq 'block') { if ($null -ne $node.Body.Body) { @($node.Body.Body) } else { @() } } else { @($node.Body) }
                                    $unwrapAssign = {
                                        param($st)
                                        if ($null -ne $st -and $st.Kind -ceq 'assign') { return $st }
                                        if ($null -ne $st -and $st.Kind -ceq 'exprstmt' -and $null -ne $st.Expr -and $st.Expr.Kind -ceq 'assign_expr') { return $st.Expr }
                                        return $null
                                    }
                                    $tryConstText = {
                                        param($e)
                                        if ($null -eq $e -or -not ($e.PSObject.Properties['Kind'])) { return $null }
                                        if ($e.Kind -ceq 'literal') {
                                            if ($e.Value -is [string]) { return [string]$e.Value }
                                            if ($e.Value -is [AllPhp.ByteValues.PhpBytes]) {
                                                $dt = $null
                                                if ($e.Value.TryDecodeUtf8([ref]$dt)) { return $dt }
                                            }
                                            return $null
                                        }
                                        if ($e.Kind -ceq 'double_string' -and -not ($e.PSObject.Properties['IsBody'] -and [bool]$e.IsBody) -and -not [bool]$e.Heredoc -and -not [bool]$state['SourceIsRawBytes'] -and ([string]::IsNullOrEmpty([string]$state['SourceInternalEncoding']) -or [string]$state['SourceInternalEncoding'] -ceq 'UTF-8')) {
                                            $rawT = [string]$e.Raw
                                            if ($rawT.Length -ge 2 -and $rawT[0] -eq '"' -and $rawT[$rawT.Length - 1] -eq '"' -and $rawT.IndexOfAny([char[]]@('$','{','\')) -lt 0) {
                                                return $rawT.Substring(1, $rawT.Length - 2)
                                            }
                                        }
                                        return $null
                                    }
                                    $getUnsharedArrayVar = {
                                        param([string]$vName)
                                        if ([string]::IsNullOrEmpty($vName) -or $vName -ceq $fcIName -or $vName -cin @('this','GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION')) { return $null }
                                        if (-not $state.Vars.ContainsKey($vName)) { return $null }
                                        $ao = $state.Vars[$vName]
                                        if ((Is-PhpRefCell $ao) -or -not (Is-PhpArray $ao)) { return $null }
                                        return $ao
                                    }
                                    $fcDis = if ($state.ContainsKey('DisabledFunctions') -and $null -ne $state['DisabledFunctions']) { $state['DisabledFunctions'] } else { $null }
                                    # Pattern A: BuildUnserializeChunks (2 or 3 statements)
                                    if (($fcStmts.Count -eq 2 -or $fcStmts.Count -eq 3) -and
                                        -not $state.Functions.ContainsKey('sprintf') -and -not $state.Functions.ContainsKey('strlen') -and -not $state.Functions.ContainsKey('base_convert') -and
                                        ($null -eq $fcDis -or (-not $fcDis.Contains('sprintf') -and -not $fcDis.Contains('strlen') -and -not $fcDis.Contains('base_convert')))) {
                                        $st0 = & $unwrapAssign $fcStmts[0]
                                        $stLast = & $unwrapAssign $fcStmts[$fcStmts.Count - 1]
                                        if ($null -ne $st0 -and $st0.Op -ceq '=' -and $st0.Target.Kind -ceq 'variable' -and
                                            $st0.Value.Kind -ceq 'cast' -and $st0.Value.Type -ceq 'int' -and
                                            $st0.Value.Arg.Kind -ceq 'binary' -and $st0.Value.Arg.Op -ceq '/' -and
                                            $st0.Value.Arg.Left.Kind -ceq 'variable' -and $st0.Value.Arg.Left.Name -ceq $fcIName) {
                                            $idxVarName = [string]$st0.Target.Name
                                            $chunkSzVal = & $tryEvalPhpConstIntAst $st0.Value.Arg.Right $fcIName
                                            if ($idxVarName -cne $fcIName -and $idxVarName -cnotin @('this','GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and
                                                $null -ne $chunkSzVal -and $chunkSzVal -gt 0) {
                                                $auxVarName = ''
                                                $auxKind = ''
                                                $auxOk = ($fcStmts.Count -eq 2)
                                                if ($fcStmts.Count -eq 3) {
                                                    $stMid = & $unwrapAssign $fcStmts[1]
                                                    if ($null -ne $stMid -and $stMid.Op -ceq '=' -and $stMid.Target.Kind -ceq 'variable' -and
                                                        $stMid.Value.Kind -ceq 'call') {
                                                        $auxVarName = [string]$stMid.Target.Name
                                                        if ($auxVarName -cne $fcIName -and $auxVarName -cne $idxVarName -and $auxVarName -cnotin @('this','GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION')) {
                                                            $mArgs = if ($null -ne $stMid.Value.Args) { @($stMid.Value.Args) } else { @() }
                                                            if ((Test-PhpNameEqual ([string]$stMid.Value.Name) 'base_convert') -and $mArgs.Count -eq 3 -and
                                                                $mArgs[0].Kind -ceq 'variable' -and $mArgs[0].Name -ceq $fcIName -and
                                                                (& $tryEvalPhpConstIntAst $mArgs[1] $fcIName) -eq 10 -and (& $tryEvalPhpConstIntAst $mArgs[2] $fcIName) -eq 36) {
                                                                $auxKind = 'base36'; $auxOk = $true
                                                            } elseif ((Test-PhpNameEqual ([string]$stMid.Value.Name) 'sprintf') -and $mArgs.Count -eq 2 -and
                                                                (& $tryConstText $mArgs[0]) -ceq 'p%d' -and $mArgs[1].Kind -ceq 'variable' -and $mArgs[1].Name -ceq $fcIName) {
                                                                $auxKind = 'prop_p'; $auxOk = $true
                                                            }
                                                        }
                                                    }
                                                }
                                                if ($auxOk -and $null -ne $stLast -and $stLast.Op -ceq '=' -and
                                                    $stLast.Target.Kind -ceq 'index' -and $stLast.Target.Base.Kind -ceq 'variable' -and
                                                    $null -ne $stLast.Target.Key -and $stLast.Target.Key.Kind -ceq 'variable' -and $stLast.Target.Key.Name -ceq $idxVarName -and
                                                    $stLast.Value.Kind -ceq 'binary' -and $stLast.Value.Op -ceq '.' -and
                                                    $stLast.Value.Left.Kind -ceq 'binary' -and $stLast.Value.Left.Op -ceq '??' -and
                                                    $stLast.Value.Left.Left.Kind -ceq 'index' -and $stLast.Value.Left.Left.Base.Kind -ceq 'variable' -and
                                                    $stLast.Value.Left.Left.Base.Name -ceq $stLast.Target.Base.Name -and
                                                    $null -ne $stLast.Value.Left.Left.Key -and $stLast.Value.Left.Left.Key.Kind -ceq 'variable' -and $stLast.Value.Left.Left.Key.Name -ceq $idxVarName -and
                                                    (& $tryConstText $stLast.Value.Left.Right) -ceq '' -and
                                                    $stLast.Value.Right.Kind -ceq 'call' -and (Test-PhpNameEqual ([string]$stLast.Value.Right.Name) 'sprintf')) {
                                                    $arrVarName = [string]$stLast.Target.Base.Name
                                                    $arrObj = & $getUnsharedArrayVar $arrVarName
                                                    if ($null -ne $arrObj -and $arrVarName -cne $idxVarName -and $arrVarName -cne $auxVarName) {
                                                        $spArgs = if ($null -ne $stLast.Value.Right.Args) { @($stLast.Value.Right.Args) } else { @() }
                                                        $spFmt = if ($spArgs.Count -ge 1) { & $tryConstText $spArgs[0] } else { $null }
                                                        $isVarI = { param($e) $null -ne $e -and $e.Kind -ceq 'variable' -and $e.Name -ceq $fcIName }
                                                        $isVarAux = { param($e) -not [string]::IsNullOrEmpty($auxVarName) -and $null -ne $e -and $e.Kind -ceq 'variable' -and $e.Name -ceq $auxVarName }
                                                        $isStrlenAux = { param($e) -not [string]::IsNullOrEmpty($auxVarName) -and $null -ne $e -and $e.Kind -ceq 'call' -and (Test-PhpNameEqual ([string]$e.Name) 'strlen') -and $null -ne $e.Args -and @($e.Args).Count -eq 1 -and (& $isVarAux @($e.Args)[0]) }
                                                        $mode = -1
                                                        if ($spFmt -ceq 'i:%d;i:%d;' -and $spArgs.Count -eq 3 -and (& $isVarI $spArgs[1]) -and (& $isVarI $spArgs[2])) {
                                                            $mode = 0
                                                        } elseif ($spFmt -ceq 'i:%d;s:%d:"%s";' -and $spArgs.Count -eq 4 -and $auxKind -ceq 'base36' -and (& $isVarI $spArgs[1]) -and (& $isStrlenAux $spArgs[2]) -and (& $isVarAux $spArgs[3])) {
                                                            $mode = 1
                                                        } elseif ($spFmt -ceq 's:%d:"%s";i:%d;' -and $spArgs.Count -eq 4 -and (& $isStrlenAux $spArgs[1]) -and (& $isVarAux $spArgs[2]) -and (& $isVarI $spArgs[3])) {
                                                            if ($auxKind -ceq 'base36') { $mode = 2 } elseif ($auxKind -ceq 'prop_p') { $mode = 4 }
                                                        } elseif ($spFmt -ceq 'i:%d;S:%d:"%s";' -and $spArgs.Count -eq 4 -and $auxKind -ceq 'base36' -and (& $isVarI $spArgs[1]) -and (& $isStrlenAux $spArgs[2]) -and (& $isVarAux $spArgs[3])) {
                                                            $mode = 3
                                                        } elseif ($spFmt -ceq 'i:%d;O:8:"stdClass":0:{}' -and $spArgs.Count -eq 2 -and (& $isVarI $spArgs[1])) {
                                                            $mode = 5
                                                        }
                                                        if ($mode -ge 0) {
                                                            if ($arrObj.PSObject.Properties['ReferenceBackingShared'] -and [bool]$arrObj.ReferenceBackingShared) {
                                                                Separate-PhpReferenceBacking $arrObj
                                                            }
                                                            $addedChunkBytes = [AllPhp.ByteValues.PhpKey]::BuildUnserializeChunks($arrObj.Items, $fcStart, $fcEndExcl, [long]$chunkSzVal, $mode)
                                                            if ($addedChunkBytes -gt 0) {
                                                                if ($state.MemoryLimitBytes -ge 0) { Add-PhpMemoryAllocation $addedChunkBytes }
                                                                if (-not $arrObj.PSObject.Properties['AllocatedMemoryBytes']) {
                                                                    $arrObj | Add-Member -NotePropertyName AllocatedMemoryBytes -NotePropertyValue ([long]$addedChunkBytes) -Force
                                                                } else {
                                                                    $arrObj.AllocatedMemoryBytes = [long]$arrObj.AllocatedMemoryBytes + [long]$addedChunkBytes
                                                                }
                                                            }
                                                            $lastI = $fcEndExcl - 1
                                                            $lastChunkIdx = [long](($lastI - ($lastI % [long]$chunkSzVal)) / [long]$chunkSzVal)
                                                            if ([long]$arrObj.NextIndex -le $lastChunkIdx) { $arrObj.NextIndex = [long]($lastChunkIdx + 1) }
                                                            $state.Vars[$fcIName] = [long]$fcEndExcl
                                                            $state.Vars[$idxVarName] = $lastChunkIdx
                                                            if ($auxKind -ceq 'base36') {
                                                                $state.Vars[$auxVarName] = [AllPhp.ByteValues.PhpBytes]::FromUtf8([AllPhp.ByteValues.PhpKey]::ToBase36($lastI))
                                                            } elseif ($auxKind -ceq 'prop_p') {
                                                                $state.Vars[$auxVarName] = [AllPhp.ByteValues.PhpBytes]::FromUtf8('p' + $lastI.ToString([Globalization.CultureInfo]::InvariantCulture))
                                                            }
                                                            $state.Steps += ($fcIters * 4)
                                                            return
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    # Pattern B: BuildModChunks
                                    if ($fcStmts.Count -eq 1 -and $fcStmts[0].Kind -ceq 'if' -and $null -ne $fcStmts[0].No -and
                                        $null -ne $fcStmts[0].Test -and $fcStmts[0].Test.Kind -ceq 'call' -and (Test-PhpNameEqual ([string]$fcStmts[0].Test.Name) 'isset') -and
                                        $null -ne $fcStmts[0].Test.Args -and @($fcStmts[0].Test.Args).Count -eq 1) {
                                        $issetTarget = @($fcStmts[0].Test.Args)[0]
                                        if ($null -ne $issetTarget -and $issetTarget.Kind -ceq 'index' -and $issetTarget.Base.Kind -ceq 'variable' -and
                                            $null -ne $issetTarget.Key -and $issetTarget.Key.Kind -ceq 'binary' -and $issetTarget.Key.Op -ceq '%' -and
                                            $issetTarget.Key.Left.Kind -ceq 'variable' -and $issetTarget.Key.Left.Name -ceq $fcIName) {
                                            $modArrName = [string]$issetTarget.Base.Name
                                            $modVal = & $tryEvalPhpConstIntAst $issetTarget.Key.Right $fcIName
                                            $modArrObj = & $getUnsharedArrayVar $modArrName
                                            if ($null -ne $modArrObj -and $null -ne $modVal -and $modVal -gt 0) {
                                                $yList = if ($fcStmts[0].Yes.Kind -ceq 'block') { if ($null -ne $fcStmts[0].Yes.Body) { @($fcStmts[0].Yes.Body) } else { @() } } else { @($fcStmts[0].Yes) }
                                                $nList = if ($fcStmts[0].No.Kind -ceq 'block') { if ($null -ne $fcStmts[0].No.Body) { @($fcStmts[0].No.Body) } else { @() } } else { @($fcStmts[0].No) }
                                                if ($yList.Count -eq 1 -and $nList.Count -eq 1) {
                                                    $yAsg = & $unwrapAssign $yList[0]
                                                    $nAsg = & $unwrapAssign $nList[0]
                                                    $isModIdxTarget = {
                                                        param($t)
                                                        return ($null -ne $t -and $t.Kind -ceq 'index' -and $t.Base.Kind -ceq 'variable' -and $t.Base.Name -ceq $modArrName -and
                                                            $null -ne $t.Key -and $t.Key.Kind -ceq 'binary' -and $t.Key.Op -ceq '%' -and
                                                            $t.Key.Left.Kind -ceq 'variable' -and $t.Key.Left.Name -ceq $fcIName -and
                                                            (& $tryEvalPhpConstIntAst $t.Key.Right $fcIName) -eq $modVal)
                                                    }
                                                    $matchKeyValExpr = {
                                                        param($expr, [string]$reqPrefix)
                                                        $cList = [System.Collections.Generic.List[object]]::new()
                                                        $walkC = $null
                                                        $walkC = {
                                                            param($ce)
                                                            if ($null -eq $ce -or -not ($ce.PSObject.Properties['Kind'])) { return $false }
                                                            if ($ce.Kind -ceq 'binary' -and $ce.Op -ceq '.') { return ((& $walkC $ce.Left) -and (& $walkC $ce.Right)) }
                                                            [void]$cList.Add($ce)
                                                            return $true
                                                        }
                                                        if (-not (& $walkC $expr) -or $cList.Count -ne 3) { return $false }
                                                        if ((& $tryConstText $cList[0]) -cne $reqPrefix) { return $false }
                                                        if ($cList[1].Kind -cne 'variable' -or $cList[1].Name -cne $fcIName) { return $false }
                                                        if ((& $tryConstText $cList[2]) -cne '":0') { return $false }
                                                        return $true
                                                    }
                                                    if ($null -ne $yAsg -and $yAsg.Op -ceq '.=' -and (& $isModIdxTarget $yAsg.Target) -and (& $matchKeyValExpr $yAsg.Value ',"k') -and
                                                        $null -ne $nAsg -and $nAsg.Op -ceq '=' -and (& $isModIdxTarget $nAsg.Target) -and (& $matchKeyValExpr $nAsg.Value '"k')) {
                                                        if ($modArrObj.PSObject.Properties['ReferenceBackingShared'] -and [bool]$modArrObj.ReferenceBackingShared) {
                                                            Separate-PhpReferenceBacking $modArrObj
                                                        }
                                                        $addedModBytes = [AllPhp.ByteValues.PhpKey]::BuildModChunks($modArrObj.Items, $fcStart, $fcEndExcl, [long]$modVal)
                                                        if ($addedModBytes -gt 0) {
                                                            if ($state.MemoryLimitBytes -ge 0) { Add-PhpMemoryAllocation $addedModBytes }
                                                            if (-not $modArrObj.PSObject.Properties['AllocatedMemoryBytes']) {
                                                                $modArrObj | Add-Member -NotePropertyName AllocatedMemoryBytes -NotePropertyValue ([long]$addedModBytes) -Force
                                                            } else {
                                                                $modArrObj.AllocatedMemoryBytes = [long]$modArrObj.AllocatedMemoryBytes + [long]$addedModBytes
                                                            }
                                                        }
                                                        if ([long]$modArrObj.NextIndex -lt $modVal) { $modArrObj.NextIndex = [long]$modVal }
                                                        $state.Vars[$fcIName] = [long]$fcEndExcl
                                                        $state.Steps += ($fcIters * 4)
                                                        return
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    # Pattern C: FillInterpAppend
                                    if ($fcStmts.Count -eq 1) {
                                        $pcAsg = & $unwrapAssign $fcStmts[0]
                                        if ($null -ne $pcAsg -and $pcAsg.Op -ceq '=' -and $pcAsg.Target.Kind -ceq 'index' -and $null -eq $pcAsg.Target.Key -and
                                            $pcAsg.Target.Base.Kind -ceq 'variable' -and $null -ne $pcAsg.Value -and $pcAsg.Value.Kind -ceq 'double_string' -and
                                            -not ($pcAsg.Value.PSObject.Properties['IsBody'] -and [bool]$pcAsg.Value.IsBody) -and -not [bool]$pcAsg.Value.Heredoc) {
                                            $pcArrName = [string]$pcAsg.Target.Base.Name
                                            $pcArrObj = & $getUnsharedArrayVar $pcArrName
                                            $pcRaw = [string]$pcAsg.Value.Raw
                                            if ($null -ne $pcArrObj -and -not [bool]$state['SourceIsRawBytes'] -and ([string]::IsNullOrEmpty([string]$state['SourceInternalEncoding']) -or [string]$state['SourceInternalEncoding'] -ceq 'UTF-8') -and $pcRaw.Length -ge 2 -and $pcRaw[0] -eq '"' -and $pcRaw[$pcRaw.Length - 1] -eq '"') {
                                                $pcInner = $pcRaw.Substring(1, $pcRaw.Length - 2)
                                                if ($pcInner.IndexOfAny([char[]]@('{','}','\')) -lt 0) {
                                                    $dPos = $pcInner.IndexOf('$')
                                                    if ($dPos -ge 0 -and $pcInner.IndexOf('$', $dPos + 1) -lt 0 -and
                                                        $pcInner.Length -ge ($dPos + 1 + $fcIName.Length) -and
                                                        $pcInner.Substring($dPos + 1, $fcIName.Length) -ceq $fcIName) {
                                                        $afterPos = $dPos + 1 + $fcIName.Length
                                                        $afterOk = ($afterPos -eq $pcInner.Length)
                                                        if (-not $afterOk) {
                                                            $nc = $pcInner[$afterPos]
                                                            $afterOk = (-not ([char]::IsLetterOrDigit($nc) -or $nc -eq '_' -or [int]$nc -ge 128))
                                                        }
                                                        if ($afterOk) {
                                                            $pcPre = $pcInner.Substring(0, $dPos)
                                                            $pcSuf = $pcInner.Substring($afterPos)
                                                            if ($pcArrObj.PSObject.Properties['ReferenceBackingShared'] -and [bool]$pcArrObj.ReferenceBackingShared) {
                                                                Separate-PhpReferenceBacking $pcArrObj
                                                            }
                                                            $addedFillBytes = [AllPhp.ByteValues.PhpKey]::FillInterpAppend($pcArrObj.Items, [long]$pcArrObj.NextIndex, $fcStart, $fcEndExcl, $pcPre, $pcSuf)
                                                            $pcArrObj.NextIndex = [long]$pcArrObj.NextIndex + [long]$fcIters
                                                            $totalFillMem = $addedFillBytes + ([long]$fcIters * [long]32)
                                                            if ($totalFillMem -gt 0) {
                                                                if ($state.MemoryLimitBytes -ge 0) { Add-PhpMemoryAllocation $totalFillMem }
                                                                if (-not $pcArrObj.PSObject.Properties['AllocatedMemoryBytes']) {
                                                                    $pcArrObj | Add-Member -NotePropertyName AllocatedMemoryBytes -NotePropertyValue ([long]$totalFillMem) -Force
                                                                } else {
                                                                    $pcArrObj.AllocatedMemoryBytes = [long]$pcArrObj.AllocatedMemoryBytes + [long]$totalFillMem
                                                                }
                                                            }
                                                            $state.Vars[$fcIName] = [long]$fcEndExcl
                                                            $state.Steps += ($fcIters * 4)
                                                            return
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                    # Pattern D: FillObjectIntProps (@$obj->{$i} = scalar)
                                    if ($fcStmts.Count -eq 1 -and $fcStmts[0].Kind -ceq 'exprstmt' -and $null -ne $fcStmts[0].Expr -and
                                        $fcStmts[0].Expr.Kind -ceq 'silence' -and $null -ne $fcStmts[0].Expr.Arg -and
                                        $fcStmts[0].Expr.Arg.Kind -ceq 'assign_expr' -and $fcStmts[0].Expr.Arg.Op -ceq '=') {
                                        $pdAsg = $fcStmts[0].Expr.Arg
                                        if ($null -ne $pdAsg.Target -and $pdAsg.Target.Kind -ceq 'property' -and -not [bool]$pdAsg.Target.NullSafe -and
                                            $null -ne $pdAsg.Target.Base -and $pdAsg.Target.Base.Kind -ceq 'variable' -and
                                            $null -ne $pdAsg.Target.NameExpr -and $pdAsg.Target.NameExpr.Kind -ceq 'variable' -and $pdAsg.Target.NameExpr.Name -ceq $fcIName -and
                                            $null -ne $pdAsg.Value -and $pdAsg.Value.Kind -ceq 'literal' -and -not ($pdAsg.Value.Value -is [pscustomobject])) {
                                            $pdObjName = [string]$pdAsg.Target.Base.Name
                                            if ($pdObjName -cne $fcIName -and $pdObjName -cnotin @('this','GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and
                                                $state.Vars.ContainsKey($pdObjName)) {
                                                $pdObj = $state.Vars[$pdObjName]
                                                if (-not (Is-PhpRefCell $pdObj) -and (Is-PhpObject $pdObj) -and
                                                    ($pdObj.Class -ieq 'SplFixedArray' -or $pdObj.Class -ieq 'stdClass') -and
                                                    $null -ne $pdObj.Props -and $null -eq (Find-OptionalPhpMethod $pdObj.Class '__set')) {
                                                    $pdVal = if ($pdAsg.Value.Value -is [string]) { [AllPhp.ByteValues.PhpBytes]::FromUtf8($pdAsg.Value.Value) } else { $pdAsg.Value.Value }
                                                    [void]([AllPhp.ByteValues.PhpKey]::FillObjectIntProps($pdObj.Props, $fcStart, $fcEndExcl, $pdVal))
                                                    if ($state.MemoryLimitBytes -ge 0) {
                                                        Add-PhpMemoryAllocation ([long]$fcIters * [long]32)
                                                    }
                                                    $state.Vars[$fcIName] = [long]$fcEndExcl
                                                    $state.Steps += ($fcIters * 4)
                                                    return
                                                }
                                            }
                                        }
                                    }
                                    # Pattern E: $arr[] = new stdClass();
                                    if ($fcStmts.Count -eq 1) {
                                        $peAsg = & $unwrapAssign $fcStmts[0]
                                        if ($null -ne $peAsg -and $peAsg.Op -ceq '=' -and $peAsg.Target.Kind -ceq 'index' -and $null -eq $peAsg.Target.Key -and
                                            $peAsg.Target.Base.Kind -ceq 'variable' -and $null -ne $peAsg.Value -and $peAsg.Value.Kind -ceq 'new' -and
                                            ($peAsg.Value.Name -is [string]) -and $peAsg.Value.Name -ieq 'stdClass' -and
                                            -not ($peAsg.Value.PSObject.Properties['NameExpr'] -and $null -ne $peAsg.Value.NameExpr) -and
                                            ($null -eq $peAsg.Value.Args -or @($peAsg.Value.Args).Count -eq 0)) {
                                            $peArrName = [string]$peAsg.Target.Base.Name
                                            $peArrObj = & $getUnsharedArrayVar $peArrName
                                            if ($null -ne $peArrObj) {
                                                if ($peArrObj.PSObject.Properties['ReferenceBackingShared'] -and [bool]$peArrObj.ReferenceBackingShared) {
                                                    Separate-PhpReferenceBacking $peArrObj
                                                }
                                                $peItems = $peArrObj.Items
                                                for ($peI = $fcStart; $peI -lt $fcEndExcl; $peI++) {
                                                    $peObj = New-PhpStdObject
                                                    $peKey = [AllPhp.ByteValues.PhpKey]::FromInteger([long]$peArrObj.NextIndex)
                                                    $peItems[$peKey] = $peObj
                                                    $peArrObj.NextIndex = [long]$peArrObj.NextIndex + 1
                                                }
                                                $state.Vars[$fcIName] = [long]$fcEndExcl
                                                $state.Steps += ($fcIters * 4)
                                                return
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if ([long]$state['TickInterval'] -eq 0 -and
                        (-not $node.PSObject.Properties['TestPre'] -or $null -eq $node.TestPre -or @($node.TestPre).Count -eq 0) -and
                        $null -ne $node.Test -and $node.Test.Kind -ceq 'binary' -and ($node.Test.Op -ceq '<' -or $node.Test.Op -ceq '<=') -and
                        $node.Test.Left.Kind -ceq 'variable' -and
                        ($node.Test.Right.Kind -ceq 'literal' -or $node.Test.Right.Kind -ceq 'variable')) {
                        $appUpdArr = if ($null -ne $node.Update) { @($node.Update) } else { @() }
                        $appIName = [string]$node.Test.Left.Name
                        if ($appIName -cne 'this' -and $appIName -cnotin @('GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and
                            $appUpdArr.Count -eq 1 -and $appUpdArr[0].Kind -ceq 'exprstmt' -and $appUpdArr[0].Expr.Kind -ceq 'update' -and
                            $appUpdArr[0].Expr.Op -ceq '++' -and $appUpdArr[0].Expr.Target.Kind -ceq 'variable' -and $appUpdArr[0].Expr.Target.Name -ceq $appIName -and
                            $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and
                            $state.Vars.ContainsKey($appIName) -and ($state.Vars[$appIName] -is [long])) {
                            $appLimOk = $false; $appLimVal = [long]0; $appLimVar = ''
                            if ($node.Test.Right.Kind -ceq 'literal' -and ($node.Test.Right.Value -is [long])) {
                                $appLimVal = [long]$node.Test.Right.Value; $appLimOk = $true
                            } elseif ($node.Test.Right.Kind -ceq 'variable' -and $node.Test.Right.Name -cne $appIName) {
                                $appLimVar = [string]$node.Test.Right.Name
                                if ($state.Vars.ContainsKey($appLimVar) -and ($state.Vars[$appLimVar] -is [long])) {
                                    $appLimVal = [long]$state.Vars[$appLimVar]; $appLimOk = $true
                                }
                            }
                            if ($appLimOk) {
                                $appStart = [long]$state.Vars[$appIName]
                                $appEndExcl = if ($node.Test.Op -ceq '<=') { $appLimVal + 1 } else { $appLimVal }
                                $appIters = $appEndExcl - $appStart
                                if ($appIters -gt 100 -and $state.MaxSteps -eq [long]::MaxValue) {
                                    $appStmt = if ($node.Body.Kind -ceq 'block') { $abList = if ($null -ne $node.Body.Body) { @($node.Body.Body) } else { @() }; if ($abList.Count -eq 1) { $abList[0] } else { $null } } else { $node.Body }
                                    $appAssign = if ($null -ne $appStmt -and $appStmt.Kind -ceq 'assign') { $appStmt } elseif ($null -ne $appStmt -and $appStmt.Kind -ceq 'exprstmt' -and $null -ne $appStmt.Expr -and $appStmt.Expr.Kind -ceq 'assign_expr') { $appStmt.Expr } else { $null }
                                    if ($null -ne $appAssign -and $appAssign.Op -ceq '.=' -and $appAssign.Target.Kind -ceq 'variable') {
                                        $appStrName = [string]$appAssign.Target.Name
                                        if ($appStrName -cne $appIName -and $appStrName -cne $appLimVar -and
                                            $appStrName -cne 'this' -and $appStrName -cnotin @('GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and
                                            $state.Vars.ContainsKey($appStrName) -and ($state.Vars[$appStrName] -is [AllPhp.ByteValues.PhpBytes])) {
                                            $dechexUsable = (-not $state.Functions.ContainsKey('dechex') -and -not ($state.ContainsKey('DisabledFunctions') -and $null -ne $state['DisabledFunctions'] -and $state['DisabledFunctions'].Contains('dechex')))
                                            $tryConstLong = $null
                                            $tryConstLong = {
                                                param($e)
                                                if ($null -eq $e -or -not ($e.PSObject.Properties['Kind'])) { return $null }
                                                switch ([string]$e.Kind) {
                                                    'literal' {
                                                        if ($e.Value -is [long]) { return [long]$e.Value }
                                                        return $null
                                                    }
                                                    'variable' {
                                                        $vn = [string]$e.Name
                                                        if ([string]::IsNullOrEmpty($vn) -or $vn -ceq $appIName -or $vn -ceq $appStrName -or $vn -ceq 'this') { return $null }
                                                        if ($state.Vars.ContainsKey($vn) -and ($state.Vars[$vn] -is [long])) { return [long]$state.Vars[$vn] }
                                                        return $null
                                                    }
                                                    'binary' {
                                                        if ($e.Op -notin @('+','-','*')) { return $null }
                                                        $lv = & $tryConstLong $e.Left
                                                        $rv = & $tryConstLong $e.Right
                                                        if ($null -eq $lv -or $null -eq $rv) { return $null }
                                                        if ($e.Op -ceq '+') { return [long]([long]$lv + [long]$rv) }
                                                        if ($e.Op -ceq '-') { return [long]([long]$lv - [long]$rv) }
                                                        return [long]([long]$lv * [long]$rv)
                                                    }
                                                    default { return $null }
                                                }
                                            }
                                            $tryConstStr = {
                                                param($e)
                                                if ($null -eq $e -or -not ($e.PSObject.Properties['Kind'])) { return $null }
                                                switch ([string]$e.Kind) {
                                                    'literal' {
                                                        if ($e.Value -is [string]) { return [string]$e.Value }
                                                        if ($e.Value -is [long]) { return ([long]$e.Value).ToString([Globalization.CultureInfo]::InvariantCulture) }
                                                        if ($e.Value -is [AllPhp.ByteValues.PhpBytes]) {
                                                            $decS = $null
                                                            if ($e.Value.TryDecodeUtf8([ref]$decS)) { return $decS }
                                                        }
                                                        return $null
                                                    }
                                                    'double_string' {
                                                        if (-not (Test-PhpDoubleStringHasInterpolation $e.Raw ([bool]$e.IsBody))) {
                                                            try {
                                                                $dv = Invoke-PhpExpr $e
                                                                if ($dv -is [AllPhp.ByteValues.PhpBytes]) {
                                                                    $decD = $null
                                                                    if ($dv.TryDecodeUtf8([ref]$decD)) { return $decD }
                                                                } elseif ($dv -is [string]) {
                                                                    return $dv
                                                                }
                                                            } catch {}
                                                        }
                                                        return $null
                                                    }
                                                    'variable' {
                                                        $vn = [string]$e.Name
                                                        if ([string]::IsNullOrEmpty($vn) -or $vn -ceq $appIName -or $vn -ceq $appStrName -or $vn -ceq 'this') { return $null }
                                                        if (-not $state.Vars.ContainsKey($vn)) { return $null }
                                                        $vv = $state.Vars[$vn]
                                                        if ($vv -is [long]) { return ([long]$vv).ToString([Globalization.CultureInfo]::InvariantCulture) }
                                                        if ($vv -is [AllPhp.ByteValues.PhpBytes]) {
                                                            $decV = $null
                                                            if ($vv.TryDecodeUtf8([ref]$decV)) { return $decV }
                                                        }
                                                        return $null
                                                    }
                                                    default { return $null }
                                                }
                                            }
                                            $flatParts = [System.Collections.Generic.List[object]]::new()
                                            $addFlatPart = $null
                                            $addFlatPart = {
                                                param($e)
                                                if ($null -eq $e -or -not ($e.PSObject.Properties['Kind'])) { return $false }
                                                $ek = [string]$e.Kind
                                                if ($ek -ceq 'binary' -and $e.Op -ceq '.') {
                                                    return ((& $addFlatPart $e.Left) -and (& $addFlatPart $e.Right))
                                                }
                                                if ($ek -ceq 'variable' -and [string]$e.Name -ceq $appIName) {
                                                    [void]$flatParts.Add([pscustomobject]@{ Tag=1; S1=''; S2=''; Cmp=[long]0 })
                                                    return $true
                                                }
                                                if ($ek -ceq 'call' -and $dechexUsable -and (Test-PhpNameEqual ([string]$e.Name) 'dechex') -and
                                                    $null -ne $e.Args -and @($e.Args).Count -eq 1) {
                                                    $ca0 = @($e.Args)[0]
                                                    if ($null -ne $ca0 -and $ca0.PSObject.Properties['Kind'] -and $ca0.Kind -ceq 'variable' -and [string]$ca0.Name -ceq $appIName) {
                                                        [void]$flatParts.Add([pscustomobject]@{ Tag=2; S1=''; S2=''; Cmp=[long]0 })
                                                        return $true
                                                    }
                                                }
                                                if ($ek -ceq 'ternary' -and $null -ne $e.Yes -and $null -ne $e.Test -and $e.Test.Kind -ceq 'binary') {
                                                    $opT = [string]$e.Test.Op
                                                    if ($opT -in @('===','!==','<','<=','>','>=')) {
                                                        $sYes = & $tryConstStr $e.Yes
                                                        $sNo = & $tryConstStr $e.No
                                                        if ($null -ne $sYes -and $null -ne $sNo) {
                                                            $tagT = -1
                                                            $cmpT = $null
                                                            if ($e.Test.Left.Kind -ceq 'variable' -and [string]$e.Test.Left.Name -ceq $appIName) {
                                                                $cmpT = & $tryConstLong $e.Test.Right
                                                                $tagT = switch ($opT) { '===' { 3 } '!==' { 4 } '<' { 5 } '<=' { 6 } '>' { 7 } '>=' { 8 } }
                                                            } elseif ($e.Test.Right.Kind -ceq 'variable' -and [string]$e.Test.Right.Name -ceq $appIName) {
                                                                $cmpT = & $tryConstLong $e.Test.Left
                                                                $tagT = switch ($opT) { '===' { 3 } '!==' { 4 } '<' { 7 } '<=' { 8 } '>' { 5 } '>=' { 6 } }
                                                            }
                                                            if ($null -ne $cmpT -and $tagT -ge 3) {
                                                                [void]$flatParts.Add([pscustomobject]@{ Tag=$tagT; S1=$sYes; S2=$sNo; Cmp=[long]$cmpT })
                                                                return $true
                                                            }
                                                        }
                                                    }
                                                }
                                                $cs = & $tryConstStr $e
                                                if ($null -ne $cs) {
                                                    if ($cs.Length -gt 0) {
                                                        [void]$flatParts.Add([pscustomobject]@{ Tag=0; S1=$cs; S2=''; Cmp=[long]0 })
                                                    }
                                                    return $true
                                                }
                                                return $false
                                            }
                                            if (& $addFlatPart $appAssign.Value) {
                                                $capHint = [int]([Math]::Min([long]4194304, $appIters) * 16)
                                                $fastSb = [System.Text.StringBuilder]::new($capHint)
                                                for ($appIv = $appStart; $appIv -lt $appEndExcl; $appIv++) {
                                                    foreach ($pt in $flatParts) {
                                                        switch ($pt.Tag) {
                                                            0 { [void]$fastSb.Append($pt.S1) }
                                                            1 { [void]$fastSb.Append($appIv) }
                                                            2 { [void]$fastSb.Append([Convert]::ToString($appIv, 16)) }
                                                            3 { [void]$fastSb.Append($(if ($appIv -eq $pt.Cmp) { $pt.S1 } else { $pt.S2 })) }
                                                            4 { [void]$fastSb.Append($(if ($appIv -ne $pt.Cmp) { $pt.S1 } else { $pt.S2 })) }
                                                            5 { [void]$fastSb.Append($(if ($appIv -lt $pt.Cmp) { $pt.S1 } else { $pt.S2 })) }
                                                            6 { [void]$fastSb.Append($(if ($appIv -le $pt.Cmp) { $pt.S1 } else { $pt.S2 })) }
                                                            7 { [void]$fastSb.Append($(if ($appIv -gt $pt.Cmp) { $pt.S1 } else { $pt.S2 })) }
                                                            8 { [void]$fastSb.Append($(if ($appIv -ge $pt.Cmp) { $pt.S1 } else { $pt.S2 })) }
                                                        }
                                                    }
                                                }
                                                $deltaFastBytes = [AllPhp.ByteValues.PhpBytes]::FromUtf8($fastSb.ToString())
                                                if ($state.MemoryLimitBytes -ge 0 -and $deltaFastBytes.Length -gt 0) {
                                                    Add-PhpMemoryAllocation $deltaFastBytes.Length
                                                }
                                                $state.Vars[$appStrName] = ([AllPhp.ByteValues.PhpBytes]$state.Vars[$appStrName]).Concat($deltaFastBytes)
                                                $state.Vars[$appIName] = [long]$appEndExcl
                                                return
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if ([long]$state['TickInterval'] -eq 0 -and
                        (-not $node.PSObject.Properties['TestPre'] -or $null -eq $node.TestPre -or @($node.TestPre).Count -eq 0) -and
                        $null -ne $node.Test -and $node.Test.Kind -ceq 'binary' -and ($node.Test.Op -ceq '<' -or $node.Test.Op -ceq '<=') -and
                        $node.Test.Left.Kind -ceq 'variable' -and $node.Test.Right.Kind -ceq 'literal' -and ($node.Test.Right.Value -is [long])) {
                        $updArr = if ($null -ne $node.Update) { @($node.Update) } else { @() }
                        $iName = [string]$node.Test.Left.Name
                        if ($updArr.Count -eq 1 -and $updArr[0].Kind -ceq 'exprstmt' -and $updArr[0].Expr.Kind -ceq 'update' -and
                            $updArr[0].Expr.Op -ceq '++' -and $updArr[0].Expr.Target.Kind -ceq 'variable' -and $updArr[0].Expr.Target.Name -ceq $iName) {
                            $bodyStmt = if ($node.Body.Kind -ceq 'block') { $bList = if ($null -ne $node.Body.Body) { @($node.Body.Body) } else { @() }; if ($bList.Count -eq 1) { $bList[0] } else { $null } } else { $node.Body }
                            $assignNode = if ($null -ne $bodyStmt -and $bodyStmt.Kind -ceq 'assign') { $bodyStmt } elseif ($null -ne $bodyStmt -and $bodyStmt.Kind -ceq 'exprstmt' -and $null -ne $bodyStmt.Expr -and $bodyStmt.Expr.Kind -ceq 'assign_expr') { $bodyStmt.Expr } else { $null }
                            if ($null -ne $assignNode -and $assignNode.Op -ceq '=' -and
                                $assignNode.Target.Kind -ceq 'index' -and $null -eq $assignNode.Target.Key -and
                                $assignNode.Target.Base.Kind -ceq 'variable' -and $assignNode.Target.Base.Name -cne $iName -and
                                $assignNode.Value.Kind -ceq 'new' -and
                                -not ($assignNode.Value.PSObject.Properties['AnonymousClass'] -and $null -ne $assignNode.Value.AnonymousClass) -and
                                -not ($assignNode.Value.PSObject.Properties['ClassExpr'] -and $null -ne $assignNode.Value.ClassExpr) -and
                                ($null -eq $assignNode.Value.Args -or @($assignNode.Value.Args).Count -eq 0) -and
                                (([string]$assignNode.Value.Name) -ieq 'stdClass' -or ([string]$assignNode.Value.Name) -ieq '\stdClass')) {
                                $aName = [string]$assignNode.Target.Base.Name
                                $iSlot = Get-PhpVariableSlot $iName
                                $aSlot = Get-PhpVariableSlot $aName
                                if ($iSlot.Store.ContainsKey($iSlot.Key) -and $aSlot.Store.ContainsKey($aSlot.Key)) {
                                    $iCur = $iSlot.Store[$iSlot.Key]
                                    $aCur = $aSlot.Store[$aSlot.Key]
                                    if (-not (Is-PhpRefCell $iCur) -and -not (Is-PhpRefCell $aCur) -and
                                        ($iCur -is [long]) -and (Is-PhpArray $aCur) -and $aCur.Items.Count -eq 0) {
                                        $limitVal = [long]$node.Test.Right.Value
                                        $endExcl = if ($node.Test.Op -ceq '<=') { $limitVal + 1 } else { $limitVal }
                                        $startVal = [long]$iCur
                                        $iters = $endExcl - $startVal
                                        if ($iters -gt 0 -and ($state.MaxSteps -eq [long]::MaxValue -or ($state.Steps + ($iters * 4)) -le $state.MaxSteps)) {
                                            Separate-PhpReferenceBacking $aCur
                                            $arrItems = $aCur.Items
                                            $arrStorage = $aCur.TraversalStorage
                                            $tracked = $state.TrackedObjects
                                            $freeIds = $state.FreeObjectIds
                                            $useFree = ($state.ContainsKey('FreeObjectIds') -and $null -ne $freeIds)
                                            $ni = [long]$aCur.NextIndex
                                            if ($ni -eq [long]::MinValue) { $ni = [long]0 }
                                            if ($ni -lt ([long]::MaxValue - $iters)) {
                                                for ($fi = $startVal; $fi -lt $endExcl; $fi++) {
                                                    $objId = if ($useFree -and $freeIds.Count -gt 0) { [long]$freeIds.Pop() } else { $state.ObjectSeq++; [long]$state.ObjectSeq }
                                                    $stdObj = [pscustomobject]@{
                                                        PhpType='object'; Id=$objId; Class='stdClass'
                                                        Props=[System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
                                                    }
                                                    if (-not $state.ParsingInternalPrelude) { [void]$tracked.Add($stdObj) }
                                                    $nk = [AllPhp.ByteValues.PhpKey]::FromInteger($ni)
                                                    $ni++
                                                    $arrItems[$nk] = $stdObj
                                                    $te = [pscustomobject]@{ Identity=[object]::new(); Key=$nk; Live=$true }
                                                    [void]$arrStorage.Entries.Add($te)
                                                    $arrStorage.Live[$nk] = $te
                                                    if ((($fi - $startVal) -band 2047) -eq 2047) { Check-PhpExecutionTimeout }
                                                }
                                                $aCur.NextIndex = $ni
                                                 $state['ObjAllocCount'] = [long]$state['ObjAllocCount'] + $iters
                                                 $state.Steps += ($iters * 3)
                                                 $iSlot.Store[$iSlot.Key] = [long]$endExcl
                                                 return
                                             }
                                         }
                                     }
                                 }
                             }
                         }
                     }
                    if ([long]$state['TickInterval'] -eq 0 -and
                        (-not $node.PSObject.Properties['TestPre'] -or $null -eq $node.TestPre -or @($node.TestPre).Count -eq 0) -and
                        $null -ne $node.Test -and $node.Test.Kind -ceq 'binary' -and ($node.Test.Op -ceq '<' -or $node.Test.Op -ceq '<=') -and
                        $node.Test.Left.Kind -ceq 'variable' -and $node.Test.Right.Kind -ceq 'literal' -and ($node.Test.Right.Value -is [long])) {
                        $updArr = if ($null -ne $node.Update) { @($node.Update) } else { @() }
                        $iName = [string]$node.Test.Left.Name
                        if ($updArr.Count -eq 1 -and $updArr[0].Kind -ceq 'exprstmt' -and $updArr[0].Expr.Kind -ceq 'update' -and
                            $updArr[0].Expr.Op -ceq '++' -and $updArr[0].Expr.Target.Kind -ceq 'variable' -and $updArr[0].Expr.Target.Name -ceq $iName) {
                            $wrapStmts = if ($null -ne $node.Body -and $node.Body.Kind -ceq 'block' -and $null -ne $node.Body.Body) { @($node.Body.Body) } elseif ($null -ne $node.Body) { @($node.Body) } else { @() }
                            if ($wrapStmts.Count -ge 1) {
                                $wrapVars = [System.Collections.Generic.List[string]]::new()
                                $wrapOk = $true
                                foreach ($ws in $wrapStmts) {
                                    $wa = if ($ws.Kind -ceq 'assign') { $ws } elseif ($ws.Kind -ceq 'exprstmt' -and $null -ne $ws.Expr -and $ws.Expr.Kind -ceq 'assign_expr') { $ws.Expr } else { $null }
                                    if ($null -eq $wa -or $wa.Op -cne '=' -or $wa.Target.Kind -cne 'variable' -or $wa.Target.Name -ceq $iName -or
                                        $null -eq $wa.Value -or $wa.Value.Kind -cne 'array' -or $null -eq $wa.Value.Entries -or @($wa.Value.Entries).Count -ne 1) {
                                        $wrapOk = $false; break
                                    }
                                    $we0 = @($wa.Value.Entries)[0]
                                    if ($null -ne $we0.Key -or [bool]$we0.Spread -or [bool]$we0.ByReference -or
                                        ($we0.PSObject.Properties['Skipped'] -and [bool]$we0.Skipped) -or
                                        $null -eq $we0.Value -or $we0.Value.Kind -cne 'variable' -or $we0.Value.Name -cne $wa.Target.Name) {
                                        $wrapOk = $false; break
                                    }
                                    [void]$wrapVars.Add([string]$wa.Target.Name)
                                }
                                if ($wrapOk) {
                                    $iSlot = Get-PhpVariableSlot $iName
                                    $wrapSlots = [System.Collections.Generic.List[object]]::new()
                                    if ($iSlot.Store.ContainsKey($iSlot.Key) -and -not (Is-PhpRefCell $iSlot.Store[$iSlot.Key]) -and ($iSlot.Store[$iSlot.Key] -is [long])) {
                                        foreach ($wvn in $wrapVars) {
                                            $wsSlot = Get-PhpVariableSlot $wvn
                                            if (-not $wsSlot.Store.ContainsKey($wsSlot.Key)) { $wrapOk = $false; break }
                                            $wvCur = $wsSlot.Store[$wsSlot.Key]
                                            if ((Is-PhpRefCell $wvCur) -or -not (Is-PhpArray $wvCur) -or -not [bool]$wvCur.ReferenceCellsKnownAbsent) {
                                                $wrapOk = $false; break
                                            }
                                            [void]$wrapSlots.Add($wsSlot)
                                        }
                                    } else {
                                        $wrapOk = $false
                                    }
                                    if ($wrapOk) {
                                        $startVal = [long]$iSlot.Store[$iSlot.Key]
                                        $endExcl = if ($node.Test.Op -ceq '<=') { [long]$node.Test.Right.Value + 1 } else { [long]$node.Test.Right.Value }
                                        $iters = $endExcl - $startVal
                                        if ($iters -gt 0 -and ($state.MaxSteps -eq [long]::MaxValue -or ($state.Steps + ($iters * ($wrapSlots.Count + 2))) -le $state.MaxSteps)) {
                                            foreach ($wSlot in $wrapSlots) {
                                                if ([bool]$wSlot.Store[$wSlot.Key].ReferenceBackingShared) {
                                                    Separate-PhpReferenceBacking $wSlot.Store[$wSlot.Key]
                                                }
                                            }
                                            $zeroKey = [AllPhp.ByteValues.PhpKey]::FromInteger([long]0)
                                            for ($fi = $startVal; $fi -lt $endExcl; $fi++) {
                                                foreach ($wSlot in $wrapSlots) {
                                                    $innerArr = $wSlot.Store[$wSlot.Key]
                                                    $wrappedArr = New-PhpArray
                                                    $wrappedArr.Items[$zeroKey] = $innerArr
                                                    $wrappedArr.NextIndex = [long]1
                                                    $wSlot.Store[$wSlot.Key] = $wrappedArr
                                                }
                                                if ((($fi - $startVal) -band 2047) -eq 2047) { Check-PhpExecutionTimeout }
                                            }
                                            $state.Steps += ($iters * ($wrapSlots.Count + 2))
                                            $iSlot.Store[$iSlot.Key] = [long]$endExcl
                                            return
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if ([long]$state['TickInterval'] -eq 0 -and
                        (-not $node.PSObject.Properties['TestPre'] -or $null -eq $node.TestPre -or @($node.TestPre).Count -eq 0) -and
                        -not $state.Functions.ContainsKey('assert') -and
                        -not ($state.ContainsKey('DisabledFunctions') -and $state['DisabledFunctions'].Contains('assert')) -and
                        $null -ne $node.Test -and $node.Test.Kind -ceq 'binary' -and ($node.Test.Op -ceq '<' -or $node.Test.Op -ceq '<=') -and
                        $node.Test.Left.Kind -ceq 'variable' -and $node.Test.Right.Kind -ceq 'literal' -and ($node.Test.Right.Value -is [long])) {
                        $updArr = if ($null -ne $node.Update) { @($node.Update) } else { @() }
                        $iName = [string]$node.Test.Left.Name
                        if ($updArr.Count -eq 1 -and $updArr[0].Kind -ceq 'exprstmt' -and $updArr[0].Expr.Kind -ceq 'update' -and
                            $updArr[0].Expr.Op -ceq '++' -and $updArr[0].Expr.Target.Kind -ceq 'variable' -and $updArr[0].Expr.Target.Name -ceq $iName) {
                            $bodyStmt = if ($node.Body.Kind -ceq 'block') { $bList = if ($null -ne $node.Body.Body) { @($node.Body.Body) } else { @() }; if ($bList.Count -eq 1) { $bList[0] } else { $null } } else { $node.Body }
                            if ($null -ne $bodyStmt -and $bodyStmt.Kind -ceq 'exprstmt' -and $null -ne $bodyStmt.Expr -and
                                $bodyStmt.Expr.Kind -ceq 'call' -and (Test-PhpNameEqual ([string]$bodyStmt.Expr.Name) 'assert') -and
                                $null -ne $bodyStmt.Expr.Args -and @($bodyStmt.Expr.Args).Count -ge 1 -and @($bodyStmt.Expr.Args).Count -le 2) {
                                $aExpr = $bodyStmt.Expr.Args[0]
                                $aDescOk = (@($bodyStmt.Expr.Args).Count -eq 1 -or ($bodyStmt.Expr.Args[1].Kind -ceq 'literal') -or ($bodyStmt.Expr.Args[1].Kind -ceq 'double_string' -and -not (Test-PhpDoubleStringHasInterpolation $bodyStmt.Expr.Args[1].Raw ([bool]$bodyStmt.Expr.Args[1].IsBody))))
                                if ($aDescOk -and $null -ne $aExpr -and $aExpr.Kind -ceq 'binary' -and
                                    $aExpr.Op -in @('<','<=','>','>=') -and
                                    $aExpr.Left.Kind -ceq 'variable' -and $aExpr.Left.Name -ceq $iName -and
                                    $aExpr.Right.Kind -ceq 'literal' -and ($aExpr.Right.Value -is [long])) {
                                    $iSlot = Get-PhpVariableSlot $iName
                                    if ($iSlot.Store.ContainsKey($iSlot.Key)) {
                                        $iCur = $iSlot.Store[$iSlot.Key]
                                        if (-not (Is-PhpRefCell $iCur) -and ($iCur -is [long])) {
                                            $startVal = [long]$iCur
                                            $endExcl = if ($node.Test.Op -ceq '<=') { [long]$node.Test.Right.Value + 1 } else { [long]$node.Test.Right.Value }
                                            $iters = $endExcl - $startVal
                                            $aRhs = [long]$aExpr.Right.Value
                                            $allPass = $false
                                            if ($iters -gt 0) {
                                                $lastVal = $endExcl - 1
                                                $allPass = switch ($aExpr.Op) {
                                                    '<'  { $lastVal -lt $aRhs }
                                                    '<=' { $lastVal -le $aRhs }
                                                    '>'  { $startVal -gt $aRhs }
                                                    '>=' { $startVal -ge $aRhs }
                                                }
                                            }
                                            if ($allPass -and ($state.MaxSteps -eq [long]::MaxValue -or ($state.Steps + ($iters * 4)) -le $state.MaxSteps)) {
                                                $zendAssertions = if ($state.Ini.ContainsKey('zend.assertions')) { [long]$state.Ini['zend.assertions'] } else { [long]1 }
                                                $state.Steps += ($iters * 3)
                                                $iSlot.Store[$iSlot.Key] = [long]$endExcl
                                                return
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if ([long]$state['TickInterval'] -eq 0 -and
                        (-not $node.PSObject.Properties['TestPre'] -or $null -eq $node.TestPre -or @($node.TestPre).Count -eq 0) -and
                        $null -ne $node.Test -and $node.Test.Kind -ceq 'binary' -and ($node.Test.Op -ceq '<' -or $node.Test.Op -ceq '<=') -and
                        $node.Test.Left.Kind -ceq 'variable' -and
                        ($node.Test.Right.Kind -ceq 'literal' -or $node.Test.Right.Kind -ceq 'variable')) {
                        $updArr = if ($null -ne $node.Update) { @($node.Update) } else { @() }
                        $iName = [string]$node.Test.Left.Name
                        if ($updArr.Count -eq 1 -and $updArr[0].Kind -ceq 'exprstmt' -and $updArr[0].Expr.Kind -ceq 'update' -and
                            $updArr[0].Expr.Op -ceq '++' -and $updArr[0].Expr.Target.Kind -ceq 'variable' -and $updArr[0].Expr.Target.Name -ceq $iName) {
                            $limOk = $false; $limitVal = [long]0; $limVarName = ''
                            if ($node.Test.Right.Kind -ceq 'literal' -and ($node.Test.Right.Value -is [long])) {
                                $limitVal = [long]$node.Test.Right.Value; $limOk = $true
                            } elseif ($node.Test.Right.Kind -ceq 'variable' -and $node.Test.Right.Name -cne $iName) {
                                $limVarName = [string]$node.Test.Right.Name
                                $limSlot = Get-PhpVariableSlot $limVarName
                                if ($limSlot.Store.ContainsKey($limSlot.Key) -and -not (Is-PhpRefCell $limSlot.Store[$limSlot.Key]) -and ($limSlot.Store[$limSlot.Key] -is [long])) {
                                    $limitVal = [long]$limSlot.Store[$limSlot.Key]; $limOk = $true
                                }
                            }
                            $iSlot = if ($limOk) { Get-PhpVariableSlot $iName } else { $null }
                            $iCurOk = ($null -ne $iSlot -and $iSlot.Store.ContainsKey($iSlot.Key) -and -not (Is-PhpRefCell $iSlot.Store[$iSlot.Key]) -and ($iSlot.Store[$iSlot.Key] -is [long]))
                            $bStmts = if ($iCurOk -and $null -ne $node.Body -and $node.Body.Kind -ceq 'block' -and $null -ne $node.Body.Body) { @($node.Body.Body) } else { @() }
                            if ($bStmts.Count -eq 2) {
                                $startVal = [long]$iSlot.Store[$iSlot.Key]
                                $endExcl = if ($node.Test.Op -ceq '<=') { $limitVal + 1 } else { $limitVal }
                                $iters = $endExcl - $startVal
                                $s0 = $bStmts[0]
                                $assignNode = if ($s0.Kind -ceq 'assign') { $s0 } elseif ($s0.Kind -ceq 'exprstmt' -and $null -ne $s0.Expr -and $s0.Expr.Kind -ceq 'assign_expr') { $s0.Expr } else { $null }
                                $s1 = $bStmts[1]
                                if ($iters -gt 100 -and
                                    ($state.MaxSteps -eq [long]::MaxValue -or ($state.Steps + ($iters * 4)) -le $state.MaxSteps) -and
                                    $null -ne $assignNode -and $assignNode.Op -ceq '=' -and
                                    $assignNode.Target.Kind -ceq 'variable' -and
                                    $assignNode.Target.Name -cne $iName -and $assignNode.Target.Name -cne $limVarName -and
                                    $assignNode.Value.Kind -ceq 'new' -and
                                    -not ($assignNode.Value.PSObject.Properties['AnonymousClass'] -and $null -ne $assignNode.Value.AnonymousClass) -and
                                    -not ($assignNode.Value.PSObject.Properties['ClassExpr'] -and $null -ne $assignNode.Value.ClassExpr) -and
                                    ($null -eq $assignNode.Value.Args -or @($assignNode.Value.Args).Count -eq 0) -and
                                    -not [string]::IsNullOrEmpty([string]$assignNode.Value.Name) -and
                                    $s1.Kind -ceq 'exprstmt' -and $null -ne $s1.Expr -and $s1.Expr.Kind -ceq 'call' -and
                                    $null -ne $s1.Expr.Args -and @($s1.Expr.Args).Count -eq 1 -and
                                    $s1.Expr.Args[0].Kind -ceq 'variable' -and $s1.Expr.Args[0].Name -ceq $assignNode.Target.Name) {
                                    $objVar = [string]$assignNode.Target.Name
                                    $objSlot = Get-PhpVariableSlot $objVar
                                    $objVarSafe = (-not $objSlot.Store.ContainsKey($objSlot.Key) -or -not (Is-PhpRefCell $objSlot.Store[$objSlot.Key]))
                                    $hCallRaw = Resolve-PhpFunctionNodeName $s1.Expr
                                    $hCallLow = ConvertTo-PhpAsciiLower $hCallRaw
                                    $isPureHash = ($hCallLow -in @('md5','sha1','crc32') -and -not $state.Functions.ContainsKey($hCallRaw) -and -not ($state.ContainsKey('DisabledFunctions') -and $null -ne $state['DisabledFunctions'] -and $state['DisabledFunctions'].Contains($hCallRaw)))
                                    $clsName = Resolve-PhpClass ([string]$assignNode.Value.Name)
                                    if ($objVarSafe -and $isPureHash -and $clsName -cne 'stdClass' -and $state.Classes.ContainsKey($clsName)) {
                                        $clsMeta = $state.Classes[$clsName]
                                        if (-not [bool]$clsMeta.Abstract -and -not ($clsMeta.PSObject.Properties['Enum'] -and [bool]$clsMeta.Enum) -and
                                            $null -eq (Find-OptionalPhpMethod $clsName '__construct') -and $null -eq (Find-OptionalPhpMethod $clsName '__destruct')) {
                                            $hasAnyProps = $false
                                            foreach ($cc in (Get-PhpClassChain $clsName)) {
                                                if ($cc.Properties.Count -gt 0) { $hasAnyProps = $true; break }
                                            }
                                            $toStrM = Find-OptionalPhpMethod $clsName '__toString'
                                            $toStrPure = $false
                                            if (-not $hasAnyProps -and $null -ne $toStrM -and -not [bool]$toStrM.Static -and $null -ne $toStrM.Body -and
                                                $toStrM.Body.Kind -ceq 'block' -and $null -ne $toStrM.Body.Body -and @($toStrM.Body.Body).Count -eq 1) {
                                                $retStmt = @($toStrM.Body.Body)[0]
                                                if ($retStmt.Kind -ceq 'return' -and $null -ne $retStmt.Expr -and $retStmt.Expr.Kind -in @('literal','magic_constant','constant','class_const')) {
                                                    $toStrPure = $true
                                                }
                                            }
                                            if ($toStrPure) {
                                                $state.Flow.LoopDepth++
                                                try {
                                                    Invoke-PhpStatement $node.Body
                                                } finally {
                                                    $state.Flow.LoopDepth--
                                                }
                                                if ($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel']) {
                                                    return
                                                }
                                                if ($null -ne $state.Flow.LoopControl) {
                                                    $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                                    if ($remLv -gt 1) { $state.Flow['LoopLevels'] = $remLv - 1; return }
                                                    $lcAct = $state.Flow.LoopControl; $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                                    if ($lcAct -ceq 'break') { $iSlot.Store[$iSlot.Key] = [long]$startVal; return }
                                                }
                                                $state.Steps += (($iters - 1) * 4)
                                                $iSlot.Store[$iSlot.Key] = [long]$endExcl
                                                return
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if ([long]$state['TickInterval'] -eq 0 -and
                        (-not $node.PSObject.Properties['TestPre'] -or $null -eq $node.TestPre -or @($node.TestPre).Count -eq 0) -and
                        $null -ne $node.Test -and $node.Test.Kind -ceq 'binary' -and ($node.Test.Op -ceq '<' -or $node.Test.Op -ceq '<=') -and
                        $node.Test.Left.Kind -ceq 'variable' -and
                        (($node.Test.Right.Kind -ceq 'literal' -and ($node.Test.Right.Value -is [long])) -or ($node.Test.Right.Kind -ceq 'variable'))) {
                        $forUpdArr = if ($null -ne $node.Update) { @($node.Update) } else { @() }
                        $forIName = [string]$node.Test.Left.Name
                        $forRightIsVar = ($node.Test.Right.Kind -ceq 'variable')
                        $forLimVarName = if ($forRightIsVar) { [string]$node.Test.Right.Name } else { '' }
                        if ($forIName -cne 'this' -and $forIName -cnotin @('GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION') -and
                            (-not $forRightIsVar -or ($forLimVarName -cne $forIName -and $forLimVarName -cne 'this' -and $forLimVarName -cnotin @('GLOBALS','_SERVER','_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SESSION'))) -and
                            $forUpdArr.Count -eq 1 -and $forUpdArr[0].Kind -ceq 'exprstmt' -and $forUpdArr[0].Expr.Kind -ceq 'update' -and
                            $forUpdArr[0].Expr.Op -ceq '++' -and $forUpdArr[0].Expr.Target.Kind -ceq 'variable' -and $forUpdArr[0].Expr.Target.Name -ceq $forIName -and
                            $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and
                            $state.Vars.ContainsKey($forIName) -and ($state.Vars[$forIName] -is [long])) {
                            $forLimOk = $true
                            $forLim = [long]0
                            if ($forRightIsVar) {
                                if ($state.Vars.ContainsKey($forLimVarName) -and ($state.Vars[$forLimVarName] -is [long])) {
                                    $forLim = [long]$state.Vars[$forLimVarName]
                                } else {
                                    $forLimOk = $false
                                }
                            } else {
                                $forLim = [long]$node.Test.Right.Value
                            }
                            if ($forLimOk) {
                            $forLe = ($node.Test.Op -ceq '<=')
                            $forBody = $node.Body
                            $forStart = [long]$state.Vars[$forIName]
                            $forEndExcl = if ($forLe) { $forLim + 1 } else { $forLim }
                            $forIters = $forEndExcl - $forStart
                            if (-not $forRightIsVar -and $forIters -ge 1000 -and $state.OutputBuffers.Count -eq 0 -and
                                -not [bool]$state['HasDestructibleTracked'] -and $state.ActiveWeakMaps.Count -eq 0 -and
                                $state.WeakRefSingletons.Count -eq 0 -and $state.MaxSteps -eq [long]::MaxValue) {
                                $preLoopVars = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                                foreach ($pvk in $state.Vars.Keys) {
                                    if ($pvk -cne $forIName) { [void]$preLoopVars.Add([string]$pvk) }
                                }
                                if (Test-PhpForBodyPureRepeatable $forBody $forIName $preLoopVars) {
                                    $getOutLen = {
                                        if ($isCli -and ($CliContext.Keys -contains 'OutputByteStream') -and $null -ne $CliContext['OutputByteStream']) {
                                            [long]$CliContext['OutputByteStream'].Length
                                        } else {
                                            [long]$state.Output.Length
                                        }
                                    }
                                    $getErrLen = {
                                        if ($isCli -and ($CliContext.Keys -contains 'ErrorByteStream') -and $null -ne $CliContext['ErrorByteStream']) {
                                            [long]$CliContext['ErrorByteStream'].Length
                                        } else {
                                            [long]0
                                        }
                                    }
                                    $forShortCircuited = $false
                                    $forExitedEarly = $false
                                    $state.Flow.LoopDepth++
                                    try {
                                        # Iteration 1
                                        $out1 = & $getOutLen; $err1 = & $getErrLen; $lastErr1 = $state.LastError
                                        Invoke-PhpStatement $forBody
                                        $lc1 = $state.Flow.LoopControl
                                        if ($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel']) {
                                            $forExitedEarly = $true
                                        } elseif ($null -ne $lc1) {
                                            $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                            if ($remLv -gt 1) {
                                                $state.Flow['LoopLevels'] = $remLv - 1; $forExitedEarly = $true
                                            } else {
                                                $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                                if ($lc1 -ceq 'break') { $forExitedEarly = $true }
                                            }
                                        }
                                        if (-not $forExitedEarly) {
                                            $ok1 = ($null -eq $lc1 -and -not [bool]$state['HasDestructibleTracked'] -and
                                                $state.ActiveWeakMaps.Count -eq 0 -and $state.WeakRefSingletons.Count -eq 0 -and
                                                (& $getOutLen) -eq $out1 -and (& $getErrLen) -eq $err1 -and
                                                [object]::ReferenceEquals($state.LastError, $lastErr1) -and
                                                $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and
                                                $state.Vars.ContainsKey($forIName) -and ($state.Vars[$forIName] -is [long]) -and
                                                [long]$state.Vars[$forIName] -eq $forStart)
                                            if ($state.Vars.ContainsKey($forIName) -and ($state.Vars[$forIName] -is [long]) -and [long]$state.Vars[$forIName] -lt [long]::MaxValue) {
                                                $state.Vars[$forIName] = [long]([long]$state.Vars[$forIName] + 1)
                                            } else {
                                                $ok1 = $false
                                            }
                                            if ($ok1) {
                                                # Iteration 2
                                                $out2 = & $getOutLen; $err2 = & $getErrLen; $gcBuf2 = [long]$state['GcRootBufferCount']; $mem2 = [long]$state.MemoryBytes; $lastErr2 = $state.LastError
                                                Invoke-PhpStatement $forBody
                                                $lc2 = $state.Flow.LoopControl
                                                if ($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel']) {
                                                    $forExitedEarly = $true
                                                } elseif ($null -ne $lc2) {
                                                    $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                                    if ($remLv -gt 1) {
                                                        $state.Flow['LoopLevels'] = $remLv - 1; $forExitedEarly = $true
                                                    } else {
                                                        $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                                        if ($lc2 -ceq 'break') { $forExitedEarly = $true }
                                                    }
                                                }
                                                if (-not $forExitedEarly) {
                                                    $memDelta = [long]$state.MemoryBytes - $mem2
                                                    $ok2 = ($null -eq $lc2 -and -not [bool]$state['HasDestructibleTracked'] -and
                                                        $state.ActiveWeakMaps.Count -eq 0 -and $state.WeakRefSingletons.Count -eq 0 -and
                                                        (& $getOutLen) -eq $out2 -and (& $getErrLen) -eq $err2 -and
                                                        [object]::ReferenceEquals($state.LastError, $lastErr2) -and
                                                        $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and
                                                        $state.Vars.ContainsKey($forIName) -and ($state.Vars[$forIName] -is [long]) -and
                                                        [long]$state.Vars[$forIName] -eq ($forStart + 1) -and
                                                        ($state.MemoryLimitBytes -lt 0 -or $memDelta -le 0 -or ([decimal]$state.MemoryBytes + ([decimal]$memDelta * [decimal]($forIters - 2))) -le [decimal]$state.MemoryLimitBytes))
                                                    if ($state.Vars.ContainsKey($forIName) -and ($state.Vars[$forIName] -is [long]) -and [long]$state.Vars[$forIName] -lt [long]::MaxValue) {
                                                        $state.Vars[$forIName] = [long]([long]$state.Vars[$forIName] + 1)
                                                    } else {
                                                        $ok2 = $false
                                                    }
                                                    if ($ok2) {
                                                        # Iteration 3 with live auto-GC verification if threshold would be hit
                                                        $gcDelta = [long]$state['GcRootBufferCount'] - $gcBuf2
                                                        if ([bool]$state.GcEnabled -and $gcDelta -gt 0 -and ([decimal]$gcBuf2 + ([decimal]$forIters * [decimal]$gcDelta)) -ge [decimal]10000) {
                                                            $state['GcRootBufferCount'] = [long]10000
                                                        }
                                                        $out3 = & $getOutLen; $err3 = & $getErrLen; $lastErr3 = $state.LastError
                                                        Invoke-PhpStatement $forBody
                                                        $lc3 = $state.Flow.LoopControl
                                                        if ($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel']) {
                                                            $forExitedEarly = $true
                                                        } elseif ($null -ne $lc3) {
                                                            $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                                            if ($remLv -gt 1) {
                                                                $state.Flow['LoopLevels'] = $remLv - 1; $forExitedEarly = $true
                                                            } else {
                                                                $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                                                if ($lc3 -ceq 'break') { $forExitedEarly = $true }
                                                            }
                                                        }
                                                        if (-not $forExitedEarly) {
                                                            $ok3 = ($null -eq $lc3 -and -not [bool]$state['HasDestructibleTracked'] -and
                                                                $state.ActiveWeakMaps.Count -eq 0 -and $state.WeakRefSingletons.Count -eq 0 -and
                                                                (& $getOutLen) -eq $out3 -and (& $getErrLen) -eq $err3 -and
                                                                [object]::ReferenceEquals($state.LastError, $lastErr3) -and
                                                                $state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and
                                                                $state.Vars.ContainsKey($forIName) -and ($state.Vars[$forIName] -is [long]) -and
                                                                [long]$state.Vars[$forIName] -eq ($forStart + 2))
                                                            if ($state.Vars.ContainsKey($forIName) -and ($state.Vars[$forIName] -is [long]) -and [long]$state.Vars[$forIName] -lt [long]::MaxValue) {
                                                                $state.Vars[$forIName] = [long]([long]$state.Vars[$forIName] + 1)
                                                            } else {
                                                                $ok3 = $false
                                                            }
                                                            if ($ok3) {
                                                                if ([bool]$state.GcEnabled -and ($state.TrackedObjects.Count -gt 0 -or $state.TrackedArrays.Count -gt 0)) {
                                                                    [void](Reclaim-PhpUnreachableObjects $null $null $true $false $false)
                                                                }
                                                                $state['GcRootBufferCount'] = [long]0
                                                                $state.Vars[$forIName] = [long]$forEndExcl
                                                                $forShortCircuited = $true
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    } finally { $state.Flow.LoopDepth-- }
                                    if ($forShortCircuited -or $forExitedEarly) { return }
                                }
                            }
                            $forNeedFallback = $false
                            $state.Flow.LoopDepth++
                            try {
                                while (-not $state.Flow.Returned -and $null -eq $state.Flow['GotoLabel']) {
                                    if ($state.GlobalBindings.Count -ne 0 -or $state.StaticBindings.Count -ne 0 -or -not $state.Vars.ContainsKey($forIName)) {
                                        $forNeedFallback = $true; break
                                    }
                                    if ($forRightIsVar) {
                                        if (-not $state.Vars.ContainsKey($forLimVarName) -or ($state.Vars[$forLimVarName] -isnot [long])) {
                                            $forNeedFallback = $true; break
                                        }
                                        $forLim = [long]$state.Vars[$forLimVarName]
                                    }
                                    $curIV = $state.Vars[$forIName]
                                    if ($curIV -isnot [long]) {
                                        $forNeedFallback = $true; break
                                    }
                                    $iLong = [long]$curIV
                                    if ($forLe) { if ($iLong -gt $forLim) { break } } else { if ($iLong -ge $forLim) { break } }
                                    Invoke-PhpStatement $forBody
                                    if ($null -ne $state -and $state.ContainsKey('PendingOomBytes') -and [long]$state['PendingOomBytes'] -gt 0) { Test-PhpPendingOom }
                                    if ($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel']) { break }
                                    if ($null -ne $state.Flow.LoopControl) {
                                        $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                        if ($remLv -gt 1) { $state.Flow['LoopLevels'] = $remLv - 1; break }
                                        $lcAct = $state.Flow.LoopControl; $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                        if ($lcAct -ceq 'break') { break }
                                    }
                                    if ($state.GlobalBindings.Count -eq 0 -and $state.StaticBindings.Count -eq 0 -and $state.Vars.ContainsKey($forIName) -and ($state.Vars[$forIName] -is [long])) {
                                        $uNext = [long]$state.Vars[$forIName]
                                        if ($uNext -lt [long]::MaxValue) {
                                            $state.Vars[$forIName] = [long]($uNext + 1)
                                        } else {
                                            $forNeedFallback = $true
                                            foreach ($mutation in $node.Update) { Invoke-PhpStatement $mutation }
                                            break
                                        }
                                    } else {
                                        $forNeedFallback = $true
                                        foreach ($mutation in $node.Update) { Invoke-PhpStatement $mutation }
                                        break
                                    }
                                }
                            } finally { $state.Flow.LoopDepth-- }
                            if (-not $forNeedFallback) { return }
                            }
                        }
                    }
                    $state.Flow.LoopDepth++
                    try {
                        while (-not $state.Flow.Returned -and $null -eq $state.Flow['GotoLabel']) {
                            if ($node.PSObject.Properties['TestPre'] -and $null -ne $node.TestPre) {
                                foreach ($preCond in $node.TestPre) {
                                    Invoke-PhpStatement $preCond
                                    if ($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel'] -or $null -ne $state.Flow.LoopControl) { break }
                                }
                                if ($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel']) { break }
                                if ($null -ne $state.Flow.LoopControl) {
                                    $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                    if ($remLv -gt 1) { $state.Flow['LoopLevels'] = $remLv - 1; break }
                                    $lcAct = $state.Flow.LoopControl; $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                    if ($lcAct -ceq 'break') { break }
                                }
                            }
                            if ($null -ne $node.Test -and
                                -not (Is-Truthy (Invoke-PhpExpr $node.Test))) { break }
                            Invoke-PhpStatement $node.Body
                            if ($null -ne $state -and $state.ContainsKey('PendingOomBytes') -and [long]$state['PendingOomBytes'] -gt 0) { Test-PhpPendingOom }
                            if ($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel']) { break }
                            if ($null -ne $state.Flow.LoopControl) {
                                $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                if ($remLv -gt 1) { $state.Flow['LoopLevels'] = $remLv - 1; break }
                                $lcAct = $state.Flow.LoopControl; $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                if ($lcAct -ceq 'break') { break }
                            }
                            foreach ($mutation in $node.Update) {
                                Invoke-PhpStatement $mutation
                            }
                        }
                    } finally { $state.Flow.LoopDepth-- }
                    return
                }
                'foreach' {
                    $foreachDestructByRef = (-not $node.ByReference -and $null -ne $node.ValueTarget -and $node.ValueTarget.Kind -ceq 'array' -and (Test-PhpDestructuringHasByRef $node.ValueTarget))
                    $walkCell=$null;$cursor=$null
                    $iterVal = $null
                    if (-not $node.ByReference -and -not $foreachDestructByRef) {
                        $iterVal = Invoke-PhpExpr $node.Iter
                    } else {
                        if ($node.Iter.Kind -in @('variable','dynamic_variable','index','property','static_property') -and -not (Test-PhpContainsNullsafeChain $node.Iter)) {
                            $peekObjVal = $null
                            $peekIsObj = $false
                            $state.QuietDepth++
                            try {
                                $peekObjVal = Get-LValue $node.Iter
                                if (Is-PhpObject $peekObjVal) { $peekIsObj = $true }
                            } catch {} finally { $state.QuietDepth-- }
                            if ($peekIsObj) {
                                if ($node.Iter.Kind -in @('variable','dynamic_variable')) {
                                    $walkCell = Get-PhpLValueCell $node.Iter
                                    $iterVal = $walkCell.Value
                                } else {
                                    $iterVal = $peekObjVal
                                }
                            } else {
                                $walkCell = Get-PhpLValueCell $node.Iter
                                $iterVal = $walkCell.Value
                            }
                        } elseif (Test-PhpContainsNullsafeChain $node.Iter) {
                            $iterVal = Invoke-PhpExpr $node.Iter
                            if (Is-PhpArray $iterVal) {
                                $shallowArr = New-PhpArray
                                foreach ($sk in $iterVal.Items.Keys) {
                                    $sv = $iterVal.Items[$sk]
                                    if (-not (Is-PhpRefCell $sv)) { $sv = Copy-PhpValue $sv }
                                    $shallowArr.Items[$sk] = $sv
                                    Add-PhpTraversalEntry $shallowArr $sk
                                    if ($sk.IsInteger) { Update-PhpNextIndex $shallowArr ([long]$sk.IntegerValue) }
                                }
                                if (-not [bool]$iterVal.ReferenceCellsKnownAbsent) { $shallowArr.ReferenceCellsKnownAbsent = $false }
                                $walkCell = [pscustomobject]@{ PhpType='refcell'; Value=$shallowArr }
                                $iterVal = $shallowArr
                            }
                        } elseif ($node.Iter.Kind -ceq 'array') {
                            $iterVal = Invoke-PhpExpr $node.Iter
                            $walkCell = [pscustomobject]@{ PhpType='refcell'; Value=$iterVal }
                        } elseif ($node.Iter.Kind -in @('call','method','static_method','invoke')) {
                            $walkCell = Invoke-PhpReferenceCall $node.Iter $null '' $true
                            $iterVal = $walkCell.Value
                        } else {
                            $iterVal = Invoke-PhpExpr $node.Iter
                        }
                    }
                    if (Is-PhpObject $iterVal) {
                        Ensure-PhpPrelude
                        $objIter = Resolve-PhpAggregateIterator $iterVal
                        if ($objIter.Class -ieq 'Generator') {
                            $gs = $objIter.GeneratorState
                            $feActiveGen = $state.ActiveGenerator
                            $useFeGenCap = $false
                            $capFeRec = $null
                            if ($null -ne $feActiveGen) {
                                $feGenCapIdx = $feActiveGen.ForeachGenIndex
                                $feActiveGen.ForeachGenIndex++
                                if (-not $feActiveGen.State.CapturedForeachGenerators.ContainsKey($feGenCapIdx)) {
                                    $feActiveGen.State.CapturedForeachGenerators[$feGenCapIdx] = [pscustomobject]@{
                                        ObjIter = $objIter
                                        Items = [System.Collections.Generic.List[object]]::new()
                                        Exhausted = $false
                                        Primed = $false
                                    }
                                    $capFeRec = $feActiveGen.State.CapturedForeachGenerators[$feGenCapIdx]
                                    $useFeGenCap = $true
                                } else {
                                    $candFeRec = $feActiveGen.State.CapturedForeachGenerators[$feGenCapIdx]
                                    if ([object]::ReferenceEquals($candFeRec.ObjIter, $objIter)) {
                                        $capFeRec = $candFeRec
                                        $useFeGenCap = $true
                                    }
                                }
                            }
                            if ($useFeGenCap) {
                                $foreachObjRoot = $state.ReferenceTemporaryRoots.Count
                                [void]$state.ReferenceTemporaryRoots.Add($iterVal)
                                [void]$state.ReferenceTemporaryRoots.Add($objIter)
                                $state['ForeachTempRootCount'] = [int]$state['ForeachTempRootCount'] + 2
                                $feGenIterId = New-PhpObjectId
                                $state.Flow.LoopDepth++
                                try {
                                    $fePos = 0
                                    while (-not $state.Flow.Returned -and $null -eq $state.Flow['GotoLabel']) {
                                        $feItem = $null
                                        if ($fePos -lt $capFeRec.Items.Count) {
                                            $feItem = $capFeRec.Items[$fePos]
                                        } elseif ([bool]$capFeRec.Exhausted) {
                                            break
                                        } else {
                                            if (-not [bool]$capFeRec.Primed) {
                                                if ([bool]$gs.Running) { Throw-PhpError 'Error' 'Cannot resume an already running generator' }
                                                if ($node.ByReference -and -not [bool]$gs.Definition.ReturnByRef) {
                                                    Throw-PhpError 'Exception' 'You can only iterate a generator by-reference if it declared that it yields by-reference'
                                                }
                                                if ([bool]$gs.Finished) {
                                                    Throw-PhpError 'Exception' 'Cannot traverse an already closed generator'
                                                }
                                                if ([bool]$gs.Started -and ([bool]$gs.HasAdvanced -or $gs.TargetStep -gt 0)) {
                                                    Throw-PhpError 'Exception' 'Cannot rewind a generator that was already run'
                                                }
                                                $capFeRec.Primed = $true
                                                Invoke-PhpGeneratorAction $objIter 'prime'
                                            } elseif (-not [bool]$gs.Finished) {
                                                Invoke-PhpGeneratorAction $objIter 'next'
                                            }
                                            $eff = Get-PhpGeneratorEffectiveState $objIter
                                            if (-not $eff.Valid) {
                                                $capFeRec.Exhausted = $true
                                                break
                                            }
                                            $feItem = [pscustomobject]@{
                                                Key = Copy-PhpValue $eff.Key
                                                Value = Copy-PhpValue $eff.Value
                                                RefCell = if ($null -ne $eff.RefCell -and (Is-PhpRefCell $eff.RefCell)) { $eff.RefCell } else { $null }
                                            }
                                            [void]$capFeRec.Items.Add($feItem)
                                        }
                                        $fePos++
                                        if ($node.ByReference) {
                                            $curCell = if ($null -ne $feItem.RefCell) { $feItem.RefCell } else { [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $feItem.Value) } }
                                            if ($null -ne $node.ValueTarget) {
                                                [void](Set-PhpReferenceTarget $node.ValueTarget $curCell)
                                            } else {
                                                $vSlot = Get-PhpVariableSlot $node.ValueName
                                                $vSlot.Store[$vSlot.Key] = $curCell
                                            }
                                        } else {
                                            $curVal = Copy-PhpValue $feItem.Value
                                        }
                                        if ($null -ne $node.KeyName) {
                                            Set-PhpVariableValue $node.KeyName (Copy-PhpValue $feItem.Key)
                                        } elseif ($node.PSObject.Properties['KeyTarget'] -and $null -ne $node.KeyTarget) {
                                            Set-LValue $node.KeyTarget (Copy-PhpValue $feItem.Key) '='
                                        }
                                        if (-not $node.ByReference) {
                                            Set-PhpForeachValue $node $curVal
                                        }
                                        Invoke-PhpStatement $node.Body
                                        if ($null -ne $state.Flow['GotoLabel']) { break }
                                        if ($null -ne $state.Flow.LoopControl) {
                                            $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                            if ($remLv -gt 1) { $state.Flow['LoopLevels'] = $remLv - 1; break }
                                            $lcAct = $state.Flow.LoopControl; $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                            if ($lcAct -ceq 'break') { break }
                                        }
                                        if ($state.Flow.Returned) { break }
                                    }
                                } finally {
                                    $state.FreeObjectIds.Push([long]$feGenIterId)
                                    Remove-PhpReferenceTemporaryRoots $foreachObjRoot
                                    $state['ForeachTempRootCount'] = [Math]::Max(0, [int]$state['ForeachTempRootCount'] - 2)
                                    $state.Flow.LoopDepth--
                                    if ($state.TrackedObjects.Count -gt 0) {
                                        Reclaim-PhpUnreachableObjects $null $null $false $true
                                    }
                                }
                                return
                            }
                            if ([bool]$gs.Running) { Throw-PhpError 'Error' 'Cannot resume an already running generator' }
                            if ($node.ByReference -and -not [bool]$gs.Definition.ReturnByRef) {
                                Throw-PhpError 'Exception' 'You can only iterate a generator by-reference if it declared that it yields by-reference'
                            }
                            if ([bool]$gs.Finished) {
                                Throw-PhpError 'Exception' 'Cannot traverse an already closed generator'
                            }
                            if ([bool]$gs.Started -and ([bool]$gs.HasAdvanced -or $gs.TargetStep -gt 0)) {
                                Throw-PhpError 'Exception' 'Cannot rewind a generator that was already run'
                            }
                            $foreachObjRoot = $state.ReferenceTemporaryRoots.Count
                            [void]$state.ReferenceTemporaryRoots.Add($iterVal)
                            [void]$state.ReferenceTemporaryRoots.Add($objIter)
                            $state['ForeachTempRootCount'] = [int]$state['ForeachTempRootCount'] + 2
                            $feGenIterId = New-PhpObjectId
                            $state.Flow.LoopDepth++
                            try {
                                Invoke-PhpGeneratorAction $objIter 'prime'
                                while (-not $state.Flow.Returned -and $null -eq $state.Flow['GotoLabel']) {
                                    $eff = Get-PhpGeneratorEffectiveState $objIter
                                    if (-not $eff.Valid) { break }
                                    if ($node.ByReference) {
                                        $curCell = if ($null -ne $eff.RefCell -and (Is-PhpRefCell $eff.RefCell)) { $eff.RefCell } else { [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $eff.Value) } }
                                        if ($null -ne $node.ValueTarget) {
                                            [void](Set-PhpReferenceTarget $node.ValueTarget $curCell)
                                        } else {
                                            $vSlot = Get-PhpVariableSlot $node.ValueName
                                            $vSlot.Store[$vSlot.Key] = $curCell
                                        }
                                    } else {
                                        $curVal = Copy-PhpValue $eff.Value
                                    }
                                    if ($null -ne $node.KeyName) {
                                        Set-PhpVariableValue $node.KeyName (Copy-PhpValue $eff.Key)
                                    } elseif ($node.PSObject.Properties['KeyTarget'] -and $null -ne $node.KeyTarget) {
                                        Set-LValue $node.KeyTarget (Copy-PhpValue $eff.Key) '='
                                    }
                                    if (-not $node.ByReference) {
                                        Set-PhpForeachValue $node $curVal
                                    }
                                    Invoke-PhpStatement $node.Body
                                    if ($null -ne $state.Flow['GotoLabel']) { break }
                                    if ($null -ne $state.Flow.LoopControl) {
                                        $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                        if ($remLv -gt 1) { $state.Flow['LoopLevels'] = $remLv - 1; break }
                                        $lcAct = $state.Flow.LoopControl; $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                        if ($lcAct -ceq 'break') { break }
                                    }
                                    if ($state.Flow.Returned) { break }
                                    if (-not [bool]$gs.Finished) {
                                        Invoke-PhpGeneratorAction $objIter 'next'
                                    }
                                }
                            } finally {
                                $state.FreeObjectIds.Push([long]$feGenIterId)
                                Remove-PhpReferenceTemporaryRoots $foreachObjRoot
                                $state['ForeachTempRootCount'] = [Math]::Max(0, [int]$state['ForeachTempRootCount'] - 2)
                                $state.Flow.LoopDepth--
                                if ($state.TrackedObjects.Count -gt 0) {
                                    Reclaim-PhpUnreachableObjects $null $null $false $true
                                }
                            }
                            return
                        }
                        if ($state.PreludeLoaded -and (Test-PhpInstanceOf $objIter.Class 'Iterator')) {
                            $curMethodDef = if ($objIter.Class -ieq 'Generator') { $null } else { Find-OptionalPhpMethod $objIter.Class 'current' }
                            $hasByRefCurrent = ($null -ne $curMethodDef -and $curMethodDef.PSObject.Properties['ReturnByRef'] -and [bool]$curMethodDef.ReturnByRef)
                            $isArrayIterByRef = ($node.ByReference -and -not $hasByRefCurrent -and ($objIter.Class -ieq 'ArrayIterator' -or (Test-PhpInstanceOf $objIter.Class 'ArrayIterator')))
                            $iterSupportsByRef = $hasByRefCurrent -or $isArrayIterByRef
                            if ($node.ByReference -and -not $iterSupportsByRef) {
                                Throw-PhpError 'Error' 'An iterator cannot be used with foreach by reference' 'ALL PHP: Cannot iterate iterator by reference'
                            }
                            $foreachObjRoot = $state.ReferenceTemporaryRoots.Count
                            [void]$state.ReferenceTemporaryRoots.Add($iterVal)
                            [void]$state.ReferenceTemporaryRoots.Add($objIter)
                            $state['ForeachTempRootCount'] = [int]$state['ForeachTempRootCount'] + 2
                            $state.Flow.LoopDepth++
                            try {
                                [void](Invoke-PhpMethod $objIter 'rewind' @())
                                while (-not $state.Flow.Returned -and $null -eq $state.Flow['GotoLabel'] -and (Is-Truthy (Invoke-PhpMethod $objIter 'valid' @()))) {
                                    Check-PhpExecutionTimeout
                                    if ($node.ByReference) {
                                        if ($isArrayIterByRef) {
                                            $aiKeyRaw = Invoke-PhpMethod $objIter 'key' @()
                                            if ($objIter.PSObject.Properties['BackingObject'] -and $null -ne $objIter.BackingObject) {
                                                $backObj = Resolve-PhpRealObject $objIter.BackingObject
                                                $backPropName = Get-PhpHostText (To-PhpBytes $aiKeyRaw)
                                                $backDecl = if ($backObj.Class -ne 'stdClass' -and $state.Classes.ContainsKey($backObj.Class)) { Find-PhpProperty $backObj.Class $backPropName $false } else { $null }
                                                $backStoreInfo = Get-PhpObjectPropertyStorage $backObj $backDecl $backPropName
                                                $curCell = Get-PhpForeachObjectPropertyRefCell $backObj $backDecl $backPropName $backStoreInfo.Store ([string]$backStoreInfo.Key)
                                            } else {
                                                $aiKeyObj = To-PhpKey $aiKeyRaw $false 'ArrayIterator'
                                                $aiItems = $objIter.ArrayData.Items
                                                $curSlotVal = if ($aiItems.Contains($aiKeyObj)) { $aiItems[$aiKeyObj] } else { $null }
                                                if (-not (Is-PhpRefCell $curSlotVal)) {
                                                    $curSlotVal = [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $curSlotVal) }
                                                    $aiItems[$aiKeyObj] = $curSlotVal
                                                }
                                                $curCell = $curSlotVal
                                            }
                                        } else {
                                            $curCell = Invoke-PhpCallable $curMethodDef @() $objIter $curMethodDef.Owner $null $true
                                        }
                                        if ($objIter.Class -ieq 'WeakMapIterator') {
                                            $curCell | Add-Member -NotePropertyName IsWeakMapRef -NotePropertyValue $true -Force
                                        }
                                        if ($null -ne $node.ValueTarget) {
                                            [void](Set-PhpReferenceTarget $node.ValueTarget $curCell)
                                        } else {
                                            $vSlot = Get-PhpVariableSlot $node.ValueName
                                            $vSlot.Store[$vSlot.Key] = $curCell
                                        }
                                    } else {
                                        $curVal = Invoke-PhpMethod $objIter 'current' @()
                                    }
                                    if ($null -ne $node.KeyName) {
                                        $curKey = Invoke-PhpMethod $objIter 'key' @()
                                        Set-PhpVariableValue $node.KeyName $curKey
                                    } elseif ($node.PSObject.Properties['KeyTarget'] -and $null -ne $node.KeyTarget) {
                                        $curKey = Invoke-PhpMethod $objIter 'key' @()
                                        Set-LValue $node.KeyTarget $curKey '='
                                    }
                                    if (-not $node.ByReference) {
                                        Set-PhpForeachValue $node $curVal
                                    }
                                    Invoke-PhpStatement $node.Body
                                    if ($null -ne $state.Flow['GotoLabel']) { break }
                                    if ($null -ne $state.Flow.LoopControl) {
                                        $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                        if ($remLv -gt 1) { $state.Flow['LoopLevels'] = $remLv - 1; break }
                                        $lcAct = $state.Flow.LoopControl; $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                        if ($lcAct -ceq 'break') { break }
                                    }
                                    if ($state.Flow.Returned) { break }
                                    [void](Invoke-PhpMethod $objIter 'next' @())
                                }
                            } finally {
                                Remove-PhpReferenceTemporaryRoots $foreachObjRoot
                                $state['ForeachTempRootCount'] = [Math]::Max(0, [int]$state['ForeachTempRootCount'] - 2)
                                $state.Flow.LoopDepth--
                                if ($state.TrackedObjects.Count -gt 0) {
                                    Reclaim-PhpUnreachableObjects $null $null $false ($state.TrackedObjects.Count -gt 64)
                                }
                            }
                            return
                        }
                        # Plain object: live iteration over visible initialized properties (including GetHook properties)
                        [void](Initialize-PhpLazyObject $objIter)
                        $visitedObjProps = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                        $visitedPropNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                        $foreachPlainRoot = $state.ReferenceTemporaryRoots.Count
                        [void]$state.ReferenceTemporaryRoots.Add($iterVal)
                        [void]$state.ReferenceTemporaryRoots.Add($objIter)
                        $state['ForeachTempRootCount'] = [int]$state['ForeachTempRootCount'] + 2
                        $state.Flow.LoopDepth++
                        try {
                            while (-not $state.Flow.Returned -and $null -eq $state.Flow['GotoLabel']) {
                                $realIterObj = Resolve-PhpRealObject $objIter
                                if (Test-PhpIsUninitializedLazy $realIterObj) {
                                    [void](Initialize-PhpLazyObject $realIterObj)
                                    $realIterObj = Resolve-PhpRealObject $objIter
                                }
                                $curEntries = [System.Collections.Generic.List[object]]::new()
                                $seenIterDecl = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                                if ($objIter.Class -ne 'stdClass' -and $state.Classes.ContainsKey($objIter.Class)) {
                                    $feChain = Get-PhpClassChain $objIter.Class
                                    for ($fi = $feChain.Count - 1; $fi -ge 0; $fi--) {
                                        foreach ($fp in $feChain[$fi].Properties) {
                                            if ($fp.Static) { continue }
                                            $usePrivFe = ($fp.Visibility -eq 'private' -and ($fi -gt 0 -or (Test-PhpPrivateShadowed $feChain $fi $fp.Name)))
                                            $feSeenKey = if ($usePrivFe) { $fp.Owner + '::' + $fp.Name } else { [string]$fp.Name }
                                            if (-not $seenIterDecl.Add($feSeenKey)) { continue }
                                            $effFp = if ($usePrivFe) { $fp } else { Find-PhpProperty $objIter.Class $fp.Name $false }
                                            if ($null -eq $effFp) { $effFp = $fp }
                                            if ($effFp.PSObject.Properties['GetHook'] -and $null -ne $effFp.GetHook) {
                                                [void]$curEntries.Add([pscustomobject]@{
                                                    Name=[string]$fp.Name; Visibility=[string]$effFp.Visibility; Owner=[string]$effFp.Owner
                                                    Present=$true; IsHooked=$true; HookDecl=$effFp; Storage=$null; StorageKey=('H:' + $feSeenKey)
                                                })
                                            } elseif (-not (Test-PhpPropertyIsVirtual $effFp)) {
                                                $feSt = Get-PhpObjectPropertyStorage $realIterObj $effFp ([string]$fp.Name)
                                                $fePres = if ($feSt.Store -is [System.Collections.Specialized.OrderedDictionary]) { $feSt.Store.Contains($feSt.Key) } else { $feSt.Store.ContainsKey($feSt.Key) }
                                                if ($fePres -and -not (Test-PhpTypedCellUninitialized $feSt.Store[$feSt.Key] $feSt.Store $feSt.Key)) {
                                                    [void]$curEntries.Add([pscustomobject]@{
                                                        Name=[string]$fp.Name; Visibility=[string]$effFp.Visibility; Owner=[string]$effFp.Owner
                                                        Present=$true; IsHooked=$false; HookDecl=$null; Storage=$feSt.Store; StorageKey=$feSt.Key
                                                    })
                                                }
                                            }
                                        }
                                    }
                                }
                                foreach ($dk in @($realIterObj.Props.Keys)) {
                                    $dkStr = [string]$dk
                                    $dispDk = $dkStr
                                    if ($realIterObj.Class -ceq 'stdClass' -and $dkStr.Length -ge 3 -and $dkStr[0] -ceq [char]0) {
                                        $nul2 = $dkStr.IndexOf([char]0, 1)
                                        if ($nul2 -gt 1) { $dispDk = $dkStr.Substring($nul2 + 1) }
                                    }
                                    if (-not $seenIterDecl.Add($dkStr)) { continue }
                                    [void]$curEntries.Add([pscustomobject]@{
                                        Name=$dispDk; Visibility='public'; Owner=''; Present=$true; IsHooked=$false; HookDecl=$null
                                        Storage=$realIterObj.Props; StorageKey=$dkStr
                                    })
                                }
                                $nextPe = $null
                                foreach ($candPe in $curEntries) {
                                    if (-not $candPe.Present) { continue }
                                    $vTag = if ($candPe.IsHooked) { $candPe.StorageKey } elseif ([object]::ReferenceEquals($candPe.Storage, $realIterObj.Props)) { 'P:' + $candPe.StorageKey } else { 'V:' + $candPe.StorageKey }
                                    if ($visitedObjProps.Contains($vTag)) { continue }
                                    if ($visitedPropNames.Contains([string]$candPe.Name)) { [void]$visitedObjProps.Add($vTag); continue }
                                    $allowed = $true
                                    if ($null -ne $candPe.Visibility -and -not [string]::IsNullOrEmpty($candPe.Owner)) {
                                        try { Assert-PhpVisibility $candPe.Visibility $candPe.Owner 'property' $candPe.Name }
                                        catch { $allowed = $false }
                                    }
                                    if (-not $allowed) {
                                        [void]$visitedObjProps.Add($vTag)
                                        continue
                                    }
                                    if (-not $candPe.IsHooked) {
                                        $pStoreCheck = $candPe.Storage
                                        $pKeyCheck = $candPe.StorageKey
                                        $stillPresent = if ($pStoreCheck -is [System.Collections.Specialized.OrderedDictionary]) { $pStoreCheck.Contains($pKeyCheck) } else { $pStoreCheck.ContainsKey($pKeyCheck) }
                                        if (-not $stillPresent) { continue }
                                    }
                                    [void]$visitedObjProps.Add($vTag)
                                    [void]$visitedPropNames.Add([string]$candPe.Name)
                                    $nextPe = $candPe
                                    break
                                }
                                if ($null -eq $nextPe) { break }
                                if ($nextPe.IsHooked) {
                                    if ($node.ByReference) {
                                        if (-not ($nextPe.HookDecl.GetHook.PSObject.Properties['ReturnByRef'] -and [bool]$nextPe.HookDecl.GetHook.ReturnByRef)) {
                                            Throw-PhpError 'Error' ('Cannot create reference to property ' + (Format-PhpClassDisplayName $nextPe.HookDecl.Owner) + '::$' + $nextPe.HookDecl.Name)
                                        }
                                        $hkCell = Invoke-PhpPropertyHook $objIter $nextPe.HookDecl 'get' $null $true
                                        if ($null -ne $node.ValueTarget) {
                                            [void](Set-PhpReferenceTarget $node.ValueTarget $hkCell)
                                        } else {
                                            $vSlot = Get-PhpVariableSlot $node.ValueName
                                            $vSlot.Store[$vSlot.Key] = $hkCell
                                        }
                                    } else {
                                        $hkVal = Invoke-PhpPropertyHook $objIter $nextPe.HookDecl 'get'
                                        Set-PhpForeachValue $node $hkVal
                                    }
                                } else {
                                    $pStore = $nextPe.Storage
                                    $pKey = $nextPe.StorageKey
                                    if ($node.ByReference) {
                                        $feDecl = if ($realIterObj.Class -ne 'stdClass' -and $state.Classes.ContainsKey($realIterObj.Class)) {
                                            if (-not [string]::IsNullOrEmpty([string]$nextPe.Owner)) { Find-PhpProperty $nextPe.Owner $nextPe.Name $false } else { Find-PhpProperty $realIterObj.Class $nextPe.Name $false }
                                        } else { $null }
                                        $existingSlot = Get-PhpForeachObjectPropertyRefCell $realIterObj $feDecl ([string]$nextPe.Name) $pStore ([string]$pKey)
                                        if ($null -ne $node.ValueTarget) {
                                            [void](Set-PhpReferenceTarget $node.ValueTarget $existingSlot)
                                        } else {
                                            $vSlot = Get-PhpVariableSlot $node.ValueName
                                            $vSlot.Store[$vSlot.Key] = $existingSlot
                                        }
                                    } else {
                                        $pVal = $pStore[$pKey]
                                        if (Is-PhpRefCell $pVal) { $pVal = $pVal.Value }
                                        Set-PhpForeachValue $node $pVal
                                    }
                                }
                                if ($null -ne $node.KeyName) {
                                    Set-PhpVariableValue $node.KeyName (To-PhpBytes $nextPe.Name)
                                } elseif ($node.PSObject.Properties['KeyTarget'] -and $null -ne $node.KeyTarget) {
                                    Set-LValue $node.KeyTarget (To-PhpBytes $nextPe.Name) '='
                                }
                                Invoke-PhpStatement $node.Body
                                if ($null -ne $state.Flow['GotoLabel']) { break }
                                if ($null -ne $state.Flow.LoopControl) {
                                    $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                    if ($remLv -gt 1) { $state.Flow['LoopLevels'] = $remLv - 1; break }
                                    if ($node.ByReference -and $null -ne $walkCell -and (Is-PhpObject $walkCell.Value)) {
                                        $objIter = $walkCell.Value
                                    }
                                    $lcAct = $state.Flow.LoopControl; $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                    if ($lcAct -ceq 'break') { break }
                                    if ($lcAct -ceq 'continue') { continue }
                                }
                                if ($node.ByReference -and $null -ne $walkCell -and (Is-PhpObject $walkCell.Value)) {
                                    $objIter = $walkCell.Value
                                }
                            }
                        } finally {
                            Remove-PhpReferenceTemporaryRoots $foreachPlainRoot
                            $state['ForeachTempRootCount'] = [Math]::Max(0, [int]$state['ForeachTempRootCount'] - 2)
                            $state.Flow.LoopDepth--
                            if ($state.TrackedObjects.Count -gt 0) {
                                Reclaim-PhpUnreachableObjects $null $null $false ($state.TrackedObjects.Count -gt 64)
                            }
                        }
                        return
                    }
                    if($node.ByReference -or $foreachDestructByRef){
                        if($node.Iter.Kind-notin@('variable','dynamic_variable','index','property','static_property','array','call','method','static_method','invoke')){
                            if($node.ByReference){throw 'ALL PHP: By-reference foreach requires a writable array'}
                        }
                        $walk=if($null -ne $walkCell){$walkCell.Value}else{$iterVal}
                        if ($null -ne $walk -and $walk -is [pscustomobject] -and $walk.PSObject.Properties['PhpType'] -and $walk.PhpType -in @('closure','first_class_callable')) {
                            return
                        }
                        if(-not(Is-PhpArray $walk)){
                            if ($isCli -or $PhpDiagnostics) {
                                Write-PhpDiagnostic 2 ('foreach() argument must be of type array|object, ' + (Get-PhpStrictUnionActualType $walk) + ' given')
                                return
                            }
                            throw 'ALL PHP: foreach requires an array'
                        }
                        if ($foreachDestructByRef -and $node.Iter.Kind -in @('call','method','static_method','invoke') -and $null -ne $walkCell -and $walkCell.PSObject.Properties['PendingNonRefNotice'] -and -not [string]::IsNullOrEmpty([string]$walkCell.PendingNonRefNotice)) {
                            $walk = Copy-PhpValue $walk
                            $walkCell = [pscustomobject]@{ PhpType='refcell'; Value=$walk }
                        }
                        Separate-PhpReferenceBacking $walk
                        $walk.ReferenceCellsKnownAbsent=$false
                        $cursor=New-PhpLiveIterator $walk
                    }else{
                        $arr=$iterVal
                        if ($null -ne $arr -and $arr -is [pscustomobject] -and $arr.PSObject.Properties['PhpType'] -and $arr.PhpType -in @('closure','first_class_callable')) {
                            return
                        }
                        if(-not(Is-PhpArray $arr)){
                            if ($isCli -or $PhpDiagnostics) {
                                Write-PhpDiagnostic 2 ('foreach() argument must be of type array|object, ' + (Get-PhpStrictUnionActualType $arr) + ' given')
                                return
                            }
                            throw 'ALL PHP: foreach requires an array'
                        }
                        $walk=Copy-PhpValue $arr
                    }
                    $referenceWalkRoot=$state.ReferenceTemporaryRoots.Count
                    if($node.ByReference -or $foreachDestructByRef){[void]$state.ReferenceTemporaryRoots.Add($walkCell)}
                    else{[void]$state.ReferenceTemporaryRoots.Add($walk)}
                    $state['ForeachTempRootCount'] = [int]$state['ForeachTempRootCount'] + 1
                    $keys=$null;$position=0
                    if(-not$node.ByReference -and -not $foreachDestructByRef){$keys=@($walk.Items.Keys)}
                    $state.Flow.LoopDepth++
                    $feCaughtErr = $null
                    try {
                        while($true){
                            if($state.Flow.Returned -or $null -ne $state.Flow['GotoLabel']){break}
                            if($node.ByReference -or $foreachDestructByRef){
                                $walk=$walkCell.Value
                                if(-not(Is-PhpArray $walk)){
                                    if(Is-PhpObject $walk){throw 'ALL PHP: Live object foreach replacement is not implemented'}
                                    Write-PhpDiagnostic 2 ('foreach() argument must be of type array|object, '+(Get-PhpStrictUnionActualType $walk)+' given')
                                    break
                                }
                                $entry=Read-PhpLiveIterator $cursor $walk
                                if($null-eq$entry){break}
                                $key=$entry.Key
                                if($foreachDestructByRef){
                                    $feElemVal = $entry.Cell.Value
                                    Set-LValue $node.ValueTarget $feElemVal '='
                                }elseif($null-ne$node.ValueTarget){
                                    [void](Set-PhpReferenceTarget $node.ValueTarget $entry.Cell)
                                }else{
                                    $slot=Get-PhpVariableSlot $node.ValueName
                                    $slot.Store[$slot.Key]=$entry.Cell
                                }
                            }else{
                                if($position-ge$keys.Count){break}
                                $key=$keys[$position];$position++
                                $value=$walk.Items[$key]
                                if(Is-PhpRefCell $value){$value=$value.Value}
                                Set-PhpForeachValue $node $value
                            }
                            if($null-ne$node.KeyName){Set-PhpVariableValue $node.KeyName (Get-PhpKeyValue $key)}
                            elseif($node.PSObject.Properties['KeyTarget']-and$null-ne$node.KeyTarget){Set-LValue $node.KeyTarget (Get-PhpKeyValue $key) '='}
                            Invoke-PhpStatement $node.Body
                            if ($null -ne $state -and $state.ContainsKey('PendingOomBytes') -and [long]$state['PendingOomBytes'] -gt 0) { Test-PhpPendingOom }
                            if ($null -ne $state.Flow['GotoLabel']) { break }
                            if ($null -ne $state.Flow.LoopControl) {
                                $remLv = if ($state.Flow.ContainsKey('LoopLevels')) { [long]$state.Flow['LoopLevels'] } else { [long]1 }
                                if ($remLv -gt 1) { $state.Flow['LoopLevels'] = $remLv - 1; break }
                                $lcAct = $state.Flow.LoopControl; $state.Flow.LoopControl = $null; $state.Flow['LoopLevels'] = [long]0
                                if ($lcAct -ceq 'break') { break }
                                if ($lcAct -ceq 'continue') { continue }
                            }
                        }
                    } catch {
                        $feCaughtErr = $_
                        throw
                    } finally {
                        if($null-ne$cursor){Remove-PhpLiveIterator $cursor}
                        Remove-PhpReferenceTemporaryRoots $referenceWalkRoot
                        $state['ForeachTempRootCount'] = [Math]::Max(0, [int]$state['ForeachTempRootCount'] - 1)
                        $state.Flow.LoopDepth--
                        $walk=$null; $arr=$null; $iterVal=$null; $value=$null; $walkCell=$null; $cursor=$null; $entry=$null
                        $feYieldOrExit = ($null -ne $feCaughtErr) -and (((Test-PhpGeneratorYield $feCaughtErr) -or (Test-PhpGeneratorYieldFrom $feCaughtErr)) -or ($isCli -and (Test-PhpCliExit $feCaughtErr)) -or (Test-PhpFiberForceClose $feCaughtErr) -or (Test-PhpGeneratorForceClose $feCaughtErr))
                        if (-not $feYieldOrExit -and $state.TrackedObjects.Count -gt 0 -and -not [bool]$state.DestructorsRan -and
                            ([bool]$state['HasDestructibleTracked'] -or $state.ActiveWeakMaps.Count -gt 0 -or $state.WeakRefSingletons.Count -gt 0)) {
                            try {
                                [void](Reclaim-PhpUnreachableObjects $null $null $false ($state.TrackedObjects.Count -gt 64))
                            } catch {
                                $feDtorErr = $_
                                if ($null -ne $feCaughtErr) {
                                    $origFeEx = Get-PhpThrown $feCaughtErr
                                    $dtorFeEx = Get-PhpThrown $feDtorErr
                                    if ($null -ne $origFeEx -and $null -ne $dtorFeEx) {
                                        Link-PhpExceptionPrevious $dtorFeEx $origFeEx
                                    }
                                }
                                throw
                            }
                        }
                    }
                    return
                }
            }
            throw 'ALL PHP: Internal statement error'
        }
        $varsOrderIni = if ($state.Ini.ContainsKey('variables_order')) { [string]$state.Ini['variables_order'] } else { 'EGPCS' }
        foreach ($sgInitName in @('_GET','_POST','_COOKIE','_FILES','_ENV','_REQUEST','_SERVER')) {
            if (-not $state.Globals.ContainsKey($sgInitName)) {
                $state.Globals[$sgInitName] = New-PhpArray
            }
        }
        if ($isCli) {
            $convertCliInputToPhp = $null
            $convertCliInputToPhp = {
                param($val)
                if ($null -eq $val) { return [AllPhp.ByteValues.PhpBytes]::Empty }
                if ($val -is [long] -or $val -is [int]) { return [long]$val }
                if ($val -is [bool]) { return [bool]$val }
                if ($val -is [byte[]]) { return ([AllPhp.ByteValues.PhpBytes]::FromBytes([byte[]]$val)) }
                if ($val -is [System.Collections.IDictionary]) {
                    $arrOut = New-PhpArray
                    foreach ($dk in $val.Keys) {
                        $convVal = & $convertCliInputToPhp $val[$dk]
                        if ($dk -is [long] -or $dk -is [int]) {
                            Set-PhpArrayItem $arrOut ([long]$dk) $convVal $false
                        } else {
                            Set-PhpArrayItem $arrOut ([string]$dk) $convVal $false
                        }
                    }
                    return $arrOut
                }
                if ($val -is [System.Collections.IList]) {
                    $arrOut = New-PhpArray
                    foreach ($item in $val) {
                        Set-PhpArrayItem $arrOut $null (& $convertCliInputToPhp $item) $true
                    }
                    return $arrOut
                }
                return (To-PhpBytes ([string]$val))
            }
            if ($CliContext.Keys -contains 'GetVars' -and $null -ne $CliContext['GetVars']) {
                $getPhp = & $convertCliInputToPhp $CliContext['GetVars']
                if (Is-PhpArray $getPhp) { $state.Globals['_GET'] = $getPhp }
            }
            if ($CliContext.Keys -contains 'PostVars' -and $null -ne $CliContext['PostVars']) {
                $postPhp = & $convertCliInputToPhp $CliContext['PostVars']
                if (Is-PhpArray $postPhp) { $state.Globals['_POST'] = $postPhp }
            }
            if ($CliContext.Keys -contains 'CookieVars' -and $null -ne $CliContext['CookieVars']) {
                $cookiePhp = & $convertCliInputToPhp $CliContext['CookieVars']
                if (Is-PhpArray $cookiePhp) { $state.Globals['_COOKIE'] = $cookiePhp }
            }
            if ($CliContext.Keys -contains 'FilesVars' -and $null -ne $CliContext['FilesVars']) {
                $filesPhp = & $convertCliInputToPhp $CliContext['FilesVars']
                if (Is-PhpArray $filesPhp) { $state.Globals['_FILES'] = $filesPhp }
            }
            $reqArr = $state.Globals['_REQUEST']
            foreach ($srcSg in @('_GET','_POST','_COOKIE')) {
                $sgObj = $state.Globals[$srcSg]
                if (Is-PhpArray $sgObj) {
                    foreach ($rk in $sgObj.Items.Keys) {
                        $reqKeyVal = if ($rk.IsInteger) { [long]$rk.IntegerValue } else { $rk.BytesValue }
                        Set-PhpArrayItem $reqArr $reqKeyVal (Copy-PhpValue $sgObj.Items[$rk]) $false
                    }
                }
            }
        }
        if ($isCli -and ($varsOrderIni -cmatch '[Ss]')) {
            $server = $state.Globals['_SERVER']
            foreach ($evEntry in ([System.Environment]::GetEnvironmentVariables()).GetEnumerator()) {
                Set-PhpArrayItem $server ([string]$evEntry.Key) (To-PhpBytes ([string]$evEntry.Value)) $false
            }
            if ($CliContext.Keys -contains 'ScriptArguments') {
                $scriptArguments = @($CliContext['ScriptArguments'])
                $argumentArray = New-PhpArray
                foreach ($argument in $scriptArguments) {
                    Set-PhpArrayItem $argumentArray $null ([string]$argument) $true
                }
                $state.Globals['argc'] = [long]$scriptArguments.Count
                $state.Globals['argv'] = $argumentArray
                Set-PhpArrayItem $server 'argc' ([long]$scriptArguments.Count) $false
                Set-PhpArrayItem $server 'argv' $argumentArray $false
                $phpSelfVal = if ($scriptArguments.Count -gt 0 -and -not [string]::IsNullOrEmpty([string]$scriptArguments[0])) { [string]$scriptArguments[0] } else { [string]$state.ScriptName }
            } else {
                $phpSelfVal = [string]$state.ScriptName
            }
            if (-not [string]::IsNullOrEmpty($phpSelfVal)) {
                Set-PhpArrayItem $server 'PHP_SELF' (To-PhpBytes $phpSelfVal) $false
                Set-PhpArrayItem $server 'SCRIPT_NAME' (To-PhpBytes $phpSelfVal) $false
                Set-PhpArrayItem $server 'SCRIPT_FILENAME' (To-PhpBytes $phpSelfVal) $false
            }
            if ($CliContext.Keys -contains 'ServerVars' -and $null -ne $CliContext['ServerVars']) {
                foreach ($sk in $CliContext['ServerVars'].Keys) {
                    Set-PhpArrayItem $server ([string]$sk) (To-PhpBytes ([string]$CliContext['ServerVars'][$sk])) $false
                }
            }
        }
        if ($varsOrderIni -cmatch '[Ee]') {
            $envInitArr = $state.Globals['_ENV']
            foreach ($evEntry in ([System.Environment]::GetEnvironmentVariables()).GetEnumerator()) {
                Set-PhpArrayItem $envInitArr ([string]$evEntry.Key) (To-PhpBytes ([string]$evEntry.Value)) $false
            }
        }
        # Preserve raw superglobal snapshots for filter_input / filter_has_var and apply filter.default if configured
        $state['FilterInputRaw'] = @{
            '_GET' = (Copy-PhpValue $state.Globals['_GET'])
            '_POST' = (Copy-PhpValue $state.Globals['_POST'])
            '_COOKIE' = (Copy-PhpValue $state.Globals['_COOKIE'])
            '_ENV' = (Copy-PhpValue $state.Globals['_ENV'])
            '_SERVER' = (Copy-PhpValue $state.Globals['_SERVER'])
        }
        $defFiltCfg = Resolve-PhpDefaultFilterSettings
        if ($defFiltCfg.Name -cne 'unsafe_raw' -and $defFiltCfg.Name -cne 'raw') {
            $savedDfScript = $state.ScriptName; $savedDfLine = $state.Line
            try {
                $state.ScriptName = 'Unknown'; $state.Line = [long]0
                Write-PhpDiagnostic 8192 'The filter.default ini setting is deprecated'
            } finally {
                $state.ScriptName = $savedDfScript; $state.Line = $savedDfLine
            }
            $applyDefaultToArr = $null
            $applyDefaultToArr = {
                param($arr)
                foreach ($ak in @($arr.Items.Keys)) {
                    $v = $arr.Items[$ak]
                    if (Is-PhpArray $v) {
                        & $applyDefaultToArr $v
                    } else {
                        $fv = Invoke-PhpFilterLeaf $v $defFiltCfg.Id $defFiltCfg.Flags $null $false $null 'filter_input'
                        if ($fv -is [bool]) { $arr.Items[$ak] = To-PhpBytes $(if ($fv) { '1' } else { '' }) }
                        elseif ($null -eq $fv) { $arr.Items[$ak] = [AllPhp.ByteValues.PhpBytes]::Empty }
                        else { $arr.Items[$ak] = To-PhpBytes $fv }
                    }
                }
            }
            foreach ($sgFiltName in @('_GET','_POST','_COOKIE','_REQUEST')) {
                if ($state.Globals.ContainsKey($sgFiltName) -and (Is-PhpArray $state.Globals[$sgFiltName])) {
                    & $applyDefaultToArr $state.Globals[$sgFiltName]
                }
            }
        }
        if(-not$state.Ini.ContainsKey('include_path')-and[IO.Path]::PathSeparator-ceq';'){$state.Ini['include_path']='.;C:\php\pear'}
        if ($state.Ini.ContainsKey('open_basedir') -and -not [string]::IsNullOrWhiteSpace([string]$state.Ini['open_basedir'])) {
            [void](Initialize-PhpOpenBasedir ([string]$state.Ini['open_basedir']) $true)
        }
        foreach($literalWarning in $state.LiteralWarnings) {
            $savedLine=$state.Line
            try{$state.Line=$literalWarning.Line;Write-PhpDiagnostic $literalWarning.Level $literalWarning.Message}
            finally{$state.Line=$savedLine}
        }
        $state.LiteralWarnings.Clear()
        # Load the built-in exception classes up front when the program mentions any of them, so
        # that user classes can extend them.
        foreach ($programToken in $state.Tokens) {
            if ($phpPreludeTriggers.Contains($programToken)) { Ensure-PhpPrelude; break }
        }
        # Same-thread Action delegate: managed reverse-P/Invoke catches exceptions.
        # Older NativeContext hosts retain deferred diagnostics and their prior
        # installed-handler rejection. Do not call an absent optional interface.
        $nativeCallbackInstalled = $false
        if ($null -ne $NativeContext -and
            $null -ne $NativeContext.PSObject.Methods['ClearDiagnosticHandler']) {
            if ($null -ne $NativeContext.PSObject.Methods['SetByteDiagnosticHandler']) {
                $nativeByteDiagnosticAction=[System.Action[long,AllPhp.ByteValues.PhpBytes]] {
                    param([long]$nativeLevel,[AllPhp.ByteValues.PhpBytes]$nativeMessage)
                    Write-PhpDiagnostic $nativeLevel $nativeMessage
                }
                $nativeByteOutputAction=[System.Action[AllPhp.ByteValues.PhpBytes]] {
                    param([AllPhp.ByteValues.PhpBytes]$nativeOutput)
                    Write-PhpBytes $nativeOutput
                }
                $NativeContext.SetByteDiagnosticHandler($nativeByteDiagnosticAction,$nativeByteOutputAction)
                $nativeCallbackInstalled=$true
            } elseif ($null -ne $NativeContext.PSObject.Methods['SetDiagnosticHandler']) {
                $nativeDiagnosticAction=[System.Action[long,string]] {
                    param([long]$nativeLevel,[string]$nativeMessage)
                    Write-PhpDiagnostic $nativeLevel $nativeMessage
                }
                $NativeContext.SetDiagnosticHandler($nativeDiagnosticAction)
                $nativeCallbackInstalled=$true
            }
        }
        try {
            Invoke-PhpSessionStartupInit
            if ($state.Ini.ContainsKey('auto_prepend_file')) {
                $prepIni = ([string]$state.Ini['auto_prepend_file']).Trim()
                if (-not [string]::IsNullOrEmpty($prepIni) -and -not ($prepIni -ieq 'none')) {
                    $prepPwd = Get-PhpSourceDirectory $state.ScriptName
                    if (-not [string]::IsNullOrEmpty($prepPwd)) {
                        $prepIni = $prepIni.Replace('{PWD}', $prepPwd)
                    }
                    [void](Invoke-PhpSourceConstruct ([pscustomobject]@{
                        Kind='source_construct'; Construct='require'
                        Operand=[pscustomobject]@{ Kind='literal'; Value=(To-PhpBytes $prepIni) }
                        Line=[long]0
                    }))
                }
            }

            # Direct top-level declarations are hoisted before execution starts.
            # Conditional and nested declarations remain runtime checks in the functiondef registration path.
            $hoistTypeDecls = [System.Collections.Generic.List[object]]::new()
            foreach ($declaration in $statements) {
                if ($declaration.Kind -ceq 'functiondef') {
                    if (Test-PhpRegisteredPublicFunction $declaration.Name) {
                        Throw-PhpRegisteredFunctionRedeclaration $declaration
                    }
                    if ($state.Functions.ContainsKey($declaration.Name)) {
                        Throw-PhpUserFunctionRedeclaration $declaration
                    }
                    if (-not $declaration.PSObject.Properties['SourcePath'] -or [string]::IsNullOrEmpty([string]$declaration.SourcePath)) {
                        $declaration | Add-Member -NotePropertyName SourcePath -NotePropertyValue ([string]$state.ScriptName) -Force
                    }
                    $state.Functions[$declaration.Name] = $declaration
                    $declaration | Add-Member -NotePropertyName Hoisted -NotePropertyValue $true -Force
                } elseif ($declaration.Kind -in @('interfacedef','traitdef','enumdef','classdef')) {
                    [void]$hoistTypeDecls.Add($declaration)
                }
            }
            if ($hoistTypeDecls.Count -gt 0) {
                $oldHoistLine = $state.Line
                $state['InTypeHoist'] = $true
                try {
                    $hoistProgress = $true
                    while ($hoistProgress) {
                        $hoistProgress = $false
                        for ($hi = 0; $hi -lt $hoistTypeDecls.Count; $hi++) {
                            $decl = $hoistTypeDecls[$hi]
                            if ($decl.PSObject.Properties['Hoisted'] -and [bool]$decl.Hoisted) { continue }
                            if ($state.Classes.ContainsKey($decl.Name) -or
                                $state.Interfaces.ContainsKey($decl.Name) -or
                                $state.Traits.ContainsKey($decl.Name)) {
                                continue
                            }
                            $depsReady = $true
                            if ($decl.Kind -ceq 'interfacedef') {
                                foreach ($p in @($decl.Parents)) {
                                    if (-not $state.Interfaces.ContainsKey($p)) { $depsReady = $false; break }
                                }
                            } elseif ($decl.Kind -ceq 'traitdef') {
                                foreach ($t in @($decl.Traits)) {
                                    if (-not $state.Traits.ContainsKey($t) -or (Test-PhpHasAttrName $state.Traits[$t].Attributes 'Deprecated')) { $depsReady = $false; break }
                                }
                            } elseif ($decl.Kind -ceq 'enumdef') {
                                foreach ($i in @($decl.Interfaces)) {
                                    if (-not $state.Interfaces.ContainsKey($i)) { $depsReady = $false; break }
                                }
                                if ($depsReady) {
                                    foreach ($t in @($decl.Traits)) {
                                        if (-not $state.Traits.ContainsKey($t) -or (Test-PhpHasAttrName $state.Traits[$t].Attributes 'Deprecated')) { $depsReady = $false; break }
                                    }
                                }
                            } elseif ($decl.Kind -ceq 'classdef') {
                                if ($null -ne $decl.Parent -and -not $state.Classes.ContainsKey($decl.Parent)) {
                                    $depsReady = $false
                                }
                                if ($depsReady) {
                                    foreach ($i in @($decl.Interfaces)) {
                                        if (-not $state.Interfaces.ContainsKey($i)) { $depsReady = $false; break }
                                    }
                                }
                                if ($depsReady) {
                                    foreach ($t in @($decl.Traits)) {
                                        if (-not $state.Traits.ContainsKey($t) -or (Test-PhpHasAttrName $state.Traits[$t].Attributes 'Deprecated')) { $depsReady = $false; break }
                                    }
                                }
                                if ($depsReady -and -not [bool]$decl.Abstract) {
                                    foreach ($hoistIfaceName in @($decl.Interfaces)) {
                                        if ($state.Interfaces.ContainsKey($hoistIfaceName)) {
                                            foreach ($ifcH in (Get-PhpInterfaceChain $hoistIfaceName)) {
                                                if ($ifcH.Name -ieq 'Serializable') { $depsReady = $false; break }
                                            }
                                        }
                                        if (-not $depsReady) { break }
                                    }
                                }
                                if ($depsReady -and $null -ne $decl.Parent -and $state.Classes.ContainsKey($decl.Parent)) {
                                    $pHoistMeta = $state.Classes[$decl.Parent]
                                    if ($pHoistMeta.PSObject.Properties['IsInternalPrelude'] -and [bool]$pHoistMeta.IsInternalPrelude) { $depsReady = $false }
                                }
                            }
                            if (-not $depsReady) { continue }
                            if ($decl.PSObject.Properties['Line'] -and $null -ne $decl.Line -and [long]$decl.Line -gt 0) {
                                $state.Line = [long]$decl.Line
                            }
                            $state['PendingHoistWarnings'] = [System.Collections.Generic.List[object]]::new()
                            try {
                                Invoke-PhpStatement $decl
                                $decl | Add-Member -NotePropertyName Hoisted -NotePropertyValue $true -Force
                                if ($state.ContainsKey('PendingHoistWarnings') -and $null -ne $state['PendingHoistWarnings'] -and $state['PendingHoistWarnings'].Count -gt 0) {
                                    foreach ($hw in $state['PendingHoistWarnings']) {
                                        $state.Line = [long]$hw.Line
                                        Write-PhpDiagnostic ([long]$hw.Level) ([string]$hw.Message)
                                    }
                                    $state['PendingHoistWarnings'].Clear()
                                }
                                $hoistProgress = $true
                            } catch {
                                if ($state.ContainsKey('PendingHoistWarnings') -and $null -ne $state['PendingHoistWarnings']) { $state['PendingHoistWarnings'].Clear() }
                                if ($decl.Kind -in @('classdef','enumdef') -and $state.Classes.ContainsKey($decl.Name)) {
                                    [void]$state.Classes.Remove($decl.Name)
                                }
                                if ($decl.Kind -ceq 'interfacedef' -and $state.Interfaces.ContainsKey($decl.Name)) {
                                    [void]$state.Interfaces.Remove($decl.Name)
                                }
                                if ($decl.Kind -ceq 'traitdef' -and $state.Traits.ContainsKey($decl.Name)) {
                                    [void]$state.Traits.Remove($decl.Name)
                                }
                                if ($null -ne $state.SourceCompileDiagnostic) {
                                    $hasTraitInChain = ($decl.Traits.Count -gt 0)
                                    if (-not $hasTraitInChain -and $decl.Kind -ceq 'classdef' -and $null -ne $decl.Parent -and $state.Classes.ContainsKey($decl.Parent)) {
                                        foreach ($pChainC in (Get-PhpClassChain $decl.Parent)) {
                                            if ($pChainC.PSObject.Properties['Traits'] -and $null -ne $pChainC.Traits -and $pChainC.Traits.Count -gt 0) { $hasTraitInChain = $true; break }
                                        }
                                    }
                                    if ($decl.Kind -ceq 'classdef' -and $decl.Interfaces.Count -eq 0 -and -not $hasTraitInChain) {
                                        if ($state.SourceCompileDiagnostic.Message -notlike 'Could not check compatibility between *, because class * is not available') { throw }
                                    }
                                    $state.SourceCompileDiagnostic = $null
                                    if ($isCli -and $CliContext.Contains('CompileError')) { [void]$CliContext.Remove('CompileError') }
                                }
                            }
                        }
                    }
                } finally {
                    $state['InTypeHoist'] = $false
                    $state.Line = $oldHoistLine
                }
                Resolve-PhpDelayedVarianceObligations $false $null
            }

            if ($null -ne $global:AllPolyglotContext -and $global:AllPolyglotContext.ContainsKey('SharedVars')) {
                Sync-PolyglotToPhpState
            }
            if ($isCli -and ($CliContext.Keys -contains 'PolyglotAction')) {
                $pAction = [string]$CliContext['PolyglotAction']
                $pTarget = [string]$CliContext['PolyglotTarget']
                $pArgsList = $CliContext['PolyglotArgs']
                $pInstance = $CliContext['PolyglotInstance']
                $phpArgs = [System.Collections.Generic.List[object]]::new()
                foreach ($a in @($pArgsList)) { [void]$phpArgs.Add((Convert-AllPolyglotValueToPhp $a)) }
                if ($pAction -ceq 'call') {
                    if ($state.Functions.ContainsKey($pTarget)) {
                        $res = Invoke-PhpCallable $state.Functions[$pTarget] ($phpArgs.ToArray()) $null
                        $CliContext['PolyglotResult'] = Convert-PhpValueToAllPolyglot $res
                    } else {
                        $res = Invoke-PhpFunction $pTarget ($phpArgs.ToArray())
                        $CliContext['PolyglotResult'] = Convert-PhpValueToAllPolyglot $res
                    }
                } elseif ($pAction -ceq 'new') {
                    $argNodes = [System.Collections.Generic.List[object]]::new()
                    foreach ($pa in $phpArgs) { [void]$argNodes.Add([pscustomobject]@{Kind='literal'; Value=$pa}) }
                    $obj = Invoke-PhpExpr ([pscustomobject]@{Kind='new'; Name=$pTarget; Args=$argNodes.ToArray()})
                    $CliContext['PolyglotResult'] = Convert-PhpValueToAllPolyglot $obj
                } elseif ($pAction -ceq 'method') {
                    $phpObj = if ($pInstance -is [pscustomobject] -and $pInstance.PSObject.Properties['PhpObject']) { $pInstance.PhpObject } else { $pInstance }
                    foreach ($k in @($pInstance.Items.Keys)) {
                        $kStr = [string]$k
                        $hasProp = if ($phpObj.Props -is [System.Collections.Specialized.OrderedDictionary]) { $phpObj.Props.Contains($kStr) } else { $phpObj.Props.ContainsKey($kStr) }
                        if (-not $hasProp -or -not (Test-PhpPolyglotEqual (Convert-PhpValueToAllPolyglot $phpObj.Props[$kStr]) $pInstance.Items[$k])) {
                            Set-LValue ([pscustomobject]@{ Kind = 'property'; Base = [pscustomobject]@{ Kind = 'literal'; Value = $phpObj }; Name = $kStr; NullSafe = $false }) (Convert-AllPolyglotValueToPhp $pInstance.Items[$k]) '='
                        }
                    }
                    $res = Invoke-PhpMethod $phpObj $pTarget ($phpArgs.ToArray())
                    foreach ($k in @($phpObj.Props.Keys)) { $pInstance.Items[[string]$k] = Convert-PhpValueToAllPolyglot $phpObj.Props[$k] }
                    $CliContext['PolyglotResult'] = Convert-PhpValueToAllPolyglot $res
                } elseif ($pAction -ceq 'get_prop') {
                    $phpObj = if ($pInstance -is [pscustomobject] -and $pInstance.PSObject.Properties['PhpObject']) { $pInstance.PhpObject } else { $pInstance }
                    $res = Get-LValue ([pscustomobject]@{ Kind = 'property'; Base = [pscustomobject]@{ Kind = 'literal'; Value = $phpObj }; Name = $pTarget; NullSafe = $false })
                    foreach ($k in @($phpObj.Props.Keys)) { $pInstance.Items[[string]$k] = Convert-PhpValueToAllPolyglot $phpObj.Props[$k] }
                    $CliContext['PolyglotResult'] = Convert-PhpValueToAllPolyglot $res
                } elseif ($pAction -ceq 'set_prop') {
                    $phpObj = if ($pInstance -is [pscustomobject] -and $pInstance.PSObject.Properties['PhpObject']) { $pInstance.PhpObject } else { $pInstance }
                    $newPhpVal = if ($phpArgs.Count -gt 0) { $phpArgs[0] } else { $null }
                    Set-LValue ([pscustomobject]@{ Kind = 'property'; Base = [pscustomobject]@{ Kind = 'literal'; Value = $phpObj }; Name = $pTarget; NullSafe = $false }) $newPhpVal '='
                    foreach ($k in @($phpObj.Props.Keys)) { $pInstance.Items[[string]$k] = Convert-PhpValueToAllPolyglot $phpObj.Props[$k] }
                    $CliContext['PolyglotResult'] = Convert-PhpValueToAllPolyglot $newPhpVal
                }
                Sync-PhpStateToPolyglot
                return
            }
            if ($state.Ini.ContainsKey('output_handler') -and -not [string]::IsNullOrWhiteSpace([string]$state.Ini['output_handler'])) {
                $iniOh = ([string]$state.Ini['output_handler']).Trim().TrimStart('\')
                if (-not [string]::IsNullOrEmpty($iniOh) -and ($state.Functions.ContainsKey($iniOh) -or $phpBuiltinNames.Contains($iniOh))) {
                    $ohCb = To-PhpBytes $iniOh
                    $ohIdx = [long]$state.OutputBuffers.Count
                    [void]$state.OutputBuffers.Add([pscustomobject]@{
                        Builder=[AllPhp.ByteValues.PhpByteBuilder]::new(); Callback=$ohCb
                        Name=$iniOh; HandlerType=[long]1; HandlerIndex=$ohIdx
                        ChunkSize=[long]0; BufferSize=[long]16384; Flags=[long]112; Started=$false; Disabled=$false
                    })
                }
            }
            if ($state.Ini.ContainsKey('tidy.clean_output')) {
                $tCleanIni = ([string]$state.Ini['tidy.clean_output']).Trim().ToLowerInvariant()
                if ($tCleanIni -in @('1','on','true','yes')) {
                    $ohCbTidy = To-PhpBytes 'ob_tidyhandler'
                    $ohIdxTidy = [long]$state.OutputBuffers.Count
                    [void]$state.OutputBuffers.Add([pscustomobject]@{
                        Builder=[AllPhp.ByteValues.PhpByteBuilder]::new(); Callback=$ohCbTidy
                        Name='ob_tidyhandler'; HandlerType=[long]1; HandlerIndex=$ohIdxTidy
                        ChunkSize=[long]0; BufferSize=[long]16384; Flags=[long]112; Started=$false; Disabled=$false
                    })
                }
            }
            Invoke-PhpStatementList $statements
            if ($null -ne $state -and $state.ContainsKey('PendingOomBytes') -and [long]$state['PendingOomBytes'] -gt 0) {
                Test-PhpPendingOom
            }
            Invoke-PhpHeaderCallbackIfNeeded
            Invoke-PhpShutdownFunctions
            Invoke-PhpObjectDestructors
            if ($state.ContainsKey('Session') -and $null -ne $state['Session'] -and $state['Session'].Status -eq 2) {
                [void](Invoke-PhpSessionFlushWriteClose $true 'PHP Request Shutdown')
            }
            Flush-PhpOutputBuffers
        } catch {
            if ($isCli -and (Test-PhpCliExit $_)) {
                $shutdownCaught = $null
                try { Invoke-PhpShutdownFunctions } catch { $shutdownCaught = $_ }
                $termReason = if ($CliContext.Keys -contains 'TerminationReason') { [string]$CliContext['TerminationReason'] } else { '' }
                $isFatalBailout = ($termReason -in @('user_error','runtime_fatal','compile_error','function_redeclaration','fatal_error')) -or (($CliContext.Keys -contains 'ExitCode') -and [long]$CliContext['ExitCode'] -eq 255 -and $termReason -cne 'exit')
                if ($null -eq $shutdownCaught -and -not $isFatalBailout) {
                    try { Invoke-PhpObjectDestructors } catch { $shutdownCaught = $_ }
                }
                if ($null -eq $shutdownCaught) {
                    if ($state.ContainsKey('Session') -and $null -ne $state['Session'] -and $state['Session'].Status -eq 2) {
                        try { [void](Invoke-PhpSessionFlushWriteClose $true 'PHP Request Shutdown') } catch { $shutdownCaught = $_ }
                    }
                }
                if ($null -eq $shutdownCaught -or (Test-PhpCliExit $shutdownCaught)) {
                    Flush-PhpOutputBuffers
                    return
                }
                $uncaught = Get-PhpThrown $shutdownCaught
                if ($null -eq $uncaught) { throw $shutdownCaught }
            } else {
                $uncaught = Get-PhpThrown $_
            }
            if ($null -ne $uncaught -and $null -ne $state.ExceptionHandler) {
                $maxHandlerHops = 64
                $handlerHops = 0
                while ($null -ne $uncaught -and $null -ne $state.ExceptionHandler -and $handlerHops -lt $maxHandlerHops) {
                    $handlerHops++
                    $handler = $state.ExceptionHandler
                    $state.ExceptionHandler = $null
                    $modBefore = [long]$state.ExceptionHandlerModSeq
                    if ($isCli) {
                        $handlerFailed = $false
                        $prevExHandlerScript = $state.ScriptName
                        $prevExHandlerLine = $state.Line
                        $prevInExHandler = ($state.ContainsKey('InExceptionHandler') -and [bool]$state['InExceptionHandler'])
                        $state.ScriptName = 'Unknown'
                        $state.Line = [long]0
                        $state['InExceptionHandler'] = $true
                        try { [void](Invoke-PhpValueCallable $handler @($uncaught) '' (New-PhpInternalCallPolicy)) }
                        catch
                        {
                            # This callback runs inside the outer handler catch, so
                            # its private exit must be consumed at this boundary.
                            if (Test-PhpCliExit $_) {
                                Flush-PhpOutputBuffers
                                return
                            }
                            $replacement = Get-PhpThrown $_
                            if ($null -eq $replacement) { throw }
                            $uncaught = $replacement
                            $handlerFailed = $true
                        } finally {
                            $state.ScriptName = $prevExHandlerScript
                            $state.Line = $prevExHandlerLine
                            $state['InExceptionHandler'] = $prevInExHandler
                        }
                        if (-not $handlerFailed) {
                            if ([long]$state.ExceptionHandlerModSeq -eq $modBefore) {
                                $state.ExceptionHandler = $handler
                            }
                            if (-not [bool]$state.ShutdownRan) {
                                try {
                                    Invoke-PhpShutdownFunctions
                                    if ($state.ContainsKey('Session') -and $null -ne $state['Session'] -and $state['Session'].Status -eq 2) {
                                        [void](Invoke-PhpSessionFlushWriteClose $true 'PHP Request Shutdown')
                                    }
                                    Flush-PhpOutputBuffers
                                    return
                                } catch {
                                    if (Test-PhpCliExit $_) { Flush-PhpOutputBuffers; return }
                                    $shThrown = Get-PhpThrown $_
                                    if ($null -eq $shThrown) { throw }
                                    $uncaught = $shThrown
                                    continue
                                }
                            }
                            Flush-PhpOutputBuffers
                            return
                        }
                        if ([long]$state.ExceptionHandlerModSeq -eq $modBefore -or $null -eq $state.ExceptionHandler) { break }
                    } else {
                        $prevExHandlerScript = $state.ScriptName
                        $prevExHandlerLine = $state.Line
                        $prevInExHandler = ($state.ContainsKey('InExceptionHandler') -and [bool]$state['InExceptionHandler'])
                        $state.ScriptName = 'Unknown'
                        $state.Line = [long]0
                        $state['InExceptionHandler'] = $true
                        try { [void](Invoke-PhpValueCallable $handler @($uncaught) '' (New-PhpInternalCallPolicy)) }
                        finally {
                            $state.ScriptName = $prevExHandlerScript
                            $state.Line = $prevExHandlerLine
                            $state['InExceptionHandler'] = $prevInExHandler
                        }
                        return
                    }
                }
            }
            if ($isCli -and ($CliContext.Keys -contains 'PolyglotAction')) {
                if ($null -ne $uncaught) {
                    $msgBytes = To-PhpBytes $uncaught.Props['message']
                    $msgText = ''
                    if (-not $msgBytes.TryDecodeUtf8([ref]$msgText)) { $msgText = $msgBytes.ToBase64() }
                    throw ('ALL PHP: Uncaught ' + $uncaught.Class + ': ' + $msgText)
                }
                if (($CliContext.Keys -contains 'CompileError') -and $null -ne $CliContext['CompileError']) {
                    throw ('ALL PHP: ' + $CliContext['CompileError'].Message)
                }
                throw
            }
            if ($null -eq $uncaught -and $isCli -and ($CliContext.Keys -contains 'CompileError') -and $null -ne $CliContext['CompileError']) {
                if ($state.LiteralWarnings.Count -gt 0) {
                    foreach ($literalWarning in $state.LiteralWarnings) {
                        $savedLine = $state.Line
                        try { $state.Line = $literalWarning.Line; Write-PhpDiagnostic $literalWarning.Level $literalWarning.Message }
                        finally { $state.Line = $savedLine }
                    }
                    $state.LiteralWarnings.Clear()
                }
                $ce = $CliContext['CompileError']
                $ceSourceDisp = if ([string]::IsNullOrEmpty([string]$ce.SourcePath)) { 'Unknown' } else { [string]$ce.SourcePath }
                $showCeBt = (Test-PhpFatalBacktraceEnabled) -and -not ($ce.PSObject.Properties['NoFatalBacktrace'] -and [bool]$ce.NoFatalBacktrace) -and $ce.PSObject.Properties['StackTrace'] -and -not [string]::IsNullOrEmpty([string]$ce.StackTrace)
                $ceBtText = if ($showCeBt) { "`nStack trace:`n" + [string]$ce.StackTrace } else { '' }
                if (Test-PhpHtmlErrorsEnabled) {
                    $ceLabel = if ($ce.Type -ceq 'ParseError') { 'Parse error' } else { 'Fatal error' }
                    $htmlOut = "<br />`n<b>" + $ceLabel + "</b>:  " + (Encode-PhpHtmlCompat ([string]$ce.Message)) + ' in <b>' + (Encode-PhpHtmlCompat $ceSourceDisp) + '</b> on line <b>' + $ce.Line + "</b>" + $(if ($showCeBt) { "<br />`n" + (Encode-PhpHtmlCompat $ceBtText.TrimStart("`n")) } else { '' }) + "<br />`n"
                    Write-PhpBytes (To-PhpBytes $htmlOut) $false
                } else {
                    $cePrefix = if ($ce.Type -ceq 'ParseError') { 'Parse error: ' } else { 'Fatal error: ' }
                    Write-PhpBytes (To-PhpBytes ($cePrefix + $ce.Message + ' in ' + $ceSourceDisp + ' on line ' + $ce.Line + $ceBtText + "`n")) $true
                }
                $CliContext['ExitCode'] = [long]255
                $CliContext['Terminated'] = $true
                $CliContext['TerminationReason'] = 'compile_error'
                return
            }
            if ($null -eq $uncaught -or (-not $PhpDiagnostics -and -not $isCli)) { throw }
            if ($isCli -and $state.OutputBuffers.Count -gt 0) {
                Flush-PhpOutputBuffers
            }
            $fatalBuilder=[AllPhp.ByteValues.PhpByteBuilder]::new()
            $useHtmlFatal = Test-PhpHtmlErrorsEnabled
            if ($uncaught.Class -ieq 'ParseError') {
                $pMsg = To-PhpText $uncaught.Props['message']
                $pFile = To-PhpText $uncaught.Props['file']
                if ([string]::IsNullOrEmpty($pFile)) { $pFile = 'Unknown' }
                $pLine = To-PhpText $uncaught.Props['line']
                if ($useHtmlFatal) {
                    $fatalBuilder.AppendUtf8("<br />`n<b>Parse error</b>:  " + (Encode-PhpHtmlCompat $pMsg) + ' in <b>' + (Encode-PhpHtmlCompat $pFile) + '</b> on line <b>' + $pLine + "</b><br />`n")
                } else {
                    $fatalBuilder.AppendUtf8("`nParse error: " + $pMsg + ' in ' + $pFile + ' on line ' + $pLine + "`n")
                }
                Write-PhpBytes ($fatalBuilder.ToPhpBytes()) (-not $useHtmlFatal -and $isCli)
                if ($isCli) {
                    $CliContext['ExitCode'] = [long]255
                    $CliContext['Terminated'] = $true
                    $CliContext['TerminationReason'] = 'uncaught_php_throwable'
                }
                return
            }
            $thrBytes = $null
            $toStrDef = Find-OptionalPhpMethod $uncaught.Class '__toString'
            if ($null -ne $toStrDef) {
                $savedUncaughtScript = $state.ScriptName
                $savedUncaughtLine = $state.Line
                $savedUncaughtNextInt = [bool]$state.NextCallbackInternalFrame
                $state.CallStack.Clear()
                $state.ScriptName = '[no active file]'
                $state.Line = [long]0
                $state.NextCallbackInternalFrame = $true
                try {
                    $toStrOwnerArg = if ($toStrDef.PSObject.Properties['Owner'] -and -not [string]::IsNullOrEmpty([string]$toStrDef.Owner)) { [string]$toStrDef.Owner } else { [string]$uncaught.Class }
                    $thrBytes = To-PhpBytes (Invoke-PhpCallable $toStrDef @() $uncaught $toStrOwnerArg)
                } catch {
                    if ($isCli -and (Test-PhpCliExit $_)) { throw }
                    $toStrErr = Get-PhpThrown $_
                    if ($null -ne $toStrErr) {
                        Remove-PhpCaughtThrown $_
                        $uncaught = $toStrErr
                    }
                    $thrBytes = $null
                } finally {
                    $state.ScriptName = $savedUncaughtScript
                    $state.Line = $savedUncaughtLine
                    $state.NextCallbackInternalFrame = $savedUncaughtNextInt
                }
            }
            if ($null -eq $thrBytes) { $thrBytes = Get-PhpThrowableString $uncaught }
            $thrFileBytes = To-PhpBytes $uncaught.Props['file']
            if ($thrFileBytes.Length -eq 0) { $thrFileBytes = To-PhpBytes 'Unknown' }
            $thrLineBytes = To-PhpBytes $uncaught.Props['line']
            if ($useHtmlFatal) {
                $fatalBuilder.AppendUtf8("<br />`n<b>Fatal error</b>:  Uncaught ")
                $fatalBuilder.Append((ConvertTo-PhpHtmlEscapedBytes $thrBytes))
                $fatalBuilder.AppendUtf8("`n  thrown in <b>")
                $fatalBuilder.Append((ConvertTo-PhpHtmlEscapedBytes $thrFileBytes))
                $fatalBuilder.AppendUtf8('</b> on line <b>')
                $fatalBuilder.Append((ConvertTo-PhpHtmlEscapedBytes $thrLineBytes))
                $fatalBuilder.AppendUtf8("</b><br />`n")
                Write-PhpBytes ($fatalBuilder.ToPhpBytes()) $false
            } else {
                # Same text the PHP CLI writes with display_errors=1 and html_errors=0.
                $diagErrStderr = ($isCli -and $state.Ini.ContainsKey('display_errors') -and ([string]$state.Ini['display_errors']).Trim().ToLowerInvariant() -ceq 'stderr')
                $routeFatalToErr = ($isCli -and ($diagErrStderr -or $state.OutputBuffers.Count -eq 0))
                $mergedCliFatal = ($isCli -and ($CliContext.Keys -contains 'OutputByteStream') -and ($CliContext.Keys -contains 'ErrorByteStream') -and $null -ne $CliContext['OutputByteStream'] -and [object]::ReferenceEquals($CliContext['OutputByteStream'], $CliContext['ErrorByteStream']))
                if (-not $isCli -or $mergedCliFatal) { $fatalBuilder.AppendUtf8("`n") }
                $fatalBuilder.AppendUtf8('Fatal error: Uncaught ')
                $fatalBuilder.Append($thrBytes)
                $fatalBuilder.AppendUtf8("`n  thrown in ")
                $fatalBuilder.Append($thrFileBytes)
                $fatalBuilder.AppendUtf8(' on line ')
                $fatalBuilder.Append($thrLineBytes)
                $fatalBuilder.AppendUtf8("`n")
                Write-PhpBytes ($fatalBuilder.ToPhpBytes()) $routeFatalToErr
            }
            $lastErrMsgBuilder = [AllPhp.ByteValues.PhpByteBuilder]::new()
            $lastErrMsgBuilder.AppendUtf8('Uncaught ')
            $lastErrMsgBuilder.Append($thrBytes)
            $lastErrMsgBuilder.AppendUtf8("`n  thrown")
            $state['LastError'] = @{
                type    = [long]1
                message = $lastErrMsgBuilder.ToPhpBytes()
                file    = $thrFileBytes
                line    = [long](To-PhpInt $uncaught.Props['line'])
            }
            if ($isCli) {
                $CliContext['ExitCode'] = [long]255
                $CliContext['Terminated'] = $true
                $CliContext['TerminationReason'] = 'uncaught_php_throwable'
                if (-not [bool]$state.ShutdownRan) {
                    try {
                        Invoke-PhpShutdownFunctions
                        if (-not [bool]$state.DestructorsRan) {
                            Invoke-PhpObjectDestructors
                        }
                        Flush-PhpOutputBuffers
                    } catch {
                        if (Test-PhpCliExit $_) { Flush-PhpOutputBuffers }
                    }
                } elseif (-not [bool]$state.DestructorsRan) {
                    try {
                        Invoke-PhpObjectDestructors
                        Flush-PhpOutputBuffers
                    } catch {
                        if (Test-PhpCliExit $_) { Flush-PhpOutputBuffers }
                    }
                }
            }
        } finally {
            if ($null -ne $state -and $state.ContainsKey('OpenResources') -and $null -ne $state['OpenResources'] -and $state['OpenResources'].Count -gt 0) {
                $dbCleanupList = [System.Collections.Generic.List[object]]::new()
                foreach ($ro in $state['OpenResources']) {
                    if ($null -eq $ro -or ($ro.PSObject.Properties['IsClosed'] -and [bool]$ro.IsClosed)) { continue }
                    if ($ro.PSObject.Properties['StreamKind'] -and $ro.StreamKind -ceq 'sqlite3_db') {
                        [void]$dbCleanupList.Add($ro)
                        continue
                    }
                    if ($ro.PSObject.Properties['StreamKind'] -and $ro.StreamKind -ceq 'bz2' -and $ro.PSObject.Properties['BzStream'] -and $null -ne $ro.BzStream) {
                        try { [void]$ro.BzStream.Close() } catch {}
                        $ro | Add-Member -NotePropertyName IsClosed -NotePropertyValue $true -Force
                        continue
                    }
                    if ($ro.PSObject.Properties['StreamKind'] -and $ro.StreamKind -ceq 'zip' -and $ro.PSObject.Properties['ZipStream'] -and $null -ne $ro.ZipStream) {
                        try { [void]$ro.ZipStream.Close() } catch {}
                        $ro | Add-Member -NotePropertyName IsClosed -NotePropertyValue $true -Force
                        continue
                    }
                    if ($ro.PSObject.Properties['StreamKind'] -and $ro.StreamKind -ceq 'zip_archive' -and $ro.PSObject.Properties['ZipArchive'] -and $null -ne $ro.ZipArchive) {
                        try { if ($ro.ZipArchive.IsOpen) { [void]$ro.ZipArchive.Close($null, $null) } } catch {}
                        $ro | Add-Member -NotePropertyName IsClosed -NotePropertyValue $true -Force
                        continue
                    }
                    if ($ro.PSObject.Properties['StreamKind'] -and $ro.StreamKind -ceq 'sqlite3_blob' -and $ro.PSObject.Properties['Sqlite3Blob'] -and $null -ne $ro.Sqlite3Blob) {
                        try { [void]$ro.Sqlite3Blob.Close() } catch {}
                        $ro | Add-Member -NotePropertyName IsClosed -NotePropertyValue $true -Force
                        continue
                    }
                    if ($ro.PSObject.Properties['Filters'] -and $null -ne $ro.Filters -and $ro.Filters.Count -gt 0) {
                        try {
                            $endBytes = Invoke-PhpStreamFilterChain $ro ([byte[]]::new(0)) $true 2
                            if ($null -ne $endBytes -and $endBytes.Length -gt 0) {
                                $eResId = if ($ro.PSObject.Properties['ResourceId']) { [long]$ro.ResourceId } else { [long]0 }
                                if ($eResId -eq 2) { Write-PhpBytesDirect ([AllPhp.ByteValues.PhpBytes]::FromBytes($endBytes)) $false }
                                elseif ($eResId -eq 3) { Write-PhpBytesDirect ([AllPhp.ByteValues.PhpBytes]::FromBytes($endBytes)) $true }
                                elseif (-not ($ro.PSObject.Properties['StreamKind'] -and $ro.StreamKind -ceq 'memory')) {
                                    $ep = if ($ro.PSObject.Properties['StreamPath']) { [string]$ro.StreamPath } else { '' }
                                    if (-not [string]::IsNullOrEmpty($ep) -and -not ($ep -cmatch '^data:') -and -not ($ep -cmatch 'php:[\\/]+')) {
                                        $ecp = if ($ro.PSObject.Properties['StreamPos']) { [long]$ro.StreamPos } else { [long]0 }
                                        $efs = [IO.File]::Open($ep, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
                                        try { [void]$efs.Seek($ecp, [IO.SeekOrigin]::Begin); $efs.Write($endBytes, 0, $endBytes.Length) } finally { $efs.Dispose() }
                                    }
                                }
                            }
                        } catch {}
                        $ro | Add-Member -NotePropertyName IsClosed -NotePropertyValue $true -Force
                    }
                }
                foreach ($dro in $dbCleanupList) {
                    if ($dro.PSObject.Properties['Sqlite3Db'] -and $null -ne $dro.Sqlite3Db) {
                        try { $dro.Sqlite3Db.ForceCloseForShutdown() } catch {}
                        $dro.Sqlite3Db = $null
                    }
                    $dro | Add-Member -NotePropertyName IsClosed -NotePropertyValue $true -Force
                }
            }
            if ($null -ne $state -and $state.ContainsKey('UserOpenStreams') -and $null -ne $state['UserOpenStreams'] -and $state['UserOpenStreams'].Count -gt 0) {
                for ($ui = $state['UserOpenStreams'].Count - 1; $ui -ge 0; $ui--) {
                    $uSt = $state['UserOpenStreams'][$ui]
                    if ($null -eq $uSt -or ($uSt.PSObject.Properties['IsClosed'] -and [bool]$uSt.IsClosed)) { continue }
                    $uSt | Add-Member -NotePropertyName IsClosed -NotePropertyValue $true -Force
                    if ($uSt.PSObject.Properties['WrapperObject'] -and $null -ne $uSt.WrapperObject -and $null -ne (Find-OptionalPhpMethod $uSt.WrapperObject.Class 'stream_close')) {
                        try {
                            [void](Invoke-PhpMethod $uSt.WrapperObject 'stream_close' @())
                            Flush-PhpOutputBuffers
                        } catch {}
                    }
                }
                $state['UserOpenStreams'].Clear()
            }
            Dispose-AllPhpFibers
            if ($null -ne $state -and $state.ContainsKey('SpawnedProcesses') -and $null -ne $state['SpawnedProcesses']) {
                foreach ($sp in $state['SpawnedProcesses']) {
                    [AllPhp.ProcessIo.ProcessPipeHelper]::KillProcessTree($sp)
                    try { $sp.Dispose() } catch {}
                }
                $state['SpawnedProcesses'].Clear()
            }
            if ($null -ne $state -and $state.ContainsKey('InitialEnvCwd') -and -not [string]::IsNullOrEmpty([string]$state['InitialEnvCwd'])) {
                try { [Environment]::CurrentDirectory = [string]$state['InitialEnvCwd'] } catch {}
            }
            if ($isCli -and $null -ne $CliContext) {
                if ($null -ne $state -and $state.ContainsKey('SentHeaders') -and $null -ne $state['SentHeaders']) {
                    $CliContext['ResponseHeaders'] = @($state['SentHeaders'])
                }
                if ($null -ne $state -and $state.ContainsKey('HttpResponseCode') -and $null -ne $state['HttpResponseCode']) {
                    $CliContext['HttpResponseCode'] = [int]$state['HttpResponseCode']
                }
            }
            if ($null -ne $global:AllPolyglotContext) {
                try { Sync-PhpStateToPolyglot } catch {}
            }
            if ($nativeCallbackInstalled) { $NativeContext.ClearDiagnosticHandler() }
        }
