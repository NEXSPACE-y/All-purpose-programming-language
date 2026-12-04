        function To-PhpBytes($value) {
            if (Is-PhpRefCell $value) { $value=$value.Value }
            if ($value -is [AllPhp.ByteValues.PhpBytes]) { return $value }
            if ($null -eq $value) { return [AllPhp.ByteValues.PhpBytes]::Empty }
            if ($value -is [string]) { return [AllPhp.ByteValues.PhpBytes]::FromUtf8($value) }
            if ($value -is [bool]) {
                if ($value) { return [AllPhp.ByteValues.PhpBytes]::FromUtf8('1') }
                return [AllPhp.ByteValues.PhpBytes]::Empty
            }
            if ($value -is [long]) {
                return [AllPhp.ByteValues.PhpBytes]::FromUtf8($value.ToString([Globalization.CultureInfo]::InvariantCulture))
            }
            if ($value -is [double]) {
                return [AllPhp.ByteValues.PhpBytes]::FromUtf8((Format-PhpFloat $value (Get-PhpFloatPrecision)))
            }
            if (Is-PhpArray $value) {
                if ($isCli -or $PhpDiagnostics) {
                    Write-PhpDiagnostic 2 'Array to string conversion'
                    return [AllPhp.ByteValues.PhpBytes]::FromUtf8('Array')
                }
                throw 'ALL PHP: Array to string conversion is not supported'
            }
            if ($null -ne $value -and $value -is [pscustomobject] -and $value.PSObject.Properties['IsPhpResource'] -and [bool]$value.IsPhpResource) {
                $rBytesId = if ($value.PSObject.Properties['ResourceId'] -and [long]$value.ResourceId -gt 0) { [long]$value.ResourceId } elseif ($value.PSObject.Properties['Id']) { [long]$value.Id } else { [long]0 }
                return [AllPhp.ByteValues.PhpBytes]::FromUtf8(('Resource id #' + $rBytesId))
            }
            if ($null -ne $value -and $value -is [pscustomobject] -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -in @('closure','first_class_callable')) {
                Throw-PhpError 'Error' 'Object of class Closure could not be converted to string' 'ALL PHP: Object to string conversion is not supported'
            }
            if (Is-PhpObject $value) {
                if (Test-PhpNameEqual ([string]$value.Class) 'GMP') {
                    return [AllPhp.ByteValues.PhpBytes]::FromUtf8([AllPhp.GmpRuntime.PhpGmpOps]::ToBaseString((Get-PhpGmpBigInt $value), 10))
                }
                $magic=Find-OptionalPhpMethod $value.Class '__toString'
                if ($null -ne $magic) {
                    $converted=Invoke-PhpMethod $value '__toString' @()
                    if (Is-PhpStringValue $converted) {
                        return (To-PhpBytes $converted)
                    }
                    $retTypeDisp = if ($null -eq $converted -and $state.ContainsKey('LastCallableReturnedWithExpr') -and -not [bool]$state['LastCallableReturnedWithExpr']) { 'none' } else { Get-PhpBuiltinTypeName $converted }
                    Throw-PhpError 'TypeError' ((Format-PhpClassDisplayName $value.Class) + '::__toString(): Return value must be of type string, ' + $retTypeDisp + ' returned') 'ALL PHP: __toString must return string'
                }
                Throw-PhpError 'Error' ('Object of class ' + (Format-PhpClassDisplayName $value.Class) + ' could not be converted to string') 'ALL PHP: Object to string conversion is not supported'
            }
            throw 'ALL PHP byte migration: unsupported PHP string conversion source'
        }
        function Invoke-PhpHeaderCallbackIfNeeded {
            if ($null -eq $state -or [bool]$state['HeadersSent']) { return }
            $state['HeadersSent'] = $true
            if ($null -ne $state['HeaderCallback'] -and -not [bool]$state['HeaderCallbackRan']) {
                $state['HeaderCallbackRan'] = $true
                $hcb = $state['HeaderCallback']
                $state['HeaderCallback'] = $null
                [void](Invoke-PhpValueCallable $hcb @() 'header_register_callback' (New-PhpInternalCallPolicy))
            }
        }
        function Write-PhpBytesDirect([AllPhp.ByteValues.PhpBytes]$bytes, [bool]$ErrorStream=$false) {
            if (-not $ErrorStream -and $bytes.Length -gt 0) {
                if ($null -ne $state -and -not ($state.ContainsKey('OutputStarted') -and [bool]$state['OutputStarted'])) {
                    $state['OutputStarted'] = $true
                    $state['OutputStartFile'] = [string]$state.ScriptName
                    $state['OutputStartLine'] = [long]$state.Line
                }
                Invoke-PhpHeaderCallbackIfNeeded
            }
            $stream=$null
            if ($isCli) {
                $key=if($ErrorStream){'ErrorByteStream'}else{'OutputByteStream'}
                if ($CliContext.Keys -contains $key) { $stream=$CliContext[$key] }
            }
            if ($null -ne $stream) {
                if ($stream -isnot [IO.Stream] -or -not $stream.CanWrite) {
                    throw 'ALL PHP byte migration: invalid request byte output stream'
                }
                $bytes.WriteTo($stream);$stream.Flush();return
            }
            if (-not $isCli) {
                # Preserve the existing library's valid-text Console capture.
                # Invalid bytes never become replacement text.
                $text=$null
                if ($bytes.TryDecodeUtf8([ref]$text)) {
                    if ($ErrorStream) { [Console]::Error.Write($text) } else { [Console]::Write($text) }
                    return
                }
            }
            $raw=if($ErrorStream){[Console]::OpenStandardError()}else{[Console]::OpenStandardOutput()}
            $bytes.WriteTo($raw);$raw.Flush()
        }
        function Invoke-PhpObHandler($ob, [AllPhp.ByteValues.PhpBytes]$raw, [long]$flags, [string]$caller = '') {
            if ($ob.PSObject.Properties['IsUrlRewriter'] -and [bool]$ob.IsUrlRewriter -and -not ($ob.PSObject.Properties['Disabled'] -and [bool]$ob.Disabled)) {
                return [pscustomobject]@{ Bytes=(Invoke-PhpSessionUrlRewriteBuffer $raw); HadSideOutput=$false }
            }
            if ($null -eq $ob.Callback -or ($ob.PSObject.Properties['Disabled'] -and [bool]$ob.Disabled)) { return $raw }
            $callFlags = $flags
            if (-not $ob.Started) {
                $callFlags = $callFlags -bor [long]1
                $ob.Started = $true
            }
            if ($ob.PSObject.Properties['Flags']) {
                $ob.Flags = ([long]$ob.Flags -bor [long]4096)
            }
            $prevInOb = [bool]$state['InObHandler']
            $prevObCaller = [string]$state['ObActiveCaller']
            $prevSideOut = $state['ObHandlerSideOutput']
            $prevObCb = $state['ActiveObCallback']
            $state['InObHandler'] = $true
            $state['ObActiveCaller'] = $caller
            $state['ObHandlerSideOutput'] = $false
            $state['ActiveObCallback'] = $ob.Callback
            $res = $null
            $handlerErr = $null
            try {
                $res = Invoke-PhpValueCallable $ob.Callback @($raw, $callFlags) '' (New-PhpInternalCallPolicy)
                if ($ob.PSObject.Properties['Flags']) {
                    $ob.Flags = ([long]$ob.Flags -bor [long]16384)
                }
            } catch {
                $ob | Add-Member -NotePropertyName Disabled -NotePropertyValue $true -Force
                if ($ob.PSObject.Properties['Flags']) {
                    $ob.Flags = ([long]$ob.Flags -bor [long]8192)
                }
                $handlerErr = $_
            } finally {
                $hadSideOut = [bool]$state['ObHandlerSideOutput']
                $state['InObHandler'] = $prevInOb
                $state['ObActiveCaller'] = $prevObCaller
                $state['ObHandlerSideOutput'] = $prevSideOut
                $state['ActiveObCallback'] = $prevObCb
            }
            if ($null -ne $handlerErr) { throw $handlerErr }
            $outBytes = if ($res -is [bool] -and -not $res) { $raw } elseif ($null -eq $res) { [AllPhp.ByteValues.PhpBytes]::Empty } else { To-PhpBytes $res }
            return [pscustomobject]@{ Bytes=$outBytes; HadSideOutput=$hadSideOut }
        }
        function Test-PhpObOutputDeprecation($ob, [string]$caller, [bool]$hadSideOutput) {
            if ($hadSideOutput -and -not [string]::IsNullOrEmpty($caller)) {
                $hName = if ($ob.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$ob.Name)) { [string]$ob.Name } else { 'default output handler' }
                Write-PhpDiagnostic 8192 ($caller + '(): Producing output from user output handler ' + $hName + ' is deprecated')
            }
        }
        function Pop-PhpOutputBuffer([bool]$isFlush, [bool]$returnRaw, [string]$caller) {
            if ($null -ne $state -and [bool]$state['InObHandler'] -and -not [string]::IsNullOrEmpty($caller)) {
                Trigger-PhpObReentrantFatal $caller
            }
            if ($null -eq $state -or -not $state.ContainsKey('OutputBuffers') -or $state.OutputBuffers.Count -eq 0) {
                if (-not [string]::IsNullOrEmpty($caller) -and -not $returnRaw) {
                    $verb = if ($isFlush) { 'delete and flush buffer. No buffer to delete or flush' } else { 'delete buffer. No buffer to delete' }
                    Write-PhpDiagnostic 8 ($caller + '(): Failed to ' + $verb)
                }
                return $false
            }
            $idx = $state.OutputBuffers.Count - 1
            $ob = $state.OutputBuffers[$idx]
            $obFlags = if ($ob.PSObject.Properties['Flags']) { [long]$ob.Flags } else { [long]112 }
            $hName = if ($ob.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$ob.Name)) { [string]$ob.Name } else { 'default output handler' }
            $hStatusIdx = if ($ob.PSObject.Properties['HandlerIndex']) { [long]$ob.HandlerIndex } else { [long]0 }
            $raw = $ob.Builder.ToPhpBytes()
            if (-not [string]::IsNullOrEmpty($caller)) {
                if ($isFlush -and (($obFlags -band 32) -eq 0 -or ($obFlags -band 64) -eq 0)) {
                    Write-PhpDiagnostic 8 ($caller + '(): Failed to send buffer of ' + $hName + ' (' + $hStatusIdx + ')')
                    if ($returnRaw) {
                        Write-PhpDiagnostic 8 ($caller + '(): Failed to delete buffer of ' + $hName + ' (' + $hStatusIdx + ')')
                        return $raw
                    }
                    return $false
                }
                if (-not $isFlush -and (($obFlags -band 16) -eq 0 -or ($obFlags -band 64) -eq 0)) {
                    Write-PhpDiagnostic 8 ($caller + '(): Failed to discard buffer of ' + $hName + ' (' + $hStatusIdx + ')')
                    if ($returnRaw) {
                        Write-PhpDiagnostic 8 ($caller + '(): Failed to delete buffer of ' + $hName + ' (' + $hStatusIdx + ')')
                        return $raw
                    }
                    return $false
                }
            }
            $state.OutputBuffers.RemoveAt($idx)
            Free-PhpMemoryAllocation $raw.Length
            $flags = if ($isFlush) { [long](4 -bor 8) } else { [long](2 -bor 8) }
            if ($ob.PSObject.Properties['Disabled'] -and [bool]$ob.Disabled) {
                $outBytes = $raw
                $hadSide = $false
            } else {
                try {
                    $hRes = Invoke-PhpObHandler $ob $raw $flags $caller
                    if ($hRes -is [AllPhp.ByteValues.PhpBytes]) { $outBytes = $hRes; $hadSide = $false }
                    else { $outBytes = $hRes.Bytes; $hadSide = [bool]$hRes.HadSideOutput }
                } catch {
                    if (-not ($isCli -and (Test-PhpCliExit $_)) -and $isFlush) {
                        if ($state.OutputBuffers.Count -gt 0) { $state.OutputBuffers[$state.OutputBuffers.Count - 1].Builder.Append($raw) }
                        else { Write-PhpBytesDirect $raw $false }
                    }
                    throw
                }
            }
            try {
                Test-PhpObOutputDeprecation $ob $caller $hadSide
            } finally {
                if ($isFlush) {
                    if ($state.OutputBuffers.Count -gt 0) { $state.OutputBuffers[$state.OutputBuffers.Count - 1].Builder.Append($outBytes) }
                    else { Write-PhpBytesDirect $outBytes $false }
                }
            }
            if ($returnRaw) { return $raw }
            return $true
        }
        function Flush-PhpOutputBuffers {
            while ($null -ne $state -and $state.ContainsKey('OutputBuffers') -and $state.OutputBuffers.Count -gt 0) {
                $obTop = $state.OutputBuffers[$state.OutputBuffers.Count - 1]
                if ($obTop.PSObject.Properties['Disabled'] -and [bool]$obTop.Disabled) {
                    $state.OutputBuffers.RemoveAt($state.OutputBuffers.Count - 1)
                    $rawRem = $obTop.Builder.ToPhpBytes()
                    Free-PhpMemoryAllocation $rawRem.Length
                    if ($state.OutputBuffers.Count -gt 0) { $state.OutputBuffers[$state.OutputBuffers.Count - 1].Builder.Append($rawRem) }
                    else { Write-PhpBytesDirect $rawRem $false }
                    continue
                }
                [void](Pop-PhpOutputBuffer $true $false '')
            }
        }
        function Release-PhpUnreferencedObjectMetadata($obj, [int]$hid = 0) {
            if ($null -eq $obj) { return }
            if ($hid -eq 0) { $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($obj) }
            [void]$state.TrackedObjects.Remove($obj)
            if ($state.ContainsKey('WeakRefSingletons') -and $state.WeakRefSingletons.ContainsKey($hid)) {
                $wrObj = $state.WeakRefSingletons[$hid]
                $wrObj.WeakTarget = $null
                [void]$state.WeakRefSingletons.Remove($hid)
            }
            if ((Is-PhpObject $obj) -and $obj.Class -ieq 'WeakMap') {
                [void]$state.ActiveWeakMaps.Remove($obj)
                if ($obj.PSObject.Properties['WeakEntries']) { $obj.WeakEntries.Clear() }
            }
            if ($state.ContainsKey('ActiveWeakMaps') -and $state.ActiveWeakMaps.Count -gt 0) {
                foreach ($wm in @($state.ActiveWeakMaps)) {
                    for ($wi = $wm.WeakEntries.Count - 1; $wi -ge 0; $wi--) {
                        if ([object]::ReferenceEquals($wm.WeakEntries[$wi].KeyObj, $obj)) {
                            $wm.WeakEntries.RemoveAt($wi)
                        }
                    }
                }
            }
            Clear-PhpObjectTypedTargetBindings $obj
            if ($obj.PSObject.Properties['Id'] -and [long]$obj.Id -gt 0 -and ((Is-PhpObject $obj) -or ($obj.PSObject.Properties['PhpType'] -and $obj.PhpType -in @('closure','first_class_callable')))) {
                $state.FreeObjectIds.Push([long]$obj.Id)
            }
        }
        function Invoke-PhpShutdownFunctions {
            if ($null -eq $state -or $state.ShutdownRan) { return }
            $state.ShutdownRan = $true
            $prevSdScript = $state.ScriptName
            $prevSdLine = $state.Line
            $state.CallStack.Clear()
            $state.ScriptName = '[no active file]'
            $state.Line = [long]0
            $sdPolicy = New-PhpInternalCallPolicy
            $sdPolicy | Add-Member -NotePropertyName InternalFrame -NotePropertyValue $true -Force
            try {
                while ($state.ShutdownFunctions.Count -gt 0) {
                    $sd = $state.ShutdownFunctions[0]
                    $state.ShutdownFunctions.RemoveAt(0)
                    try { [void](Invoke-PhpValueCallable $sd.Callback $sd.Args 'register_shutdown_function' $sdPolicy $true) }
                    catch {
                        if ($isCli -and (Test-PhpCliExit $_)) { break }
                        throw
                    }
                }
            } finally {
                $state.ScriptName = $prevSdScript
                $state.Line = $prevSdLine
            }
        }
        function Push-PhpGeneratorStateRefs($stack, $genObj) {
            if ($null -eq $genObj -or -not ($genObj.PSObject.Properties['GeneratorState']) -or $null -eq $genObj.GeneratorState) { return }
            $gs = $genObj.GeneratorState
            if ($gs.PSObject.Properties['InitialVars'] -and $null -ne $gs.InitialVars) { foreach ($gv in $gs.InitialVars.Values) { if ($null -ne $gv -and $gv -is [pscustomobject]) { $stack.Push($gv) } } }
            if ($null -ne $gs.Object -and $gs.Object -is [pscustomobject]) { $stack.Push($gs.Object) }
            if ($null -ne $gs.Closure -and $gs.Closure -is [pscustomobject]) { $stack.Push($gs.Closure) }
            if ($null -ne $gs.CurrentValue -and $gs.CurrentValue -is [pscustomobject]) { $stack.Push($gs.CurrentValue) }
            if ($null -ne $gs.CurrentKey -and $gs.CurrentKey -is [pscustomobject]) { $stack.Push($gs.CurrentKey) }
            if ($gs.PSObject.Properties['CurrentRefCell'] -and $null -ne $gs.CurrentRefCell -and $gs.CurrentRefCell -is [pscustomobject]) { $stack.Push($gs.CurrentRefCell) }
            if ($null -ne $gs.ReturnValue -and $gs.ReturnValue -is [pscustomobject]) { $stack.Push($gs.ReturnValue) }
            if ($gs.PSObject.Properties['PassedArgs'] -and $null -ne $gs.PassedArgs) {
                foreach ($pa in $gs.PassedArgs) { if ($null -ne $pa -and $pa -is [pscustomobject]) { $stack.Push($pa) } }
            }
            if ($gs.PSObject.Properties['SentValues'] -and $null -ne $gs.SentValues) {
                foreach ($sv in $gs.SentValues.Values) { if ($null -ne $sv -and $sv -is [pscustomobject]) { $stack.Push($sv) } }
            }
            if ($gs.PSObject.Properties['ThrownExceptions'] -and $null -ne $gs.ThrownExceptions) {
                foreach ($te in $gs.ThrownExceptions.Values) { if ($null -ne $te -and $te -is [pscustomobject]) { $stack.Push($te) } }
            }
            if ($gs.PSObject.Properties['CapturedTryPendings'] -and $null -ne $gs.CapturedTryPendings) {
                foreach ($cv in $gs.CapturedTryPendings.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $stack.Push($cv) } }
            }
            if ($gs.PSObject.Properties['Delegate'] -and $null -ne $gs.Delegate) {
                $del = $gs.Delegate
                if ($del.PSObject.Properties['Gen'] -and $null -ne $del.Gen -and $del.Gen -is [pscustomobject]) { $stack.Push($del.Gen) }
                if ($del.PSObject.Properties['Iter'] -and $null -ne $del.Iter -and $del.Iter -is [pscustomobject]) { $stack.Push($del.Iter) }
                if ($del.PSObject.Properties['ArrayVal'] -and $null -ne $del.ArrayVal -and $del.ArrayVal -is [pscustomobject]) { $stack.Push($del.ArrayVal) }
                if ($del.PSObject.Properties['OrigObject'] -and $null -ne $del.OrigObject -and $del.OrigObject -is [pscustomobject]) { $stack.Push($del.OrigObject) }
            }
            if ($gs.PSObject.Properties['YieldFromResults'] -and $null -ne $gs.YieldFromResults) {
                foreach ($yfr in $gs.YieldFromResults.Values) {
                    if ($null -ne $yfr -and $yfr.PSObject.Properties['Value'] -and $null -ne $yfr.Value -and $yfr.Value -is [pscustomobject]) { $stack.Push($yfr.Value) }
                }
            }
            if ($gs.PSObject.Properties['LiveYieldRefs'] -and $null -ne $gs.LiveYieldRefs) {
                foreach ($lyr in $gs.LiveYieldRefs) { if ($null -ne $lyr -and $lyr -is [pscustomobject]) { $stack.Push($lyr) } }
            }
            if ($gs.PSObject.Properties['CapturedGlobals'] -and $null -ne $gs.CapturedGlobals) {
                foreach ($cgv in $gs.CapturedGlobals.Values) { if ($null -ne $cgv -and $cgv -is [pscustomobject]) { $stack.Push($cgv) } }
            }
        }
        function Push-PhpFiberStateRefs($stack, $fiberObj) {
            if ($null -eq $fiberObj -or -not ($fiberObj.PSObject.Properties['FiberState']) -or $null -eq $fiberObj.FiberState) { return }
            $fs = $fiberObj.FiberState
            if ($null -ne $fs.Callback -and $fs.Callback -is [pscustomobject]) { $stack.Push($fs.Callback) }
            if ($null -ne $fs.ReturnValue -and $fs.ReturnValue -is [pscustomobject]) { $stack.Push($fs.ReturnValue) }
            if (-not [bool]$fs.Terminated -and $null -ne $fs.FiberContext) {
                $fc = $fs.FiberContext
                if ($null -ne $fc.Vars) { foreach ($fv in $fc.Vars.Values) { if ($null -ne $fv -and $fv -is [pscustomobject]) { $stack.Push($fv) } } }
                if ($null -ne $fc.Flow) {
                    if ($fc.Flow.ContainsKey('Value') -and $null -ne $fc.Flow['Value'] -and $fc.Flow['Value'] -is [pscustomobject]) { $stack.Push($fc.Flow['Value']) }
                    if ($fc.Flow.ContainsKey('RefCell') -and $null -ne $fc.Flow['RefCell']) { $stack.Push($fc.Flow['RefCell']) }
                }
                if ($null -ne $fc.ReferenceOwnerFrames) {
                    foreach ($fof in $fc.ReferenceOwnerFrames) {
                        foreach ($fv in $fof.Vars.Values) { if ($null -ne $fv -and $fv -is [pscustomobject]) { $stack.Push($fv) } }
                        if ($null -ne $fof.Flow) {
                            if ($fof.Flow.ContainsKey('Value') -and $null -ne $fof.Flow['Value'] -and $fof.Flow['Value'] -is [pscustomobject]) { $stack.Push($fof.Flow['Value']) }
                            if ($fof.Flow.ContainsKey('RefCell') -and $null -ne $fof.Flow['RefCell']) { $stack.Push($fof.Flow['RefCell']) }
                        }
                    }
                }
                if ($null -ne $fc.ReferenceTemporaryRoots) { foreach ($tr in $fc.ReferenceTemporaryRoots) { if ($null -ne $tr -and $tr -is [pscustomobject]) { $stack.Push($tr) } } }
                if ($null -ne $fc.ActiveGenerator -and $fc.ActiveGenerator.PSObject.Properties['GenObject'] -and $null -ne $fc.ActiveGenerator.GenObject) { $stack.Push($fc.ActiveGenerator.GenObject) }
                if ($null -ne $fc.ActiveClosureStack) { foreach ($ac in $fc.ActiveClosureStack) { if ($null -ne $ac -and $ac -is [pscustomobject]) { $stack.Push($ac) } } }
            }
        }
        function Push-PhpActiveFiberRootContexts($stack, [bool]$protectGcDestructorFibers = $false) {
            if ($null -ne $state.ActiveFiber) { $stack.Push($state.ActiveFiber) }
            if (-not $state.ContainsKey('ActiveFibers') -or $null -eq $state.ActiveFibers) { return }
            foreach ($af in $state.ActiveFibers) {
                if ($null -eq $af -or -not ($af.PSObject.Properties['FiberState']) -or $null -eq $af.FiberState) { continue }
                $afs = $af.FiberState
                if ($protectGcDestructorFibers -and ([bool]$state.GcRunning -or $null -ne $state.ActiveFiber) -and $afs.PSObject.Properties['IsGcDestructorFiber'] -and [bool]$afs.IsGcDestructorFiber -and [bool]$afs.Suspended) {
                    $stack.Push($af)
                }
                if ([bool]$afs.Running -and $null -ne $afs.CallerContext) {
                    $stack.Push($af)
                    $cc = $afs.CallerContext
                    if ($null -ne $cc.Vars) { foreach ($cv in $cc.Vars.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $stack.Push($cv) } } }
                    if ($null -ne $cc.Flow) {
                        if ($cc.Flow.ContainsKey('Value') -and $null -ne $cc.Flow['Value'] -and $cc.Flow['Value'] -is [pscustomobject]) { $stack.Push($cc.Flow['Value']) }
                        if ($cc.Flow.ContainsKey('RefCell') -and $null -ne $cc.Flow['RefCell']) { $stack.Push($cc.Flow['RefCell']) }
                    }
                    if ($null -ne $cc.ReferenceOwnerFrames) {
                        foreach ($cof in $cc.ReferenceOwnerFrames) {
                            foreach ($cv in $cof.Vars.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $stack.Push($cv) } }
                            if ($null -ne $cof.Flow) {
                                if ($cof.Flow.ContainsKey('Value') -and $null -ne $cof.Flow['Value'] -and $cof.Flow['Value'] -is [pscustomobject]) { $stack.Push($cof.Flow['Value']) }
                                if ($cof.Flow.ContainsKey('RefCell') -and $null -ne $cof.Flow['RefCell']) { $stack.Push($cof.Flow['RefCell']) }
                            }
                        }
                    }
                    if ($null -ne $cc.ReferenceTemporaryRoots) { foreach ($tr in $cc.ReferenceTemporaryRoots) { if ($null -ne $tr -and $tr -is [pscustomobject]) { $stack.Push($tr) } } }
                    if ($null -ne $cc.ActiveGenerator -and $cc.ActiveGenerator.PSObject.Properties['GenObject'] -and $null -ne $cc.ActiveGenerator.GenObject) { $stack.Push($cc.ActiveGenerator.GenObject) }
                    if ($null -ne $cc.ActiveClosureStack) { foreach ($ac in $cc.ActiveClosureStack) { if ($null -ne $ac -and $ac -is [pscustomobject]) { $stack.Push($ac) } } }
                }
            }
        }
        function Test-PhpObjectStillReferenced($targetObj, $ignoreArray = $null) {
            $stack = [System.Collections.Generic.Stack[object]]::new()
            $seen = [System.Collections.Generic.HashSet[int]]::new()
            foreach ($v in $state.Vars.Values) { $stack.Push($v) }
            if (-not [object]::ReferenceEquals($state.Globals, $state.Vars)) {
                foreach ($v in $state.Globals.Values) { $stack.Push($v) }
            }
            foreach ($v in $state.FunctionStatics.Values) { $stack.Push($v) }
            if ($null -ne $state.Flow) {
                if ($state.Flow.ContainsKey('Value') -and $null -ne $state.Flow['Value']) { $stack.Push($state.Flow['Value']) }
                if ($state.Flow.ContainsKey('RefCell') -and $null -ne $state.Flow['RefCell']) { $stack.Push($state.Flow['RefCell']) }
            }
            foreach ($ownerFrame in $state.ReferenceOwnerFrames) {
                foreach ($v in $ownerFrame.Vars.Values) { $stack.Push($v) }
                if ($null -ne $ownerFrame.Flow) {
                    if ($ownerFrame.Flow.ContainsKey('Value') -and $null -ne $ownerFrame.Flow['Value']) { $stack.Push($ownerFrame.Flow['Value']) }
                    if ($ownerFrame.Flow.ContainsKey('RefCell') -and $null -ne $ownerFrame.Flow['RefCell']) { $stack.Push($ownerFrame.Flow['RefCell']) }
                }
            }
            foreach ($tr in $state.ReferenceTemporaryRoots) { $stack.Push($tr) }
            if ($null -ne $state.ActiveGenerator -and $state.ActiveGenerator.PSObject.Properties['GenObject'] -and $null -ne $state.ActiveGenerator.GenObject) { $stack.Push($state.ActiveGenerator.GenObject) }
            foreach ($ac in $state.ActiveClosureStack) { $stack.Push($ac) }
            Push-PhpActiveFiberRootContexts $stack
            foreach ($clsDef in $state.Classes.Values) {
                if ($clsDef.PSObject.Properties['StaticValues'] -and $null -ne $clsDef.StaticValues) {
                    foreach ($v in $clsDef.StaticValues.Values) { $stack.Push($v) }
                }
            }
            foreach ($th in $state.ThrownObjects.Values) { $stack.Push($th) }
            if ($null -ne $state.ErrorHandler) { $stack.Push($state.ErrorHandler) }
            foreach ($eh in $state.ErrorHandlerStack) { $stack.Push($eh) }
            if ($null -ne $state.ExceptionHandler) { $stack.Push($state.ExceptionHandler) }
            foreach ($exh in $state.ExceptionHandlerStack) { $stack.Push($exh) }
            foreach ($sf in $state.ShutdownFunctions) { if ($null -ne $sf.Callback) { $stack.Push($sf.Callback) }; foreach ($sa in @($sf.Args)) { $stack.Push($sa) } }
            foreach ($ob in $state.OutputBuffers) { if ($null -ne $ob.Callback) { $stack.Push($ob.Callback) } }
            foreach ($ds in $state.DumpStack) { $stack.Push($ds) }
            $trackedRootChecks = [System.Collections.Generic.Stack[object]]::new()
            $seenTrackedArr = [System.Collections.Generic.HashSet[int]]::new()
            foreach ($tObj in $state.TrackedObjects) {
                if ($null -eq $tObj) { continue }
                if (Is-PhpObject $tObj) {
                    foreach ($pv in $tObj.Props.Values) { if ($null -ne $pv -and $pv -is [pscustomobject]) { $trackedRootChecks.Push($pv) } }
                    if ($tObj.PSObject.Properties['PrivateProps'] -and $null -ne $tObj.PrivateProps) {
                        foreach ($pv in $tObj.PrivateProps.Values) { if ($null -ne $pv -and $pv -is [pscustomobject]) { $trackedRootChecks.Push($pv) } }
                    }
                    if ($tObj.PSObject.Properties['ArrayData'] -and $null -ne $tObj.ArrayData) { $trackedRootChecks.Push($tObj.ArrayData) }
                    if ($tObj.PSObject.Properties['TargetClosure'] -and $null -ne $tObj.TargetClosure) { $trackedRootChecks.Push($tObj.TargetClosure) }
                    if ($tObj.PSObject.Properties['TargetMap'] -and $null -ne $tObj.TargetMap) { $trackedRootChecks.Push($tObj.TargetMap) }
                    if ($tObj.PSObject.Properties['CurrentKey'] -and $null -ne $tObj.CurrentKey) { $trackedRootChecks.Push($tObj.CurrentKey) }
                    if ($tObj.PSObject.Properties['CurrentCell'] -and $null -ne $tObj.CurrentCell) { $trackedRootChecks.Push($tObj.CurrentCell) }
                    if ($tObj.Class -ieq 'WeakMap' -and $tObj.PSObject.Properties['WeakEntries']) {
                        foreach ($we in $tObj.WeakEntries) { $trackedRootChecks.Push($we.ValueCell) }
                    }
                    if ($tObj.PSObject.Properties['GeneratorState'] -and $null -ne $tObj.GeneratorState) {
                        Push-PhpGeneratorStateRefs $trackedRootChecks $tObj
                    }
                    if ($tObj.PSObject.Properties['FiberState'] -and $null -ne $tObj.FiberState) {
                        Push-PhpFiberStateRefs $trackedRootChecks $tObj
                    }
                    if ($tObj.PSObject.Properties['MultiIterList'] -and $null -ne $tObj.MultiIterList) {
                        foreach ($me in $tObj.MultiIterList) {
                            if ($null -ne $me.Iter -and $me.Iter -is [pscustomobject]) { $trackedRootChecks.Push($me.Iter) }
                            if ($null -ne $me.Info -and $me.Info -is [pscustomobject]) { $trackedRootChecks.Push($me.Info) }
                        }
                    }
                    if ($tObj.PSObject.Properties['InnerIterator'] -and $null -ne $tObj.InnerIterator) { $trackedRootChecks.Push($tObj.InnerIterator) }
                    if ($tObj.PSObject.Properties['FilterCallback'] -and $null -ne $tObj.FilterCallback -and $tObj.FilterCallback -is [pscustomobject]) { $trackedRootChecks.Push($tObj.FilterCallback) }
                    if ($tObj.PSObject.Properties['RecIterRoot'] -and $null -ne $tObj.RecIterRoot) { $trackedRootChecks.Push($tObj.RecIterRoot) }
                    if ($tObj.PSObject.Properties['RecIterStack'] -and $null -ne $tObj.RecIterStack) {
                        foreach ($rf in $tObj.RecIterStack) { if ($null -ne $rf -and $null -ne $rf.Iter) { $trackedRootChecks.Push($rf.Iter) } }
                    }
                } elseif ($tObj.PSObject.Properties['PhpType'] -and $tObj.PhpType -in @('closure','first_class_callable')) {
                    if ($null -ne $tObj.BoundThis) { $trackedRootChecks.Push($tObj.BoundThis) }
                    if ($null -ne $tObj.Captures) {
                        foreach ($cv in $tObj.Captures.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $trackedRootChecks.Push($cv) } }
                    }
                }
            }
            foreach ($tArr in $state.TrackedArrays.Values) {
                if ($null -eq $tArr) { continue }
                if ($null -ne $ignoreArray -and [object]::ReferenceEquals($tArr.ReferenceBacking, $ignoreArray.ReferenceBacking)) { continue }
                $trackedRootChecks.Push($tArr)
            }
            while ($trackedRootChecks.Count -gt 0) {
                $tc = $trackedRootChecks.Pop()
                if ($null -eq $tc -or $tc -isnot [pscustomobject]) { continue }
                if (Is-PhpRefCell $tc) { $tc = $tc.Value; if ($null -eq $tc -or $tc -isnot [pscustomobject]) { continue } }
                elseif ($tc.PhpType -ceq 'refargument') { $tc = $tc.Cell.Value; if ($null -eq $tc -or $tc -isnot [pscustomobject]) { continue } }
                if ([object]::ReferenceEquals($tc, $targetObj)) { return $true }
                if (Is-PhpArray $tc) {
                    if ($null -ne $ignoreArray -and [object]::ReferenceEquals($tc.ReferenceBacking, $ignoreArray.ReferenceBacking)) { continue }
                    $tahid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($tc.ReferenceBacking)
                    if ($seenTrackedArr.Add($tahid)) {
                        foreach ($el in $tc.Items.Values) { if ($null -ne $el -and $el -is [pscustomobject]) { $trackedRootChecks.Push($el) } }
                    }
                }
            }
            while ($stack.Count -gt 0) {
                $cur = $stack.Pop()
                if ($null -eq $cur) { continue }
                if (Is-PhpRefCell $cur) { $cur = $cur.Value; if ($null -eq $cur) { continue } }
                if ([object]::ReferenceEquals($cur, $targetObj)) { return $true }
                if (Is-PhpArray $cur) {
                    if ($null -ne $ignoreArray -and [object]::ReferenceEquals($cur.ReferenceBacking, $ignoreArray.ReferenceBacking)) { continue }
                    $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur.ReferenceBacking)
                    if ($seen.Add($hid)) {
                        if ($cur.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $cur.AllPhpBoundThis) { $stack.Push($cur.AllPhpBoundThis) }
                        foreach ($elem in $cur.Items.Values) { $stack.Push($elem) }
                    }
                } elseif (Is-PhpObject $cur) {
                    $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                    if ($seen.Add($hid)) {
                        foreach ($pv in $cur.Props.Values) { $stack.Push($pv) }
                        if ($cur.PSObject.Properties['PrivateProps'] -and $null -ne $cur.PrivateProps) {
                            foreach ($pv in $cur.PrivateProps.Values) { $stack.Push($pv) }
                        }
                        if ($cur.PSObject.Properties['ArrayData'] -and $null -ne $cur.ArrayData) { $stack.Push($cur.ArrayData) }
                        if ($cur.PSObject.Properties['FiberState'] -and $null -ne $cur.FiberState) {
                            Push-PhpFiberStateRefs $stack $cur
                        }
                    }
                } elseif ($cur -is [pscustomobject] -and $cur.PSObject.Properties['PhpType'] -and $cur.PhpType -in @('closure','first_class_callable','forwarded_callable')) {
                    $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                    if ($seen.Add($hid)) {
                        if ($cur.PhpType -ceq 'forwarded_callable') {
                            if ($cur.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $cur.AllPhpBoundThis) { $stack.Push($cur.AllPhpBoundThis) }
                        } else {
                            if ($null -ne $cur.BoundThis) { $stack.Push($cur.BoundThis) }
                            if ($null -ne $cur.Captures) {
                                foreach ($cv in $cur.Captures.Values) { $stack.Push($cv) }
                            }
                        }
                    }
                }
            }
            return $false
        }
        function Invoke-PhpSingleDestructor($obj, [bool]$isShutdown = $false) {
            if ($null -eq $obj -or -not (Is-PhpObject $obj)) { return }
            if ($obj.PSObject.Properties['Destructed'] -and [bool]$obj.Destructed) { return }
            if ($obj.PSObject.Properties['ReplayMutedAlloc'] -and [bool]$obj.ReplayMutedAlloc) {
                $obj | Add-Member -NotePropertyName Destructed -NotePropertyValue $true -Force
                return
            }
            if ($obj.PSObject.Properties['FiberState'] -and $null -ne $obj.FiberState) {
                $obj | Add-Member -NotePropertyName Destructed -NotePropertyValue $true -Force
                Close-PhpFiberOnDestruct $obj $isShutdown
                return
            }
            if ($obj.PSObject.Properties['GeneratorState'] -and $null -ne $obj.GeneratorState) {
                if ([bool]$obj.GeneratorState.Running) { return }
                $obj | Add-Member -NotePropertyName Destructed -NotePropertyValue $true -Force
                Close-PhpGeneratorOnDestruct $obj $isShutdown
                return
            }
            if ($obj.PSObject.Properties['LazyState'] -and $null -ne $obj.LazyState) {
                if ([bool]$obj.LazyState.Initializing) {
                    return
                }
                if (-not [bool]$obj.LazyState.Initialized -or $obj.LazyState.Mode -ceq 'proxy') {
                    $obj | Add-Member -NotePropertyName Destructed -NotePropertyValue $true -Force
                    return
                }
            }
            $dtor = Find-OptionalPhpMethod $obj.Class '__destruct'
            if ($null -eq $dtor) {
                $obj | Add-Member -NotePropertyName Destructed -NotePropertyValue $true -Force
                return
            }
            $obj | Add-Member -NotePropertyName Destructed -NotePropertyValue $true -Force
            if (-not (Test-PhpVisibilityAllowed $dtor.Visibility $dtor.Owner 'method' '__destruct')) {
                $scope = if ([string]::IsNullOrEmpty([string]$state.ClassContext)) { 'global scope' } else { 'scope ' + (Format-PhpClassDisplayName $state.ClassContext) }
                if ($isShutdown) {
                    $oldSn = $state.ScriptName; $oldLn = $state.Line
                    $state.ScriptName = 'Unknown'; $state.Line = [long]0
                    try {
                        Write-PhpDiagnostic 2 ('Call to ' + $dtor.Visibility + ' ' + (Format-PhpClassDisplayName $obj.Class) + '::__destruct() from ' + $scope + ' during shutdown ignored')
                    } finally {
                        $state.ScriptName = $oldSn; $state.Line = $oldLn
                    }
                    return
                }
                Throw-PhpError 'Error' ('Call to ' + $dtor.Visibility + ' ' + (Format-PhpClassDisplayName $obj.Class) + '::__destruct() from ' + $scope) ('ALL PHP: Cannot access ' + $dtor.Visibility + ' member')
            }
            $savedDtorBuiltin = $state.ActiveBuiltinFrame
            $pushedDtorBuiltin = $false
            if ($null -ne $savedDtorBuiltin) {
                [void]$state.CallStack.Add($savedDtorBuiltin)
                $state.ActiveBuiltinFrame = $null
                $pushedDtorBuiltin = $true
            }
            $prevDtorInternal = $state.NextCallbackInternalFrame
            $state.NextCallbackInternalFrame = ($isShutdown -or $pushedDtorBuiltin -or $prevDtorInternal)
            try {
                [void](Invoke-PhpCallable $dtor @() $obj $dtor.Owner $null $false (Get-PhpDirectCallPolicy) 'Only variables should be assigned by reference' $false $obj.Class)
            } finally {
                $state.NextCallbackInternalFrame = $prevDtorInternal
                if ($pushedDtorBuiltin) {
                    if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                    $state.ActiveBuiltinFrame = $savedDtorBuiltin
                }
            }
        }
        function Test-PhpArrayHasExternalRef($targetArr, $visitedSeen = $null) {
            if ($null -eq $targetArr -or -not (Is-PhpArray $targetArr)) { return $true }
            $targetRb = $targetArr.ReferenceBacking
            $stack = [System.Collections.Generic.Stack[object]]::new()
            $seen = [System.Collections.Generic.HashSet[int]]::new()
            foreach ($v in $state.Vars.Values) { $stack.Push($v) }
            if (-not [object]::ReferenceEquals($state.Globals, $state.Vars)) {
                foreach ($v in $state.Globals.Values) { $stack.Push($v) }
            }
            foreach ($v in $state.FunctionStatics.Values) { $stack.Push($v) }
            foreach ($ownerFrame in $state.ReferenceOwnerFrames) {
                foreach ($v in $ownerFrame.Vars.Values) { $stack.Push($v) }
            }
            foreach ($tr in $state.ReferenceTemporaryRoots) { $stack.Push($tr) }
            if ($null -ne $state.ActiveGenerator -and $state.ActiveGenerator.PSObject.Properties['GenObject'] -and $null -ne $state.ActiveGenerator.GenObject) { $stack.Push($state.ActiveGenerator.GenObject) }
            foreach ($ac in $state.ActiveClosureStack) { $stack.Push($ac) }
            Push-PhpActiveFiberRootContexts $stack
            foreach ($clsDef in $state.Classes.Values) {
                if ($clsDef.PSObject.Properties['StaticValues'] -and $null -ne $clsDef.StaticValues) {
                    foreach ($v in $clsDef.StaticValues.Values) { $stack.Push($v) }
                }
            }
            foreach ($tObj in $state.TrackedObjects) { if ($null -ne $tObj) { $stack.Push($tObj) } }
            foreach ($tArr in $state.TrackedArrays.Values) {
                if ($null -ne $tArr -and -not [object]::ReferenceEquals($tArr.ReferenceBacking, $targetRb)) {
                    $stack.Push($tArr)
                }
            }
            while ($stack.Count -gt 0) {
                $cur = $stack.Pop()
                if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue }
                if (Is-PhpRefCell $cur) { $cur = $cur.Value; if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue } }
                elseif ($cur.PhpType -ceq 'refargument') { $cur = $cur.Cell.Value; if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue } }
                if (Is-PhpArray $cur) {
                    if ([object]::ReferenceEquals($cur.ReferenceBacking, $targetRb)) { return $true }
                    $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur.ReferenceBacking)
                    if ($seen.Add($hid)) {
                        if ($cur.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $cur.AllPhpBoundThis) { $stack.Push($cur.AllPhpBoundThis) }
                        foreach ($elem in $cur.Items.Values) { if ($null -ne $elem -and $elem -is [pscustomobject]) { $stack.Push($elem) } }
                    }
                } elseif (Is-PhpObject $cur) {
                    $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                    if ($seen.Add($hid)) {
                        foreach ($pv in $cur.Props.Values) { if ($null -ne $pv -and $pv -is [pscustomobject]) { $stack.Push($pv) } }
                        if ($cur.PSObject.Properties['PrivateProps'] -and $null -ne $cur.PrivateProps) {
                            foreach ($pv in $cur.PrivateProps.Values) { if ($null -ne $pv -and $pv -is [pscustomobject]) { $stack.Push($pv) } }
                        }
                        if ($cur.PSObject.Properties['ArrayData'] -and $null -ne $cur.ArrayData) { $stack.Push($cur.ArrayData) }
                        if ($cur.PSObject.Properties['FiberState'] -and $null -ne $cur.FiberState) { Push-PhpFiberStateRefs $stack $cur }
                    }
                } elseif ($cur.PhpType -in @('closure','first_class_callable','forwarded_callable')) {
                    $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                    if ($seen.Add($hid)) {
                        if ($cur.PhpType -ceq 'forwarded_callable') {
                            if ($cur.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $cur.AllPhpBoundThis) { $stack.Push($cur.AllPhpBoundThis) }
                        } else {
                            if ($null -ne $cur.BoundThis) { $stack.Push($cur.BoundThis) }
                            if ($null -ne $cur.Captures) {
                                foreach ($cv in $cur.Captures.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $stack.Push($cv) } }
                            }
                        }
                    }
                }
            }
            return $false
        }
        function Try-PhpDestructUnsetValue($removedVal, $seenCleanup = $null) {
            if ($null -eq $removedVal) { return }
            if (-not [bool]$state['HasDestructibleTracked']) { return }
            if (Is-PhpRefCell $removedVal) { return }
            if (Is-PhpArray $removedVal) {
                $rbHid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($removedVal.ReferenceBacking)
                if ($null -eq $seenCleanup) { $seenCleanup = [System.Collections.Generic.HashSet[int]]::new() }
                if (-not $seenCleanup.Add($rbHid)) { return }
                $hasObjElem = $false
                foreach ($el in $removedVal.Items.Values) {
                    if ($null -ne $el -and ((Is-PhpObject $el) -or (Is-PhpArray $el))) { $hasObjElem = $true; break }
                }
                if (-not $hasObjElem) { return }
                if (Test-PhpArrayHasExternalRef $removedVal) { return }
                # Check if array contains any direct/indirect reference back to itself before tearing down
                $hasSelfRef = $false
                $chkSt = [System.Collections.Generic.Stack[object]]::new()
                $chkSeen = [System.Collections.Generic.HashSet[int]]::new()
                foreach ($el in $removedVal.Items.Values) { if ($null -ne $el -and $el -is [pscustomobject]) { $chkSt.Push($el) } }
                while ($chkSt.Count -gt 0) {
                    $ce = $chkSt.Pop()
                    if ($null -eq $ce -or $ce -isnot [pscustomobject]) { continue }
                    if (Is-PhpRefCell $ce) { $ce = $ce.Value; if ($null -eq $ce -or $ce -isnot [pscustomobject]) { continue } }
                    if (Is-PhpArray $ce) {
                        if ([object]::ReferenceEquals($ce.ReferenceBacking, $removedVal.ReferenceBacking)) { $hasSelfRef = $true; break }
                        $chid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($ce.ReferenceBacking)
                        if ($chkSeen.Add($chid)) {
                            foreach ($sel in $ce.Items.Values) { if ($null -ne $sel -and $sel -is [pscustomobject]) { $chkSt.Push($sel) } }
                        }
                    }
                }
                if ($hasSelfRef) { return }
                if ($state.TrackedArrays.ContainsKey($rbHid)) { [void]$state.TrackedArrays.Remove($rbHid) }
                $elSnapshots = @($removedVal.Items.Values)
                $unsetArrTempRoot = $state.ReferenceTemporaryRoots.Count
                $unsetSlotIndices = [System.Collections.Generic.List[int]]::new()
                foreach ($elInit in $elSnapshots) {
                    if ($null -ne $elInit -and $elInit -is [pscustomobject]) {
                        $sIdx = $state.ReferenceTemporaryRoots.Count
                        [void]$state.ReferenceTemporaryRoots.Add($elInit)
                        [void]$unsetSlotIndices.Add($sIdx)
                    } else {
                        [void]$unsetSlotIndices.Add(-1)
                    }
                }
                $unsetChainEx = $null
                try {
                    for ($ei = 0; $ei -lt $elSnapshots.Count; $ei++) {
                        $el = $elSnapshots[$ei]
                        $uSlot = $unsetSlotIndices[$ei]
                        if ($uSlot -ge 0 -and $uSlot -lt $state.ReferenceTemporaryRoots.Count) {
                            $state.ReferenceTemporaryRoots[$uSlot] = $null
                        }
                        if ($null -ne $el -and $el -is [pscustomobject]) {
                            try {
                                if (Is-PhpObject $el) {
                                    $hasFiberEl = ($el.PSObject.Properties['FiberState'] -and $null -ne $el.FiberState)
                                    $hasGenEl = (Test-PhpGeneratorNeedsDestruct $el)
                                    $elDestructed = ($el.PSObject.Properties['Destructed'] -and [bool]$el.Destructed)
                                    $elHasDtor = ($hasFiberEl -or $hasGenEl -or $null -ne (Find-OptionalPhpMethod $el.Class '__destruct'))
                                    $elHid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($el)
                                    $elHasWeakOrTracked = (($state.ContainsKey('WeakRefSingletons') -and $state.WeakRefSingletons.ContainsKey($elHid)) -or $state.TrackedObjects.Contains($el))
                                    if ((($elHasDtor -and -not $elDestructed) -or ($elDestructed -and $elHasWeakOrTracked)) -and -not (Test-PhpObjectStillReferenced $el $removedVal)) {
                                        if (-not $elDestructed) {
                                            Invoke-PhpSingleDestructor $el $false
                                        }
                                        if ($el.PSObject.Properties['Destructed'] -and [bool]$el.Destructed -and -not (Test-PhpObjectHasExternalRoots $el)) {
                                            Release-PhpUnreferencedObjectMetadata $el $elHid
                                        }
                                    }
                                } elseif (Is-PhpArray $el) {
                                    Try-PhpDestructUnsetValue $el $seenCleanup
                                }
                            } catch {
                                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                                $exObj = Get-PhpThrown $_
                                if ($null -eq $exObj) { throw }
                                Remove-PhpCaughtThrown $_
                                if ($null -eq $unsetChainEx) {
                                    $unsetChainEx = $exObj
                                } else {
                                    Link-PhpExceptionPrevious $exObj $unsetChainEx
                                    $unsetChainEx = $exObj
                                }
                            }
                        }
                    }
                } finally {
                    Remove-PhpReferenceTemporaryRoots $unsetArrTempRoot
                }
                if ($null -ne $unsetChainEx) {
                    Throw-PhpObject $unsetChainEx
                }
                return
            }
            if (-not (Is-PhpObject $removedVal)) { return }
            $remDestructed = ($removedVal.PSObject.Properties['Destructed'] -and [bool]$removedVal.Destructed)
            $rhid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($removedVal)
            $remHasWeakOrTracked = (($state.ContainsKey('WeakRefSingletons') -and $state.WeakRefSingletons.ContainsKey($rhid)) -or $state.TrackedObjects.Contains($removedVal))
            if ($remDestructed -and -not $remHasWeakOrTracked) { return }
            $hasFiberState = ($removedVal.PSObject.Properties['FiberState'] -and $null -ne $removedVal.FiberState)
            $hasGenState = Test-PhpGeneratorNeedsDestruct $removedVal
            $remHasDtor = ($hasFiberState -or $hasGenState -or $null -ne (Find-OptionalPhpMethod $removedVal.Class '__destruct'))
            if (-not $remDestructed -and -not $remHasDtor) { return }
            if (-not (Test-PhpObjectStillReferenced $removedVal)) {
                if (-not $remDestructed) {
                    Invoke-PhpSingleDestructor $removedVal $false
                }
                if ($removedVal.PSObject.Properties['Destructed'] -and [bool]$removedVal.Destructed -and -not (Test-PhpObjectHasExternalRoots $removedVal)) {
                    Release-PhpUnreferencedObjectMetadata $removedVal $rhid
                }
            }
        }
        function Invoke-PhpObjectDestructors {
            if ($null -eq $state -or -not $state.ContainsKey('LiveObjects') -or $state.DestructorsRan) { return }
            $state['InShutdownDestructors'] = $true
            try {
            $chainEx = $null
            if ($state.TrackedObjects.Count -gt 0) {
                try {
                    $state.Flow['Value'] = $null
                    $state.Flow['RefCell'] = $null
                    Reclaim-PhpUnreachableObjects $null $null $false $false $false $true
                } catch {
                    if ($isCli -and (Test-PhpCliExit $_)) { $state.DestructorsRan = $true; return }
                    $initDtorEx = Get-PhpThrown $_
                    if ($null -eq $initDtorEx) { throw }
                    Remove-PhpCaughtThrown $_
                    $chainEx = $initDtorEx
                }
            }
            $state.DestructorsRan = $true
            for ($di = 0; $di -lt $state.LiveObjects.Count; $di++) {
                $obj = $state.LiveObjects[$di]
                if ($null -eq $obj -or ($obj.PSObject.Properties['Destructed'] -and [bool]$obj.Destructed)) { continue }
                $isFiberObj = ($obj.PSObject.Properties['FiberState'] -and $null -ne $obj.FiberState)
                if ($null -ne $chainEx -and -not $isFiberObj) { continue }
                try {
                    Invoke-PhpSingleDestructor $obj $true
                } catch {
                    if ($isCli -and (Test-PhpCliExit $_)) { break }
                    $exObj = Get-PhpThrown $_
                    if ($null -eq $exObj) { throw }
                    Remove-PhpCaughtThrown $_
                    if ($null -eq $chainEx) {
                        $chainEx = $exObj
                    } else {
                        Link-PhpExceptionPrevious $exObj $chainEx
                        $chainEx = $exObj
                    }
                }
            }
            if ($null -ne $chainEx) {
                Throw-PhpObject $chainEx
            }
            } finally {
                $state['InShutdownDestructors'] = $false
            }
        }
        function Register-PhpTrackedArray($arr) {
            if ($null -eq $state -or -not (Is-PhpArray $arr)) { return }
            if ($state.ContainsKey('ParsingInternalPrelude') -and [bool]$state.ParsingInternalPrelude) { return }
            $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($arr.ReferenceBacking)
            if (-not $state.TrackedArrays.ContainsKey($hid)) {
                $state.TrackedArrays[$hid] = $arr
            }
        }
        function Add-PhpGcPossibleRoot($val) {
            if ($null -eq $state -or $null -eq $val -or $val -isnot [pscustomobject]) { return }
            if ($state.ContainsKey('ParsingInternalPrelude') -and [bool]$state.ParsingInternalPrelude) { return }
            $pt = $val.PhpType
            if ($pt -ceq 'refcell') {
                $val = $val.Value
                if ($null -eq $val -or $val -isnot [pscustomobject]) { return }
                $pt = $val.PhpType
            } elseif ($pt -ceq 'refargument') {
                $val = $val.Cell.Value
                if ($null -eq $val -or $val -isnot [pscustomobject]) { return }
                $pt = $val.PhpType
            }
            if ($pt -ceq 'array') {
                $ahid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($val.ReferenceBacking)
                if (-not $state.TrackedArrays.ContainsKey($ahid)) { return }
                if ($state.GcPossibleRootSet.Add($ahid)) {
                    [void]$state.GcPossibleRoots.Add($val)
                }
                return
            }
            if ($pt -ceq 'object') {
                $cls = [string]$val.Class
                if ($cls -ieq 'WeakReference') { return }
            } elseif ($pt -ceq 'closure') {
                if (($null -eq $val.Captures -or $val.Captures.Count -eq 0) -and $null -eq $val.BoundThis) { return }
            } elseif ($pt -cne 'first_class_callable') {
                return
            }
            $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($val)
            if ($state.GcPossibleRootSet.Add($hid)) {
                [void]$state.GcPossibleRoots.Add($val)
            }
        }
        function Get-PhpCycleArrayGarbage($deadObjByHid, $deadArrByHid, [bool]$FindReverseTails = $false) {
            $uInDeg = [System.Collections.Generic.Dictionary[string,int]]::new([System.StringComparer]::Ordinal)
            $uOut = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
            foreach ($oh in $deadObjByHid.Keys) {
                $k = 'O:' + $oh
                $uInDeg[$k] = 0
                $uOut[$k] = [System.Collections.Generic.List[string]]::new()
            }
            foreach ($ah in $deadArrByHid.Keys) {
                $k = 'A:' + $ah
                $uInDeg[$k] = 0
                $uOut[$k] = [System.Collections.Generic.List[string]]::new()
            }
            $seenTmpA = [System.Collections.Generic.HashSet[int]]::new()
            $walk = [System.Collections.Generic.Stack[object]]::new()
            foreach ($oh in $deadObjByHid.Keys) {
                $sObj = $deadObjByHid[$oh]
                $k = 'O:' + $oh
                $edges = $uOut[$k]
                $seenTmpA.Clear()
                if ($sObj.PhpType -ceq 'object') {
                    foreach ($pv in $sObj.Props.Values) { if ($null -ne $pv -and $pv -is [pscustomobject]) { $walk.Push($pv) } }
                    if ($null -ne $sObj.PrivateProps -and $sObj.PrivateProps.Count -gt 0) {
                        foreach ($pv in $sObj.PrivateProps.Values) { if ($null -ne $pv -and $pv -is [pscustomobject]) { $walk.Push($pv) } }
                    }
                    if ($sObj.PSObject.Properties['ArrayData'] -and $null -ne $sObj.ArrayData) { $walk.Push($sObj.ArrayData) }
                    if ($sObj.PSObject.Properties['TargetClosure'] -and $null -ne $sObj.TargetClosure) { $walk.Push($sObj.TargetClosure) }
                    if ($sObj.PSObject.Properties['TargetMap'] -and $null -ne $sObj.TargetMap) { $walk.Push($sObj.TargetMap) }
                    if ($sObj.PSObject.Properties['CurrentKey'] -and $null -ne $sObj.CurrentKey) { $walk.Push($sObj.CurrentKey) }
                    if ($sObj.PSObject.Properties['CurrentCell'] -and $null -ne $sObj.CurrentCell) { $walk.Push($sObj.CurrentCell) }
                    if ($sObj.Class -ieq 'WeakMap' -and $sObj.PSObject.Properties['WeakEntries']) {
                        foreach ($we in $sObj.WeakEntries) { $walk.Push($we.ValueCell) }
                    }
                    if ($sObj.PSObject.Properties['LazyState'] -and $null -ne $sObj.LazyState) {
                        if ($null -ne $sObj.LazyState.Initializer -and $sObj.LazyState.Initializer -is [pscustomobject]) { $walk.Push($sObj.LazyState.Initializer) }
                        if ($null -ne $sObj.LazyState.RealInstance -and $sObj.LazyState.RealInstance -is [pscustomobject]) { $walk.Push($sObj.LazyState.RealInstance) }
                    }
                    if ($sObj.PSObject.Properties['GeneratorState'] -and $null -ne $sObj.GeneratorState) {
                        Push-PhpGeneratorStateRefs $walk $sObj
                    }
                    if ($sObj.PSObject.Properties['FiberState'] -and $null -ne $sObj.FiberState) { Push-PhpFiberStateRefs $walk $sObj }
                    if ($sObj.PSObject.Properties['MultiIterList'] -and $null -ne $sObj.MultiIterList) {
                        foreach ($me in $sObj.MultiIterList) {
                            if ($null -ne $me.Iter -and $me.Iter -is [pscustomobject]) { $walk.Push($me.Iter) }
                            if ($null -ne $me.Info -and $me.Info -is [pscustomobject]) { $walk.Push($me.Info) }
                        }
                    }
                } else {
                    if ($null -ne $sObj.BoundThis) { $walk.Push($sObj.BoundThis) }
                    if ($null -ne $sObj.Captures) {
                        foreach ($cv in $sObj.Captures.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $walk.Push($cv) } }
                    }
                }
                while ($walk.Count -gt 0) {
                    $sc = $walk.Pop()
                    if ($null -eq $sc -or $sc -isnot [pscustomobject]) { continue }
                    $spt = $sc.PhpType
                    if ($spt -ceq 'refcell') { $sc = $sc.Value; if ($null -eq $sc -or $sc -isnot [pscustomobject]) { continue }; $spt = $sc.PhpType }
                    elseif ($spt -ceq 'refargument') { $sc = $sc.Cell.Value; if ($null -eq $sc -or $sc -isnot [pscustomobject]) { continue }; $spt = $sc.PhpType }
                    if ($spt -ceq 'array') {
                        $sahid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($sc.ReferenceBacking)
                        $ak = 'A:' + $sahid
                        if ($uInDeg.ContainsKey($ak)) {
                            [void]$edges.Add($ak)
                            $uInDeg[$ak] = $uInDeg[$ak] + 1
                        } elseif ($seenTmpA.Add($sahid)) {
                            foreach ($sel in $sc.Items.Values) { if ($null -ne $sel -and $sel -is [pscustomobject]) { $walk.Push($sel) } }
                        }
                    } elseif ($spt -ceq 'object' -or $spt -ceq 'closure' -or $spt -ceq 'first_class_callable') {
                        $thid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($sc)
                        $ok = 'O:' + $thid
                        if ($uInDeg.ContainsKey($ok)) {
                            [void]$edges.Add($ok)
                            $uInDeg[$ok] = $uInDeg[$ok] + 1
                        } elseif ($spt -ceq 'closure' -or $spt -ceq 'first_class_callable') {
                            if ($seenTmpA.Add($thid)) {
                                if ($null -ne $sc.BoundThis) { $walk.Push($sc.BoundThis) }
                                if ($null -ne $sc.Captures) { foreach ($cv in $sc.Captures.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $walk.Push($cv) } } }
                            }
                        }
                    }
                }
            }
            foreach ($ah in $deadArrByHid.Keys) {
                $sArr = $deadArrByHid[$ah]
                $k = 'A:' + $ah
                $edges = $uOut[$k]
                $seenTmpA.Clear()
                foreach ($sel in $sArr.Items.Values) {
                    if ($null -ne $sel -and $sel -is [pscustomobject]) { $walk.Push($sel) }
                }
                while ($walk.Count -gt 0) {
                    $sc = $walk.Pop()
                    if ($null -eq $sc -or $sc -isnot [pscustomobject]) { continue }
                    $spt = $sc.PhpType
                    if ($spt -ceq 'refcell') { $sc = $sc.Value; if ($null -eq $sc -or $sc -isnot [pscustomobject]) { continue }; $spt = $sc.PhpType }
                    elseif ($spt -ceq 'refargument') { $sc = $sc.Cell.Value; if ($null -eq $sc -or $sc -isnot [pscustomobject]) { continue }; $spt = $sc.PhpType }
                    if ($spt -ceq 'array') {
                        $sahid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($sc.ReferenceBacking)
                        $ak = 'A:' + $sahid
                        if ($uInDeg.ContainsKey($ak)) {
                            [void]$edges.Add($ak)
                            $uInDeg[$ak] = $uInDeg[$ak] + 1
                        } elseif ($seenTmpA.Add($sahid)) {
                            foreach ($sel in $sc.Items.Values) { if ($null -ne $sel -and $sel -is [pscustomobject]) { $walk.Push($sel) } }
                        }
                    } elseif ($spt -ceq 'object' -or $spt -ceq 'closure' -or $spt -ceq 'first_class_callable') {
                        $thid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($sc)
                        $ok = 'O:' + $thid
                        if ($uInDeg.ContainsKey($ok)) {
                            [void]$edges.Add($ok)
                            $uInDeg[$ok] = $uInDeg[$ok] + 1
                        } elseif ($spt -ceq 'closure' -or $spt -ceq 'first_class_callable') {
                            if ($seenTmpA.Add($thid)) {
                                if ($null -ne $sc.BoundThis) { $walk.Push($sc.BoundThis) }
                                if ($null -ne $sc.Captures) { foreach ($cv in $sc.Captures.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $walk.Push($cv) } } }
                            }
                        }
                    }
                }
            }
            if ($FindReverseTails) {
                $uOutDeg = [System.Collections.Generic.Dictionary[string,int]]::new([System.StringComparer]::Ordinal)
                $uRev = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                foreach ($nk in $uOut.Keys) {
                    $uOutDeg[$nk] = 0
                    $uRev[$nk] = [System.Collections.Generic.List[string]]::new()
                }
                foreach ($nk in $uOut.Keys) {
                    $elist = $uOut[$nk]
                    $uOutDeg[$nk] = $elist.Count
                    foreach ($dstK in $elist) {
                        [void]$uRev[$dstK].Add($nk)
                    }
                }
                $rq = [System.Collections.Generic.Queue[string]]::new()
                $tailRemoved = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                foreach ($kv in $uOutDeg.GetEnumerator()) {
                    if ($kv.Value -le 0) { $rq.Enqueue($kv.Key) }
                }
                while ($rq.Count -gt 0) {
                    $curK = $rq.Dequeue()
                    if (-not $tailRemoved.Add($curK)) { continue }
                    foreach ($srcK in $uRev[$curK]) {
                        $nv = $uOutDeg[$srcK] - 1
                        $uOutDeg[$srcK] = $nv
                        if ($nv -le 0 -and -not $tailRemoved.Contains($srcK)) {
                            $rq.Enqueue($srcK)
                        }
                    }
                }
                return ,$tailRemoved
            }
            $q = [System.Collections.Generic.Queue[string]]::new()
            $removed = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            foreach ($kv in $uInDeg.GetEnumerator()) {
                if ($kv.Value -le 0) { $q.Enqueue($kv.Key) }
            }
            while ($q.Count -gt 0) {
                $curK = $q.Dequeue()
                if (-not $removed.Add($curK)) { continue }
                foreach ($nxt in $uOut[$curK]) {
                    $nv = $uInDeg[$nxt] - 1
                    $uInDeg[$nxt] = $nv
                    if ($nv -le 0 -and -not $removed.Contains($nxt)) {
                        $q.Enqueue($nxt)
                    }
                }
            }
            return ,$removed
        }
        function Add-PhpGcRootReleaseCount($val, [int]$depth = 0) {
            if ($null -eq $state -or -not [bool]$state.GcEnabled) { return }
            if ($null -eq $val -or $depth -gt 2 -or $val -isnot [pscustomobject]) { return }
            $pt = $val.PhpType
            if ($pt -ceq 'refcell') {
                $val = $val.Value
                if ($null -eq $val -or $val -isnot [pscustomobject]) { return }
                $pt = $val.PhpType
            } elseif ($pt -ceq 'refargument') {
                $val = $val.Cell.Value
                if ($null -eq $val -or $val -isnot [pscustomobject]) { return }
                $pt = $val.PhpType
            }
            if ($pt -ceq 'array') {
                [long]$bufCnt = [long]$state['GcRootBufferCount'] + 1
                if ($bufCnt -lt 10000) {
                    foreach ($av in $val.Items.Values) {
                        if ($av -is [pscustomobject]) {
                            $bufCnt++
                            if ($bufCnt -ge 10000) { break }
                            if ($depth -lt 1 -and $av.PhpType -ceq 'array') {
                                $state['GcRootBufferCount'] = $bufCnt
                                Add-PhpGcRootReleaseCount $av ($depth + 1)
                                $bufCnt = [long]$state['GcRootBufferCount']
                                if ($bufCnt -ge 10000) { break }
                            }
                        }
                    }
                }
                $state['GcRootBufferCount'] = $bufCnt
            } elseif ($pt -ceq 'closure' -or $pt -ceq 'first_class_callable') {
                $state['GcRootBufferCount'] = [long]$state['GcRootBufferCount'] + 1
                if ($depth -eq 0 -and $null -ne $val.Captures -and $val.Captures.Count -gt 0) {
                    foreach ($cv in $val.Captures.Values) {
                        if ($cv -is [pscustomobject]) {
                            Add-PhpGcRootReleaseCount $cv 1
                        }
                    }
                }
            } elseif ($pt -ceq 'object') {
                $state['GcRootBufferCount'] = [long]$state['GcRootBufferCount'] + 1
            }
        }
        function Update-PhpHasDestructibleTracked {
            if ($null -eq $state -or -not $state.ContainsKey('TrackedObjects')) { return }
            $hasD = $false
            $updDtorCache = [System.Collections.Generic.Dictionary[string,bool]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($to in $state.TrackedObjects) {
                if ($null -eq $to) { continue }
                if (Is-PhpObject $to) {
                    if ($to.Class -ceq 'stdClass') { continue }
                    $destr = ($to.PSObject.Properties['Destructed'] -and [bool]$to.Destructed)
                    if ($destr) { continue }
                    $isLiveFiber = ($to.PSObject.Properties['FiberState'] -and $null -ne $to.FiberState -and [bool]$to.FiberState.Suspended)
                    if ($isLiveFiber) { $hasD = $true; break }
                    $isLiveGen = Test-PhpGeneratorNeedsDestruct $to
                    if ($isLiveGen) { $hasD = $true; break }
                    $clsKey = [string]$to.Class
                    $hasClsDtor = $false
                    if (-not $updDtorCache.TryGetValue($clsKey, [ref]$hasClsDtor)) {
                        $hasClsDtor = ($null -ne (Find-OptionalPhpMethod $clsKey '__destruct'))
                        $updDtorCache[$clsKey] = $hasClsDtor
                    }
                    if ($hasClsDtor) {
                        $hasD = $true; break
                    }
                }
            }
            if (-not $hasD -and (($state.ContainsKey('WeakRefSingletons') -and $state.WeakRefSingletons.Count -gt 0) -or ($state.ContainsKey('ActiveWeakMaps') -and $state.ActiveWeakMaps.Count -gt 0))) {
                $hasD = $true
            }
            $state['HasDestructibleTracked'] = $hasD
        }
        function Get-PhpDirectTrackedRefsFromValue($val, $idToObj) {
            $found = [System.Collections.Generic.List[int]]::new()
            if ($null -eq $val -or $val -isnot [pscustomobject]) { return ,$found }
            $st = [System.Collections.Generic.Stack[object]]::new()
            $seenA = [System.Collections.Generic.HashSet[int]]::new()
            $st.Push($val)
            while ($st.Count -gt 0) {
                $c = $st.Pop()
                if ($null -eq $c -or $c -isnot [pscustomobject]) { continue }
                $pt = $c.PhpType
                if ($pt -ceq 'refcell') {
                    $c = $c.Value
                    if ($null -eq $c -or $c -isnot [pscustomobject]) { continue }
                    $pt = $c.PhpType
                } elseif ($pt -ceq 'refargument') {
                    $c = $c.Cell.Value
                    if ($null -eq $c -or $c -isnot [pscustomobject]) { continue }
                    $pt = $c.PhpType
                }
                if ($pt -ceq 'array') {
                    $ahid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($c.ReferenceBacking)
                    if ($seenA.Add($ahid)) {
                        if ($c.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $c.AllPhpBoundThis) { $st.Push($c.AllPhpBoundThis) }
                        foreach ($el in $c.Items.Values) {
                            if ($null -ne $el -and $el -is [pscustomobject]) { $st.Push($el) }
                        }
                    }
                } elseif ($pt -ceq 'object' -or $pt -ceq 'closure' -or $pt -ceq 'first_class_callable' -or $pt -ceq 'forwarded_callable') {
                    $chid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($c)
                    if ($idToObj.ContainsKey($chid)) {
                        [void]$found.Add($chid)
                    } elseif ($pt -ceq 'forwarded_callable') {
                        if ($seenA.Add($chid) -and $c.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $c.AllPhpBoundThis) {
                            $st.Push($c.AllPhpBoundThis)
                        }
                    } elseif ($pt -ceq 'closure' -or $pt -ceq 'first_class_callable') {
                        if ($seenA.Add($chid)) {
                            if ($null -ne $c.BoundThis) { $st.Push($c.BoundThis) }
                            if ($null -ne $c.Captures) {
                                foreach ($cv in $c.Captures.Values) {
                                    if ($null -ne $cv -and $cv -is [pscustomobject]) { $st.Push($cv) }
                                }
                            }
                        }
                    }
                }
            }
            return ,$found
        }
        function Clear-PhpObjectTypedTargetBindings($obj) {
            if ($null -eq $obj) { return }
            foreach ($storePropName in @('Props','PrivateProps')) {
                if (-not $obj.PSObject.Properties[$storePropName]) { continue }
                $st = $obj.$storePropName
                if ($null -eq $st -or $st.Count -eq 0) { continue }
                foreach ($kv in @($st.Keys)) {
                    $v = $st[$kv]
                    if (-not (Is-PhpRefCell $v)) { continue }
                    if ($v.PSObject.Properties['TypedTargets'] -and $null -ne $v.TypedTargets) {
                        for ($ti = $v.TypedTargets.Count - 1; $ti -ge 0; $ti--) {
                            $tt = $v.TypedTargets[$ti]
                            if ([object]::ReferenceEquals($tt.Store, $st) -and $tt.Key -ceq [string]$kv) {
                                $v.TypedTargets.RemoveAt($ti)
                            }
                        }
                    }
                }
            }
        }
        function Test-PhpObjectHasExternalRoots($targetObj) {
            if ($null -eq $targetObj -or $targetObj -isnot [pscustomobject]) { return $false }
            if ($null -eq $state) { return $true }
            $targetHid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($targetObj)
            $rootStack = [System.Collections.Generic.Stack[object]]::new()
            $seenObjs = [System.Collections.Generic.HashSet[int]]::new()
            $seenArrs = [System.Collections.Generic.HashSet[int]]::new()
            foreach ($v in $state.Vars.Values) { if ($null -ne $v -and $v -is [pscustomobject]) { $rootStack.Push($v) } }
            if (-not [object]::ReferenceEquals($state.Globals, $state.Vars)) {
                foreach ($v in $state.Globals.Values) { if ($null -ne $v -and $v -is [pscustomobject]) { $rootStack.Push($v) } }
            }
            foreach ($v in $state.FunctionStatics.Values) { if ($null -ne $v -and $v -is [pscustomobject]) { $rootStack.Push($v) } }
            foreach ($ownerFrame in $state.ReferenceOwnerFrames) {
                foreach ($v in $ownerFrame.Vars.Values) { if ($null -ne $v -and $v -is [pscustomobject]) { $rootStack.Push($v) } }
            }
            if ($null -ne $state.ActiveGenerator -and $state.ActiveGenerator.PSObject.Properties['GenObject'] -and $null -ne $state.ActiveGenerator.GenObject) { $rootStack.Push($state.ActiveGenerator.GenObject) }
            Push-PhpActiveFiberRootContexts $rootStack $true
            foreach ($clsDef in $state.Classes.Values) {
                if ($null -ne $clsDef.StaticValues -and $clsDef.StaticValues.Count -gt 0) {
                    foreach ($v in $clsDef.StaticValues.Values) { if ($null -ne $v -and $v -is [pscustomobject]) { $rootStack.Push($v) } }
                }
            }
            foreach ($cv in $state.Constants.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $rootStack.Push($cv) } }
            foreach ($th in $state.ThrownObjects.Values) { $rootStack.Push($th) }
            if ($null -ne $state.ErrorHandler -and $state.ErrorHandler -is [pscustomobject]) { $rootStack.Push($state.ErrorHandler) }
            foreach ($eh in $state.ErrorHandlerStack) { if ($null -ne $eh -and $eh -is [pscustomobject]) { $rootStack.Push($eh) } }
            if ($null -ne $state.ExceptionHandler -and $state.ExceptionHandler -is [pscustomobject]) { $rootStack.Push($state.ExceptionHandler) }
            foreach ($exh in $state.ExceptionHandlerStack) { if ($null -ne $exh -and $exh -is [pscustomobject]) { $rootStack.Push($exh) } }
            foreach ($sf in $state.ShutdownFunctions) {
                if ($null -ne $sf.Callback -and $sf.Callback -is [pscustomobject]) { $rootStack.Push($sf.Callback) }
                foreach ($sa in @($sf.Args)) { if ($null -ne $sa -and $sa -is [pscustomobject]) { $rootStack.Push($sa) } }
            }
            while ($rootStack.Count -gt 0) {
                $cur = $rootStack.Pop()
                if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue }
                $pt = $cur.PhpType
                if ($pt -ceq 'refcell') {
                    $cur = $cur.Value
                    if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue }
                    $pt = $cur.PhpType
                } elseif ($pt -ceq 'refargument') {
                    $cur = $cur.Cell.Value
                    if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue }
                    $pt = $cur.PhpType
                }
                if ($pt -ceq 'array') {
                    $ahid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur.ReferenceBacking)
                    if ($seenArrs.Add($ahid)) {
                        if ($cur.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $cur.AllPhpBoundThis) { $rootStack.Push($cur.AllPhpBoundThis) }
                        foreach ($elem in $cur.Items.Values) { if ($null -ne $elem -and $elem -is [pscustomobject]) { $rootStack.Push($elem) } }
                    }
                } elseif ($pt -ceq 'object' -or $pt -ceq 'closure' -or $pt -ceq 'first_class_callable' -or $pt -ceq 'forwarded_callable') {
                    $chid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                    if ($chid -eq $targetHid) { return $true }
                    if ($seenObjs.Add($chid)) {
                        if ($pt -ceq 'forwarded_callable') {
                            if ($cur.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $cur.AllPhpBoundThis) { $rootStack.Push($cur.AllPhpBoundThis) }
                        } elseif ($pt -ceq 'object') {
                            foreach ($pv in $cur.Props.Values) { if ($null -ne $pv -and $pv -is [pscustomobject]) { $rootStack.Push($pv) } }
                            if ($null -ne $cur.PrivateProps -and $cur.PrivateProps.Count -gt 0) {
                                foreach ($pv in $cur.PrivateProps.Values) { if ($null -ne $pv -and $pv -is [pscustomobject]) { $rootStack.Push($pv) } }
                            }
                            if ($cur.PSObject.Properties['ArrayData'] -and $null -ne $cur.ArrayData) { $rootStack.Push($cur.ArrayData) }
                            if ($cur.PSObject.Properties['TargetClosure'] -and $null -ne $cur.TargetClosure) { $rootStack.Push($cur.TargetClosure) }
                            if ($cur.PSObject.Properties['TargetMap'] -and $null -ne $cur.TargetMap) { $rootStack.Push($cur.TargetMap) }
                            if ($cur.PSObject.Properties['CurrentCell'] -and $null -ne $cur.CurrentCell) { $rootStack.Push($cur.CurrentCell) }
                            if ($cur.Class -ieq 'WeakMap' -and $cur.PSObject.Properties['WeakEntries']) {
                                foreach ($we in $cur.WeakEntries) { $rootStack.Push($we.ValueCell) }
                            }
                        } else {
                            if ($null -ne $cur.BoundThis) { $rootStack.Push($cur.BoundThis) }
                            if ($null -ne $cur.Captures) {
                                foreach ($cv in $cur.Captures.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $rootStack.Push($cv) } }
                            }
                        }
                    }
                }
            }
            return $false
        }
        function Reclaim-PhpUnreachableObjects($extraRoot1 = $null, $extraRoot2 = $null, [bool]$collectCycles = $false, [bool]$isAutomatic = $false, [bool]$sweepOnly = $false, [bool]$skipVarsRootScan = $false) {
            $hasTrackedObjs = ($null -ne $state -and $state.ContainsKey('TrackedObjects') -and $state.TrackedObjects.Count -gt 0)
            $hasTrackedArrs = ($null -ne $state -and $state.ContainsKey('TrackedArrays') -and $state.TrackedArrays.Count -gt 0)
            if (-not $hasTrackedObjs -and (-not $collectCycles -or -not $hasTrackedArrs)) {
                if ($null -ne $state) { $state['LastGcCollected'] = [long]0 }
                return
            }
            if ($state.InReclaim) { return }
            if ($isAutomatic -and -not $collectCycles) {
                if ([bool]$state.GcEnabled -and [long]$state['GcRootBufferCount'] -ge 10000) {
                    $state['GcRootBufferCount'] = [long]0
                    Reclaim-PhpUnreachableObjects $extraRoot1 $extraRoot2 $true $false $false
                    $cycleCollected = [long]$state['LastGcCollected']
                    $state.GcCollected += $cycleCollected
                    $state.GcRuns++
                    return
                }
                if (-not [bool]$state['HasDestructibleTracked'] -and $state.ActiveWeakMaps.Count -eq 0 -and $state.WeakRefSingletons.Count -eq 0) {
                    if ([long]$state['ObjAllocCount'] -eq [long]$state['LastAutoReclaimAlloc'] -and [long]$state['LastGcCollected'] -eq 0) {
                        return
                    }
                    if ($state.TrackedObjects.Count -gt 64) { return }
                }
                $trackedCnt = $state.TrackedObjects.Count
                if ($trackedCnt -gt 32 -and [long]$state['LastGcCollected'] -eq 0) {
                    $allocNow = [long]$state['ObjAllocCount']
                    $autoMinAlloc = [Math]::Max([long]64, [long]($trackedCnt -shr 1))
                    if (($allocNow - [long]$state['LastAutoReclaimAlloc']) -lt $autoMinAlloc) { return }
                }
            }
            $state['LastGcCollected'] = [long]0
            $state['LastAutoReclaimAlloc'] = [long]$state['ObjAllocCount']
            $state.InReclaim = $true
            $collectedCount = [long]0
            $dtorTargets = [System.Collections.Generic.List[object]]::new()
            $removedWeakMapValues = $false
            $reclaimExtraRootMark = $state.ReferenceTemporaryRoots.Count
            if ($null -ne $extraRoot1 -and $extraRoot1 -is [pscustomobject]) { [void]$state.ReferenceTemporaryRoots.Add($extraRoot1) }
            if ($null -ne $extraRoot2 -and $extraRoot2 -is [pscustomobject]) { [void]$state.ReferenceTemporaryRoots.Add($extraRoot2) }
            try {
                if (-not $collectCycles) {
                    $idToObj = [System.Collections.Generic.Dictionary[int,object]]::new()
                    $inDegree = [System.Collections.Generic.Dictionary[int,int]]::new()
                    $outEdges = [System.Collections.Generic.Dictionary[int,object]]::new()
                    for ($ti = 0; $ti -lt $state.TrackedObjects.Count; $ti++) {
                        $tObj = $state.TrackedObjects[$ti]
                        if ($null -eq $tObj) { continue }
                        $thid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($tObj)
                        if (-not $idToObj.ContainsKey($thid)) {
                            $idToObj[$thid] = $tObj
                            $inDegree[$thid] = 0
                        }
                    }
                    $rootStack = [System.Collections.Generic.Stack[object]]::new()
                    $seenRootArr = [System.Collections.Generic.HashSet[int]]::new()
                    if (-not $skipVarsRootScan) {
                        $inObClean = [bool]$state['InObReentrantCleanup']
                        $obCbRef = $state['ActiveObCallback']
                        foreach ($v in $state.Vars.Values) {
                            if ($null -ne $v -and $v -is [pscustomobject]) {
                                if ($inObClean -and [object]::ReferenceEquals($v, $obCbRef)) { continue }
                                $rootStack.Push($v)
                            }
                        }
                        if (-not [object]::ReferenceEquals($state.Globals, $state.Vars)) {
                            foreach ($v in $state.Globals.Values) { if ($null -ne $v -and $v -is [pscustomobject]) { $rootStack.Push($v) } }
                        }
                    }
                    foreach ($v in $state.FunctionStatics.Values) { if ($null -ne $v -and $v -is [pscustomobject]) { $rootStack.Push($v) } }
                    if ($null -ne $state.Flow) {
                        if ($state.Flow.ContainsKey('Value') -and $null -ne $state.Flow['Value'] -and $state.Flow['Value'] -is [pscustomobject]) { $rootStack.Push($state.Flow['Value']) }
                        if ($state.Flow.ContainsKey('RefCell') -and $null -ne $state.Flow['RefCell']) { $rootStack.Push($state.Flow['RefCell']) }
                    }
                    foreach ($ownerFrame in $state.ReferenceOwnerFrames) {
                        foreach ($v in $ownerFrame.Vars.Values) {
                            if ($null -ne $v -and $v -is [pscustomobject]) {
                                if ($inObClean -and [object]::ReferenceEquals($v, $obCbRef)) { continue }
                                $rootStack.Push($v)
                            }
                        }
                        if ($null -ne $ownerFrame.Flow) {
                            if ($ownerFrame.Flow.ContainsKey('Value') -and $null -ne $ownerFrame.Flow['Value'] -and $ownerFrame.Flow['Value'] -is [pscustomobject]) { $rootStack.Push($ownerFrame.Flow['Value']) }
                            if ($ownerFrame.Flow.ContainsKey('RefCell') -and $null -ne $ownerFrame.Flow['RefCell']) { $rootStack.Push($ownerFrame.Flow['RefCell']) }
                        }
                    }
                    foreach ($tmpRoot in $state.ReferenceTemporaryRoots) {
                        if ($null -ne $tmpRoot -and $tmpRoot -is [pscustomobject]) {
                            if ([bool]$state['InObReentrantCleanup'] -and [object]::ReferenceEquals($tmpRoot, $state['ActiveObCallback'])) { continue }
                            $rootStack.Push($tmpRoot)
                        }
                    }
                    if ($null -ne $state.ActiveGenerator -and $state.ActiveGenerator.PSObject.Properties['GenObject'] -and $null -ne $state.ActiveGenerator.GenObject) { $rootStack.Push($state.ActiveGenerator.GenObject) }
                    Push-PhpActiveFiberRootContexts $rootStack $true
                    foreach ($ac in $state.ActiveClosureStack) { $rootStack.Push($ac) }
                    foreach ($clsDef in $state.Classes.Values) {
                        $isInternalCls = ($clsDef.PSObject.Properties['IsInternalPrelude'] -and [bool]$clsDef.IsInternalPrelude)
                        $hasStatics = ($null -ne $clsDef.StaticValues -and $clsDef.StaticValues.Count -gt 0)
                        if ($isInternalCls -and -not $hasStatics) { continue }
                        if ($hasStatics) {
                            foreach ($v in $clsDef.StaticValues.Values) { if ($null -ne $v -and $v -is [pscustomobject]) { $rootStack.Push($v) } }
                        }
                        if (-not $isInternalCls -and $null -ne $clsDef.Constants -and $clsDef.Constants.Count -gt 0) {
                            foreach ($ce in $clsDef.Constants.Values) {
                                if ($null -ne $ce -and $ce.PSObject.Properties['Evaluated'] -and [bool]$ce.Evaluated -and $null -ne $ce.Value -and $ce.Value -is [pscustomobject]) {
                                    $rootStack.Push($ce.Value)
                                }
                            }
                        }
                    }
                    foreach ($ifaceDef in $state.Interfaces.Values) {
                        if ($ifaceDef.PSObject.Properties['IsInternalPrelude'] -and [bool]$ifaceDef.IsInternalPrelude) { continue }
                        if ($null -ne $ifaceDef.Constants -and $ifaceDef.Constants.Count -gt 0) {
                            foreach ($ce in $ifaceDef.Constants.Values) {
                                if ($null -ne $ce -and $ce.PSObject.Properties['Evaluated'] -and [bool]$ce.Evaluated -and $null -ne $ce.Value -and $ce.Value -is [pscustomobject]) {
                                    $rootStack.Push($ce.Value)
                                }
                            }
                        }
                    }
                    foreach ($cv in $state.Constants.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $rootStack.Push($cv) } }
                    foreach ($al in $state.Autoloaders) { if ($null -ne $al -and $al -is [pscustomobject]) { $rootStack.Push($al) } }
                    foreach ($th in $state.ThrownObjects.Values) { $rootStack.Push($th) }
                    if ($null -ne $state.ErrorHandler -and $state.ErrorHandler -is [pscustomobject]) { $rootStack.Push($state.ErrorHandler) }
                    foreach ($eh in $state.ErrorHandlerStack) { if ($null -ne $eh -and $eh -is [pscustomobject]) { $rootStack.Push($eh) } }
                    if ($null -ne $state.ExceptionHandler -and $state.ExceptionHandler -is [pscustomobject]) { $rootStack.Push($state.ExceptionHandler) }
                    foreach ($exh in $state.ExceptionHandlerStack) { if ($null -ne $exh -and $exh -is [pscustomobject]) { $rootStack.Push($exh) } }
                    foreach ($sf in $state.ShutdownFunctions) { if ($null -ne $sf.Callback -and $sf.Callback -is [pscustomobject]) { $rootStack.Push($sf.Callback) }; foreach ($sa in @($sf.Args)) { if ($null -ne $sa -and $sa -is [pscustomobject]) { $rootStack.Push($sa) } } }
                    foreach ($ob in $state.OutputBuffers) { if ($null -ne $ob.Callback -and $ob.Callback -is [pscustomobject]) { $rootStack.Push($ob.Callback) } }
                    foreach ($ds in $state.DumpStack) { $rootStack.Push($ds) }
                    if ($null -ne $extraRoot1 -and $extraRoot1 -is [pscustomobject]) { $rootStack.Push($extraRoot1) }
                    if ($null -ne $extraRoot2 -and $extraRoot2 -is [pscustomobject]) { $rootStack.Push($extraRoot2) }
                    while ($rootStack.Count -gt 0) {
                        $cur = $rootStack.Pop()
                        if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue }
                        $pt = $cur.PhpType
                        if ($pt -ceq 'refcell') {
                            $cur = $cur.Value
                            if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue }
                            $pt = $cur.PhpType
                        } elseif ($pt -ceq 'refargument') {
                            $cur = $cur.Cell.Value
                            if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue }
                            $pt = $cur.PhpType
                        }
                        if ($pt -ceq 'array') {
                            $ahid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur.ReferenceBacking)
                            if ($seenRootArr.Add($ahid)) {
                                if ($cur.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $cur.AllPhpBoundThis) { $rootStack.Push($cur.AllPhpBoundThis) }
                                foreach ($elem in $cur.Items.Values) {
                                    if ($null -ne $elem -and $elem -is [pscustomobject]) { $rootStack.Push($elem) }
                                }
                            }
                        } elseif ($pt -ceq 'object' -or $pt -ceq 'closure' -or $pt -ceq 'first_class_callable' -or $pt -ceq 'forwarded_callable') {
                            $chid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                            if ($inDegree.ContainsKey($chid)) {
                                $inDegree[$chid] = $inDegree[$chid] + 1
                            } elseif ($pt -ceq 'forwarded_callable') {
                                if ($seenRootArr.Add($chid) -and $cur.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $cur.AllPhpBoundThis) {
                                    $rootStack.Push($cur.AllPhpBoundThis)
                                }
                            } elseif ($pt -ceq 'closure' -or $pt -ceq 'first_class_callable') {
                                if ($seenRootArr.Add($chid)) {
                                    if ($null -ne $cur.BoundThis) { $rootStack.Push($cur.BoundThis) }
                                    if ($null -ne $cur.Captures) {
                                        foreach ($cv in $cur.Captures.Values) {
                                            if ($null -ne $cv -and $cv -is [pscustomobject]) { $rootStack.Push($cv) }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    $subSt = [System.Collections.Generic.Stack[object]]::new()
                    $seenSubA = [System.Collections.Generic.HashSet[int]]::new()
                    foreach ($kv in $idToObj.GetEnumerator()) {
                        $shid = $kv.Key
                        $sObj = $kv.Value
                        $edgesList = $null
                        $seenSubA.Clear()
                        if ($sObj.PhpType -ceq 'object') {
                            if ($sObj.Props.Count -gt 0) {
                                foreach ($pv in $sObj.Props.Values) { if ($null -ne $pv -and $pv -is [pscustomobject]) { $subSt.Push($pv) } }
                            }
                            if ($sObj.Class -ceq 'stdClass') {
                                if ($sObj.PSObject.Properties['LazyState'] -and $null -ne $sObj.LazyState) {
                                    if ($null -ne $sObj.LazyState.Initializer -and $sObj.LazyState.Initializer -is [pscustomobject]) { $subSt.Push($sObj.LazyState.Initializer) }
                                    if ($null -ne $sObj.LazyState.RealInstance -and $sObj.LazyState.RealInstance -is [pscustomobject]) { $subSt.Push($sObj.LazyState.RealInstance) }
                                }
                            } else {
                                if ($null -ne $sObj.PrivateProps -and $sObj.PrivateProps.Count -gt 0) {
                                    foreach ($pv in $sObj.PrivateProps.Values) { if ($null -ne $pv -and $pv -is [pscustomobject]) { $subSt.Push($pv) } }
                                }
                                if ($sObj.PSObject.Properties['ArrayData'] -and $null -ne $sObj.ArrayData) { $subSt.Push($sObj.ArrayData) }
                                if ($sObj.PSObject.Properties['TargetClosure'] -and $null -ne $sObj.TargetClosure) { $subSt.Push($sObj.TargetClosure) }
                                if ($sObj.PSObject.Properties['TargetMap'] -and $null -ne $sObj.TargetMap) { $subSt.Push($sObj.TargetMap) }
                                if ($sObj.PSObject.Properties['CurrentKey'] -and $null -ne $sObj.CurrentKey) { $subSt.Push($sObj.CurrentKey) }
                                if ($sObj.PSObject.Properties['CurrentCell'] -and $null -ne $sObj.CurrentCell) { $subSt.Push($sObj.CurrentCell) }
                                if ($sObj.Class -ieq 'WeakMap' -and $sObj.PSObject.Properties['WeakEntries']) {
                                    foreach ($we in $sObj.WeakEntries) { $subSt.Push($we.ValueCell) }
                                }
                                if ($sObj.PSObject.Properties['LazyState'] -and $null -ne $sObj.LazyState) {
                                    if ($null -ne $sObj.LazyState.Initializer -and $sObj.LazyState.Initializer -is [pscustomobject]) { $subSt.Push($sObj.LazyState.Initializer) }
                                    if ($null -ne $sObj.LazyState.RealInstance -and $sObj.LazyState.RealInstance -is [pscustomobject]) { $subSt.Push($sObj.LazyState.RealInstance) }
                                }
                                if ($sObj.PSObject.Properties['GeneratorState'] -and $null -ne $sObj.GeneratorState) {
                                    Push-PhpGeneratorStateRefs $subSt $sObj
                                }
                                if ($sObj.PSObject.Properties['FiberState'] -and $null -ne $sObj.FiberState) {
                                    Push-PhpFiberStateRefs $subSt $sObj
                                }
                                if ($sObj.PSObject.Properties['MultiIterList'] -and $null -ne $sObj.MultiIterList) {
                                    foreach ($me in $sObj.MultiIterList) {
                                        if ($null -ne $me.Iter -and $me.Iter -is [pscustomobject]) { $subSt.Push($me.Iter) }
                                        if ($null -ne $me.Info -and $me.Info -is [pscustomobject]) { $subSt.Push($me.Info) }
                                    }
                                }
                                if ($sObj.PSObject.Properties['InnerIterator'] -and $null -ne $sObj.InnerIterator) { $subSt.Push($sObj.InnerIterator) }
                                if ($sObj.PSObject.Properties['FilterCallback'] -and $null -ne $sObj.FilterCallback -and $sObj.FilterCallback -is [pscustomobject]) { $subSt.Push($sObj.FilterCallback) }
                                if ($sObj.PSObject.Properties['RecIterRoot'] -and $null -ne $sObj.RecIterRoot) { $subSt.Push($sObj.RecIterRoot) }
                                if ($sObj.PSObject.Properties['RecIterStack'] -and $null -ne $sObj.RecIterStack) {
                                    foreach ($rf in $sObj.RecIterStack) { if ($null -ne $rf -and $null -ne $rf.Iter) { $subSt.Push($rf.Iter) } }
                                }
                            }
                        } else {
                            if ($null -ne $sObj.BoundThis) { $subSt.Push($sObj.BoundThis) }
                            if ($null -ne $sObj.Captures) {
                                foreach ($cv in $sObj.Captures.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $subSt.Push($cv) } }
                            }
                        }
                        while ($subSt.Count -gt 0) {
                            $sc = $subSt.Pop()
                            if ($null -eq $sc -or $sc -isnot [pscustomobject]) { continue }
                            $spt = $sc.PhpType
                            if ($spt -ceq 'refcell') {
                                $sc = $sc.Value
                                if ($null -eq $sc -or $sc -isnot [pscustomobject]) { continue }
                                $spt = $sc.PhpType
                            } elseif ($spt -ceq 'refargument') {
                                $sc = $sc.Cell.Value
                                if ($null -eq $sc -or $sc -isnot [pscustomobject]) { continue }
                                $spt = $sc.PhpType
                            }
                            if ($spt -ceq 'array') {
                                $sahid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($sc.ReferenceBacking)
                                if ($seenSubA.Add($sahid)) {
                                    foreach ($sel in $sc.Items.Values) {
                                        if ($null -ne $sel -and $sel -is [pscustomobject]) { $subSt.Push($sel) }
                                    }
                                }
                            } elseif ($spt -ceq 'object' -or $spt -ceq 'closure' -or $spt -ceq 'first_class_callable') {
                                $thid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($sc)
                                if ($inDegree.ContainsKey($thid)) {
                                    if ($null -eq $edgesList) {
                                        $edgesList = [System.Collections.Generic.List[int]]::new()
                                        $outEdges[$shid] = $edgesList
                                    }
                                    [void]$edgesList.Add($thid)
                                    $inDegree[$thid] = $inDegree[$thid] + 1
                                } elseif ($spt -ceq 'closure' -or $spt -ceq 'first_class_callable') {
                                    if ($seenSubA.Add($thid)) {
                                        if ($null -ne $sc.BoundThis) { $subSt.Push($sc.BoundThis) }
                                        if ($null -ne $sc.Captures) {
                                            foreach ($cv in $sc.Captures.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $subSt.Push($cv) } }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    $zeroIds = [System.Collections.Generic.List[int]]::new()
                    foreach ($kv in $inDegree.GetEnumerator()) {
                        if ($kv.Value -le 0) { [void]$zeroIds.Add($kv.Key) }
                    }
                    if ($zeroIds.Count -eq 0) { return }
                    $deadSet = [System.Collections.Generic.HashSet[int]]::new()
                    $pendingDtorExList = [System.Collections.Generic.List[object]]::new()
                    $nonCycDtorCache = [System.Collections.Generic.Dictionary[string,bool]]::new([System.StringComparer]::OrdinalIgnoreCase)
                    $reclaimOne = {
                        param([int]$hid)
                        if (-not $deadSet.Add($hid)) { return }
                        $dObj = $idToObj[$hid]
                        $isShutdownStopDtor = ($pendingDtorExList.Count -gt 0 -and $state.ContainsKey('InShutdownDestructors') -and [bool]$state['InShutdownDestructors'])
                        if (-not $isShutdownStopDtor -and $dObj.PhpType -ceq 'object' -and -not ($dObj.PSObject.Properties['Destructed'] -and [bool]$dObj.Destructed)) {
                            $needsDtorCall = $false
                            if ($dObj.PSObject.Properties['ReplayMutedAlloc'] -and [bool]$dObj.ReplayMutedAlloc) {
                                $needsDtorCall = $false
                            } elseif (($dObj.PSObject.Properties['FiberState'] -and $null -ne $dObj.FiberState) -or ($dObj.PSObject.Properties['GeneratorState'] -and $null -ne $dObj.GeneratorState)) {
                                $needsDtorCall = $true
                            } else {
                                $skipLazyDtor = ($dObj.PSObject.Properties['LazyState'] -and $null -ne $dObj.LazyState -and ([bool]$dObj.LazyState.Initializing -or -not [bool]$dObj.LazyState.Initialized -or $dObj.LazyState.Mode -ceq 'proxy'))
                                if (-not $skipLazyDtor) {
                                    $dClsName = [string]$dObj.Class
                                    if (-not $nonCycDtorCache.TryGetValue($dClsName, [ref]$needsDtorCall)) {
                                        $needsDtorCall = ($null -ne (Find-OptionalPhpMethod $dClsName '__destruct'))
                                        $nonCycDtorCache[$dClsName] = $needsDtorCall
                                    }
                                }
                            }
                            if ($needsDtorCall) {
                                $savedInReclaim = $state.InReclaim
                                $state.InReclaim = $false
                                try {
                                    Invoke-PhpSingleDestructor $dObj ($state.ContainsKey('InShutdownDestructors') -and [bool]$state['InShutdownDestructors'])
                                } catch {
                                    if ($isCli -and (Test-PhpCliExit $_)) {
                                        [void]$pendingDtorExList.Add($_)
                                    } else {
                                        $curDtorEx = $_
                                        if ($pendingDtorExList.Count -gt 0) {
                                            $curDtorThrown = Get-PhpThrown $curDtorEx
                                            $prevDtorThrown = Get-PhpThrown $pendingDtorExList[$pendingDtorExList.Count - 1]
                                            if ($null -ne $curDtorThrown -and $null -ne $prevDtorThrown) {
                                                Link-PhpExceptionPrevious $curDtorThrown $prevDtorThrown
                                            }
                                        }
                                        [void]$pendingDtorExList.Add($curDtorEx)
                                    }
                                } finally {
                                    $state.InReclaim = $savedInReclaim
                                }
                                if (Test-PhpObjectHasExternalRoots $dObj) {
                                    [void]$deadSet.Remove($hid)
                                    return
                                }
                            }
                        }
                        if ($state.ContainsKey('WeakRefSingletons') -and $state.WeakRefSingletons.ContainsKey($hid)) {
                            $wrObj = $state.WeakRefSingletons[$hid]
                            $wrObj.WeakTarget = $null
                            [void]$state.WeakRefSingletons.Remove($hid)
                        }
                        if ($dObj.PhpType -ceq 'object' -and $dObj.Class -ieq 'WeakMap') {
                            [void]$state.ActiveWeakMaps.Remove($dObj)
                            if ($dObj.PSObject.Properties['WeakEntries']) { $dObj.WeakEntries.Clear() }
                        }
                        if ($state.ContainsKey('ActiveWeakMaps') -and $state.ActiveWeakMaps.Count -gt 0) {
                            foreach ($wm in @($state.ActiveWeakMaps)) {
                                $wmHid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($wm)
                                if ($deadSet.Contains($wmHid)) { continue }
                                for ($wi = $wm.WeakEntries.Count - 1; $wi -ge 0; $wi--) {
                                    if ([object]::ReferenceEquals($wm.WeakEntries[$wi].KeyObj, $dObj)) {
                                        $removedCell = $wm.WeakEntries[$wi].ValueCell
                                        $wm.WeakEntries.RemoveAt($wi)
                                        foreach ($vhid in (Get-PhpDirectTrackedRefsFromValue $removedCell $idToObj)) {
                                            $inDegree[$vhid] = $inDegree[$vhid] - 1
                                            if ($inDegree[$vhid] -le 0 -and -not $deadSet.Contains($vhid)) {
                                                & $reclaimOne $vhid
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        $outList = $null
                        if ($outEdges.TryGetValue($hid, [ref]$outList)) {
                            foreach ($targetHid in $outList) {
                                $inDegree[$targetHid] = $inDegree[$targetHid] - 1
                                if ($inDegree[$targetHid] -le 0 -and -not $deadSet.Contains($targetHid)) {
                                    & $reclaimOne $targetHid
                                }
                            }
                        }
                        if ($dObj.PhpType -ceq 'object' -and ($dObj.Props.Count -gt 0 -or ($dObj.Class -cne 'stdClass' -and $null -ne $dObj.PrivateProps -and $dObj.PrivateProps.Count -gt 0))) {
                            Clear-PhpObjectTypedTargetBindings $dObj
                        }
                        if ($dObj.PSObject.Properties['Id'] -and [long]$dObj.Id -gt 0 -and $dObj.PhpType -in @('object','closure','first_class_callable')) {
                            $state.FreeObjectIds.Push([long]$dObj.Id)
                        }
                    }
                    foreach ($zHid in $zeroIds) {
                        if (-not $deadSet.Contains($zHid)) {
                            & $reclaimOne $zHid
                        }
                    }
                    if ($deadSet.Count -gt 0) {
                        $keptNonCyc = [System.Collections.Generic.List[object]]::new($state.TrackedObjects.Count)
                        for ($ti = 0; $ti -lt $state.TrackedObjects.Count; $ti++) {
                            $tObj = $state.TrackedObjects[$ti]
                            if ($null -eq $tObj) { continue }
                            $thid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($tObj)
                            if (-not $deadSet.Contains($thid)) {
                                [void]$keptNonCyc.Add($tObj)
                            }
                        }
                        $state.TrackedObjects = $keptNonCyc
                    }
                    $state['LastGcCollected'] = [long]$deadSet.Count
                    if ($pendingDtorExList.Count -gt 0) {
                        $state.InReclaim = $false
                        foreach ($pEx in $pendingDtorExList) {
                            if ($isCli -and (Test-PhpCliExit $pEx)) { throw $pEx }
                        }
                        throw $pendingDtorExList[$pendingDtorExList.Count - 1]
                    }
                    return
                }
                $stack = [System.Collections.Generic.Stack[object]]::new()
                $seenArr = [System.Collections.Generic.HashSet[int]]::new()
                $liveObjIds = [System.Collections.Generic.HashSet[int]]::new()
                $inObCleanCyc = [bool]$state['InObReentrantCleanup']
                $obCbRefCyc = $state['ActiveObCallback']
                foreach ($v in $state.Vars.Values) {
                    if ($null -ne $v -and $v -is [pscustomobject]) {
                        if ($inObCleanCyc -and [object]::ReferenceEquals($v, $obCbRefCyc)) { continue }
                        $stack.Push($v)
                    }
                }
                if (-not [object]::ReferenceEquals($state.Globals, $state.Vars)) {
                    foreach ($v in $state.Globals.Values) { if ($null -ne $v -and $v -is [pscustomobject]) { $stack.Push($v) } }
                }
                foreach ($v in $state.FunctionStatics.Values) { if ($null -ne $v -and $v -is [pscustomobject]) { $stack.Push($v) } }
                if ($null -ne $state.Flow) {
                    if ($state.Flow.ContainsKey('Value') -and $null -ne $state.Flow['Value'] -and $state.Flow['Value'] -is [pscustomobject]) { $stack.Push($state.Flow['Value']) }
                    if ($state.Flow.ContainsKey('RefCell') -and $null -ne $state.Flow['RefCell']) { $stack.Push($state.Flow['RefCell']) }
                }
                foreach ($ownerFrame in $state.ReferenceOwnerFrames) {
                    foreach ($v in $ownerFrame.Vars.Values) {
                        if ($null -ne $v -and $v -is [pscustomobject]) {
                            if ($inObCleanCyc -and [object]::ReferenceEquals($v, $obCbRefCyc)) { continue }
                            $stack.Push($v)
                        }
                    }
                    if ($null -ne $ownerFrame.Flow) {
                        if ($ownerFrame.Flow.ContainsKey('Value') -and $null -ne $ownerFrame.Flow['Value'] -and $ownerFrame.Flow['Value'] -is [pscustomobject]) { $stack.Push($ownerFrame.Flow['Value']) }
                        if ($ownerFrame.Flow.ContainsKey('RefCell') -and $null -ne $ownerFrame.Flow['RefCell']) { $stack.Push($ownerFrame.Flow['RefCell']) }
                    }
                }
                foreach ($tmpRoot in $state.ReferenceTemporaryRoots) {
                    if ($null -ne $tmpRoot -and $tmpRoot -is [pscustomobject]) {
                        if ([bool]$state['InObReentrantCleanup'] -and [object]::ReferenceEquals($tmpRoot, $state['ActiveObCallback'])) { continue }
                        $stack.Push($tmpRoot)
                    }
                }
                if ($null -ne $state.ActiveGenerator -and $state.ActiveGenerator.PSObject.Properties['GenObject'] -and $null -ne $state.ActiveGenerator.GenObject) { $stack.Push($state.ActiveGenerator.GenObject) }
                Push-PhpActiveFiberRootContexts $stack $true
                foreach ($ac in $state.ActiveClosureStack) { $stack.Push($ac) }
                foreach ($clsDef in $state.Classes.Values) {
                    $isInternalCls = ($clsDef.PSObject.Properties['IsInternalPrelude'] -and [bool]$clsDef.IsInternalPrelude)
                    $hasStatics = ($null -ne $clsDef.StaticValues -and $clsDef.StaticValues.Count -gt 0)
                    if ($isInternalCls -and -not $hasStatics) { continue }
                    if ($hasStatics) {
                        foreach ($v in $clsDef.StaticValues.Values) { if ($null -ne $v -and $v -is [pscustomobject]) { $stack.Push($v) } }
                    }
                    if (-not $isInternalCls -and $null -ne $clsDef.Constants -and $clsDef.Constants.Count -gt 0) {
                        foreach ($ce in $clsDef.Constants.Values) {
                            if ($null -ne $ce -and $ce.PSObject.Properties['Evaluated'] -and [bool]$ce.Evaluated -and $null -ne $ce.Value -and $ce.Value -is [pscustomobject]) {
                                $stack.Push($ce.Value)
                            }
                        }
                    }
                }
                foreach ($ifaceDef in $state.Interfaces.Values) {
                    if ($ifaceDef.PSObject.Properties['IsInternalPrelude'] -and [bool]$ifaceDef.IsInternalPrelude) { continue }
                    if ($null -ne $ifaceDef.Constants -and $ifaceDef.Constants.Count -gt 0) {
                        foreach ($ce in $ifaceDef.Constants.Values) {
                            if ($null -ne $ce -and $ce.PSObject.Properties['Evaluated'] -and [bool]$ce.Evaluated -and $null -ne $ce.Value -and $ce.Value -is [pscustomobject]) {
                                $stack.Push($ce.Value)
                            }
                        }
                    }
                }
                foreach ($cv in $state.Constants.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $stack.Push($cv) } }
                foreach ($al in $state.Autoloaders) { if ($null -ne $al -and $al -is [pscustomobject]) { $stack.Push($al) } }
                foreach ($th in $state.ThrownObjects.Values) { $stack.Push($th) }
                if ($null -ne $state.ErrorHandler -and $state.ErrorHandler -is [pscustomobject]) { $stack.Push($state.ErrorHandler) }
                foreach ($eh in $state.ErrorHandlerStack) { if ($null -ne $eh -and $eh -is [pscustomobject]) { $stack.Push($eh) } }
                if ($null -ne $state.ExceptionHandler -and $state.ExceptionHandler -is [pscustomobject]) { $stack.Push($state.ExceptionHandler) }
                foreach ($exh in $state.ExceptionHandlerStack) { if ($null -ne $exh -and $exh -is [pscustomobject]) { $stack.Push($exh) } }
                foreach ($sf in $state.ShutdownFunctions) { if ($null -ne $sf.Callback -and $sf.Callback -is [pscustomobject]) { $stack.Push($sf.Callback) }; foreach ($sa in @($sf.Args)) { if ($null -ne $sa -and $sa -is [pscustomobject]) { $stack.Push($sa) } } }
                foreach ($ob in $state.OutputBuffers) { if ($null -ne $ob.Callback -and $ob.Callback -is [pscustomobject]) { $stack.Push($ob.Callback) } }
                foreach ($ds in $state.DumpStack) { $stack.Push($ds) }
                if ($null -ne $extraRoot1 -and $extraRoot1 -is [pscustomobject]) { $stack.Push($extraRoot1) }
                if ($null -ne $extraRoot2 -and $extraRoot2 -is [pscustomobject]) { $stack.Push($extraRoot2) }
                $reachableWeakMaps = [System.Collections.Generic.List[object]]::new()
                $ephemeronProgress = $true
                while ($ephemeronProgress) {
                    $ephemeronProgress = $false
                    while ($stack.Count -gt 0) {
                        $cur = $stack.Pop()
                        if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue }
                        $pt = $cur.PhpType
                        if ($pt -ceq 'refcell') {
                            $cur = $cur.Value
                            if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue }
                            $pt = $cur.PhpType
                        } elseif ($pt -ceq 'refargument') {
                            $cur = $cur.Cell.Value
                            if ($null -eq $cur -or $cur -isnot [pscustomobject]) { continue }
                            $pt = $cur.PhpType
                        }
                        if ($pt -ceq 'array') {
                            $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur.ReferenceBacking)
                            if ($seenArr.Add($hid)) {
                                if ($cur.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $cur.AllPhpBoundThis) { $stack.Push($cur.AllPhpBoundThis) }
                                foreach ($elem in $cur.Items.Values) {
                                    if ($null -ne $elem -and $elem -is [pscustomobject]) { $stack.Push($elem) }
                                }
                            }
                        } elseif ($pt -ceq 'object') {
                            $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                            if ($liveObjIds.Add($hid)) {
                                if ($cur.Props.Count -gt 0) {
                                    foreach ($pv in $cur.Props.Values) { if ($null -ne $pv -and $pv -is [pscustomobject]) { $stack.Push($pv) } }
                                }
                                if ($cur.Class -ceq 'stdClass') {
                                    if ($cur.PSObject.Properties['LazyState'] -and $null -ne $cur.LazyState) {
                                        if ($null -ne $cur.LazyState.Initializer -and $cur.LazyState.Initializer -is [pscustomobject]) { $stack.Push($cur.LazyState.Initializer) }
                                        if ($null -ne $cur.LazyState.RealInstance -and $cur.LazyState.RealInstance -is [pscustomobject]) { $stack.Push($cur.LazyState.RealInstance) }
                                    }
                                } else {
                                    if ($cur.Class -ieq 'WeakMap' -and $cur.PSObject.Properties['WeakEntries']) {
                                        [void]$reachableWeakMaps.Add($cur)
                                    }
                                    if ($null -ne $cur.PrivateProps -and $cur.PrivateProps.Count -gt 0) {
                                        foreach ($pv in $cur.PrivateProps.Values) { if ($null -ne $pv -and $pv -is [pscustomobject]) { $stack.Push($pv) } }
                                    }
                                    if ($cur.PSObject.Properties['ArrayData'] -and $null -ne $cur.ArrayData) { $stack.Push($cur.ArrayData) }
                                    if ($cur.PSObject.Properties['TargetClosure'] -and $null -ne $cur.TargetClosure) { $stack.Push($cur.TargetClosure) }
                                    if ($cur.PSObject.Properties['TargetMap'] -and $null -ne $cur.TargetMap) { $stack.Push($cur.TargetMap) }
                                    if ($cur.PSObject.Properties['CurrentKey'] -and $null -ne $cur.CurrentKey) { $stack.Push($cur.CurrentKey) }
                                    if ($cur.PSObject.Properties['CurrentCell'] -and $null -ne $cur.CurrentCell) { $stack.Push($cur.CurrentCell) }
                                    if ($cur.PSObject.Properties['LazyState'] -and $null -ne $cur.LazyState) {
                                        if ($null -ne $cur.LazyState.Initializer -and $cur.LazyState.Initializer -is [pscustomobject]) { $stack.Push($cur.LazyState.Initializer) }
                                        if ($null -ne $cur.LazyState.RealInstance -and $cur.LazyState.RealInstance -is [pscustomobject]) { $stack.Push($cur.LazyState.RealInstance) }
                                    }
                                    if ($cur.PSObject.Properties['GeneratorState'] -and $null -ne $cur.GeneratorState) {
                                        Push-PhpGeneratorStateRefs $stack $cur
                                    }
                                    if ($cur.PSObject.Properties['FiberState'] -and $null -ne $cur.FiberState) {
                                        Push-PhpFiberStateRefs $stack $cur
                                    }
                                    if ($cur.PSObject.Properties['MultiIterList'] -and $null -ne $cur.MultiIterList) {
                                        foreach ($me in $cur.MultiIterList) {
                                            if ($null -ne $me.Iter -and $me.Iter -is [pscustomobject]) { $stack.Push($me.Iter) }
                                            if ($null -ne $me.Info -and $me.Info -is [pscustomobject]) { $stack.Push($me.Info) }
                                        }
                                    }
                                    if ($cur.PSObject.Properties['InnerIterator'] -and $null -ne $cur.InnerIterator) { $stack.Push($cur.InnerIterator) }
                                    if ($cur.PSObject.Properties['FilterCallback'] -and $null -ne $cur.FilterCallback -and $cur.FilterCallback -is [pscustomobject]) { $stack.Push($cur.FilterCallback) }
                                    if ($cur.PSObject.Properties['RecIterRoot'] -and $null -ne $cur.RecIterRoot) { $stack.Push($cur.RecIterRoot) }
                                    if ($cur.PSObject.Properties['RecIterStack'] -and $null -ne $cur.RecIterStack) {
                                        foreach ($rf in $cur.RecIterStack) { if ($null -ne $rf -and $null -ne $rf.Iter) { $stack.Push($rf.Iter) } }
                                    }
                                }
                            }
                        } elseif ($pt -ceq 'closure' -or $pt -ceq 'first_class_callable' -or $pt -ceq 'forwarded_callable') {
                            $hid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($cur)
                            if ($liveObjIds.Add($hid)) {
                                if ($pt -ceq 'forwarded_callable') {
                                    if ($cur.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $cur.AllPhpBoundThis) { $stack.Push($cur.AllPhpBoundThis) }
                                } else {
                                    if ($null -ne $cur.BoundThis) { $stack.Push($cur.BoundThis) }
                                    if ($null -ne $cur.Captures) {
                                        foreach ($cv in $cur.Captures.Values) { if ($null -ne $cv -and $cv -is [pscustomobject]) { $stack.Push($cv) } }
                                    }
                                }
                            }
                        }
                    }
                    foreach ($wm in $reachableWeakMaps) {
                        foreach ($we in $wm.WeakEntries) {
                            if ($we.PSObject.Properties['MarkedInGc'] -and [bool]$we.MarkedInGc) { continue }
                            $khid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($we.KeyObj)
                            if ($liveObjIds.Contains($khid)) {
                                $we | Add-Member -NotePropertyName MarkedInGc -NotePropertyValue $true -Force
                                $stack.Push($we.ValueCell)
                                $ephemeronProgress = $true
                            }
                        }
                    }
                }
                foreach ($wm in $reachableWeakMaps) {
                    foreach ($we in $wm.WeakEntries) {
                        if ($we.PSObject.Properties['MarkedInGc']) { $we.MarkedInGc = $false }
                    }
                }
                for ($ri = 0; $ri -lt $state.GcPossibleRoots.Count; ) {
                    $rObj = $state.GcPossibleRoots[$ri]
                    $isArrR = (Is-PhpArray $rObj)
                    $rhid = if ($isArrR) { [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($rObj.ReferenceBacking) } elseif ($null -ne $rObj) { [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($rObj) } else { 0 }
                    $isLiveRoot = if ($isArrR) { $seenArr.Contains($rhid) } else { $liveObjIds.Contains($rhid) }
                    if ($null -eq $rObj -or $isLiveRoot) {
                        $lastIdx = $state.GcPossibleRoots.Count - 1
                        if ($ri -lt $lastIdx) {
                            $state.GcPossibleRoots[$ri] = $state.GcPossibleRoots[$lastIdx]
                        }
                        $state.GcPossibleRoots.RemoveAt($lastIdx)
                        continue
                    }
                    $ri++
                }
                $deadByHid = [System.Collections.Generic.Dictionary[int,object]]::new()
                for ($ti = 0; $ti -lt $state.TrackedObjects.Count; $ti++) {
                    $tObj = $state.TrackedObjects[$ti]
                    if ($null -eq $tObj) { continue }
                    $thid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($tObj)
                    if (-not $liveObjIds.Contains($thid) -and -not $deadByHid.ContainsKey($thid)) {
                        $deadByHid[$thid] = $tObj
                    }
                }
                $deadArrByHid = [System.Collections.Generic.Dictionary[int,object]]::new()
                foreach ($ak in @($state.TrackedArrays.Keys)) {
                    if (-not $seenArr.Contains($ak)) {
                        $deadArrByHid[$ak] = $state.TrackedArrays[$ak]
                    }
                }
                $keptSweepRoots = [System.Collections.Generic.List[object]]::new()
                if ($sweepOnly) {
                    $keepStack = [System.Collections.Generic.Stack[object]]::new()
                    foreach ($oh in @($deadByHid.Keys)) {
                        $candObj = $deadByHid[$oh]
                        if ((Is-PhpObject $candObj) -and -not ($candObj.PSObject.Properties['Destructed'] -and [bool]$candObj.Destructed)) {
                            $isFibC = ($candObj.PSObject.Properties['FiberState'] -and $null -ne $candObj.FiberState)
                            if ($isFibC -or $null -ne (Find-OptionalPhpMethod $candObj.Class '__destruct')) {
                                $keepStack.Push($candObj)
                                [void]$keptSweepRoots.Add($candObj)
                            }
                        }
                    }
                    while ($keepStack.Count -gt 0) {
                        $kc = $keepStack.Pop()
                        if ($null -eq $kc -or $kc -isnot [pscustomobject]) { continue }
                        $kpt = $kc.PhpType
                        if ($kpt -ceq 'refcell') {
                            $kc = $kc.Value
                            if ($null -eq $kc -or $kc -isnot [pscustomobject]) { continue }
                            $kpt = $kc.PhpType
                        } elseif ($kpt -ceq 'refargument') {
                            $kc = $kc.Cell.Value
                            if ($null -eq $kc -or $kc -isnot [pscustomobject]) { continue }
                            $kpt = $kc.PhpType
                        }
                        if ($kpt -ceq 'array') {
                            $kh = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($kc.ReferenceBacking)
                            if ($seenArr.Add($kh)) {
                                if ($kc.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $kc.AllPhpBoundThis) { $keepStack.Push($kc.AllPhpBoundThis) }
                                [void]$deadArrByHid.Remove($kh)
                                foreach ($ke in $kc.Items.Values) {
                                    if ($null -ne $ke -and $ke -is [pscustomobject]) { $keepStack.Push($ke) }
                                }
                            }
                        } elseif ($kpt -ceq 'object') {
                            $kh = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($kc)
                            if ($liveObjIds.Add($kh)) {
                                [void]$deadByHid.Remove($kh)
                                foreach ($kpv in $kc.Props.Values) { if ($null -ne $kpv -and $kpv -is [pscustomobject]) { $keepStack.Push($kpv) } }
                                if ($null -ne $kc.PrivateProps -and $kc.PrivateProps.Count -gt 0) {
                                    foreach ($kpv in $kc.PrivateProps.Values) { if ($null -ne $kpv -and $kpv -is [pscustomobject]) { $keepStack.Push($kpv) } }
                                }
                                if ($kc.PSObject.Properties['ArrayData'] -and $null -ne $kc.ArrayData) { $keepStack.Push($kc.ArrayData) }
                                if ($kc.PSObject.Properties['TargetClosure'] -and $null -ne $kc.TargetClosure) { $keepStack.Push($kc.TargetClosure) }
                                if ($kc.PSObject.Properties['TargetMap'] -and $null -ne $kc.TargetMap) { $keepStack.Push($kc.TargetMap) }
                                if ($kc.PSObject.Properties['CurrentKey'] -and $null -ne $kc.CurrentKey) { $keepStack.Push($kc.CurrentKey) }
                                if ($kc.PSObject.Properties['CurrentCell'] -and $null -ne $kc.CurrentCell) { $keepStack.Push($kc.CurrentCell) }
                                if ($kc.PSObject.Properties['LazyState'] -and $null -ne $kc.LazyState) {
                                    if ($null -ne $kc.LazyState.Initializer -and $kc.LazyState.Initializer -is [pscustomobject]) { $keepStack.Push($kc.LazyState.Initializer) }
                                    if ($null -ne $kc.LazyState.RealInstance -and $kc.LazyState.RealInstance -is [pscustomobject]) { $keepStack.Push($kc.LazyState.RealInstance) }
                                }
                                if ($kc.PSObject.Properties['GeneratorState'] -and $null -ne $kc.GeneratorState) {
                                    Push-PhpGeneratorStateRefs $keepStack $kc
                                }
                                if ($kc.PSObject.Properties['FiberState'] -and $null -ne $kc.FiberState) {
                                    Push-PhpFiberStateRefs $keepStack $kc
                                }
                                if ($kc.PSObject.Properties['MultiIterList'] -and $null -ne $kc.MultiIterList) {
                                    foreach ($me in $kc.MultiIterList) {
                                        if ($null -ne $me.Iter -and $me.Iter -is [pscustomobject]) { $keepStack.Push($me.Iter) }
                                        if ($null -ne $me.Info -and $me.Info -is [pscustomobject]) { $keepStack.Push($me.Info) }
                                    }
                                }
                                if ($kc.PSObject.Properties['InnerIterator'] -and $null -ne $kc.InnerIterator) { $keepStack.Push($kc.InnerIterator) }
                                if ($kc.PSObject.Properties['FilterCallback'] -and $null -ne $kc.FilterCallback -and $kc.FilterCallback -is [pscustomobject]) { $keepStack.Push($kc.FilterCallback) }
                                if ($kc.PSObject.Properties['RecIterRoot'] -and $null -ne $kc.RecIterRoot) { $keepStack.Push($kc.RecIterRoot) }
                                if ($kc.PSObject.Properties['RecIterStack'] -and $null -ne $kc.RecIterStack) {
                                    foreach ($rf in $kc.RecIterStack) { if ($null -ne $rf -and $null -ne $rf.Iter) { $keepStack.Push($rf.Iter) } }
                                }
                            }
                        } elseif ($kpt -ceq 'closure' -or $kpt -ceq 'first_class_callable' -or $kpt -ceq 'forwarded_callable') {
                            $kh = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($kc)
                            if ($liveObjIds.Add($kh)) {
                                [void]$deadByHid.Remove($kh)
                                if ($kpt -ceq 'forwarded_callable') {
                                    if ($kc.PSObject.Properties['AllPhpBoundThis'] -and $null -ne $kc.AllPhpBoundThis) { $keepStack.Push($kc.AllPhpBoundThis) }
                                } else {
                                    if ($null -ne $kc.BoundThis) { $keepStack.Push($kc.BoundThis) }
                                    if ($null -ne $kc.Captures) {
                                        foreach ($kcv in $kc.Captures.Values) { if ($null -ne $kcv -and $kcv -is [pscustomobject]) { $keepStack.Push($kcv) } }
                                    }
                                }
                            }
                        }
                    }
                }
                $deadOrdered = [System.Collections.Generic.List[object]]::new()
                $deadAdded = [System.Collections.Generic.HashSet[int]]::new()
                foreach ($rObj in $state.GcPossibleRoots) {
                    if ($null -eq $rObj) { continue }
                    $rhid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($rObj)
                    if ($deadByHid.ContainsKey($rhid) -and $deadAdded.Add($rhid)) {
                        [void]$deadOrdered.Add($rObj)
                    }
                }
                $state.GcPossibleRoots.Clear()
                $state.GcPossibleRootSet.Clear()
                if ($sweepOnly -and $keptSweepRoots.Count -gt 0) {
                    foreach ($kr in $keptSweepRoots) { Add-PhpGcPossibleRoot $kr }
                }
                for ($ti = 0; $ti -lt $state.TrackedObjects.Count; $ti++) {
                    $tObj = $state.TrackedObjects[$ti]
                    if ($null -eq $tObj) { continue }
                    $thid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($tObj)
                    if ($deadByHid.ContainsKey($thid) -and $deadAdded.Add($thid)) {
                        [void]$deadOrdered.Add($tObj)
                    }
                }
                $revTailSet = $null
                if ($collectCycles -and -not $sweepOnly -and $deadByHid.Count -gt 0) {
                    $revTailSet = Get-PhpCycleArrayGarbage $deadByHid $deadArrByHid $true
                }
                $deadImmediate = [System.Collections.Generic.List[object]]::new()
                $dtorCycleCore = [System.Collections.Generic.List[object]]::new()
                $dtorCycleTails = [System.Collections.Generic.List[object]]::new()
                foreach ($dObj in $deadOrdered) {
                    $hasDtor = $false
                    if ((Is-PhpObject $dObj) -and -not ($dObj.PSObject.Properties['Destructed'] -and [bool]$dObj.Destructed)) {
                        if ($dObj.PSObject.Properties['FiberState'] -and $null -ne $dObj.FiberState) {
                            $hasDtor = $true
                        } elseif (Test-PhpGeneratorNeedsDestruct $dObj) {
                            $hasDtor = $true
                        } elseif ($null -ne (Find-OptionalPhpMethod $dObj.Class '__destruct')) {
                            $hasDtor = $true
                        } else {
                            $dObj | Add-Member -NotePropertyName Destructed -NotePropertyValue $true -Force
                        }
                    }
                    if ($hasDtor -and -not $sweepOnly) {
                        $dhid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($dObj)
                        if ($null -ne $revTailSet -and $revTailSet.Contains('O:' + $dhid)) {
                            [void]$dtorCycleTails.Add($dObj)
                        } else {
                            [void]$dtorCycleCore.Add($dObj)
                        }
                    } else {
                        [void]$deadImmediate.Add($dObj)
                    }
                }
                foreach ($dc in $dtorCycleCore) { [void]$dtorTargets.Add($dc) }
                foreach ($dt in $dtorCycleTails) { [void]$dtorTargets.Add($dt) }
                $cycleArrCollected = [long]0
                if ($deadArrByHid.Count -gt 0) {
                    $kahnRemoved = Get-PhpCycleArrayGarbage $deadByHid $deadArrByHid
                    $deferArrCollection = (-not $sweepOnly -and $dtorTargets.Count -gt 0)
                    foreach ($ak in @($deadArrByHid.Keys)) {
                        if ($kahnRemoved.Contains('A:' + $ak)) {
                            [void]$state.TrackedArrays.Remove($ak)
                        } elseif (-not $deferArrCollection) {
                            [void]$state.TrackedArrays.Remove($ak)
                            $cycleArrCollected++
                        }
                    }
                }
                $deadImmSet = [System.Collections.Generic.HashSet[int]]::new()
                foreach ($immObj in $deadImmediate) {
                    $ihid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($immObj)
                    [void]$deadImmSet.Add($ihid)
                    if ($state.ContainsKey('WeakRefSingletons') -and $state.WeakRefSingletons.ContainsKey($ihid)) {
                        $wrObj = $state.WeakRefSingletons[$ihid]
                        $wrObj.WeakTarget = $null
                        [void]$state.WeakRefSingletons.Remove($ihid)
                    }
                    if ((Is-PhpObject $immObj) -and $immObj.Class -ieq 'WeakMap') {
                        [void]$state.ActiveWeakMaps.Remove($immObj)
                    }
                    if ($state.ContainsKey('ActiveWeakMaps') -and $state.ActiveWeakMaps.Count -gt 0) {
                        foreach ($wm in @($state.ActiveWeakMaps)) {
                            for ($wi = $wm.WeakEntries.Count - 1; $wi -ge 0; $wi--) {
                                if ([object]::ReferenceEquals($wm.WeakEntries[$wi].KeyObj, $immObj)) {
                                    $wm.WeakEntries.RemoveAt($wi)
                                    $removedWeakMapValues = $true
                                }
                            }
                        }
                    }
                    Clear-PhpObjectTypedTargetBindings $immObj
                    if ($immObj.PSObject.Properties['Id'] -and [long]$immObj.Id -gt 0 -and ((Is-PhpObject $immObj) -or ($immObj.PSObject.Properties['PhpType'] -and $immObj.PhpType -in @('closure','first_class_callable')))) {
                        $state.FreeObjectIds.Push([long]$immObj.Id)
                    }
                }
                $kept = [System.Collections.Generic.List[object]]::new()
                for ($ti = 0; $ti -lt $state.TrackedObjects.Count; $ti++) {
                    $tObj = $state.TrackedObjects[$ti]
                    if ($null -eq $tObj) { continue }
                    $thid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($tObj)
                    if (-not $deadImmSet.Contains($thid)) {
                        [void]$kept.Add($tObj)
                    }
                }
                $state.TrackedObjects = $kept
                $immCycleCount = [long]$deadImmediate.Count
                if ($collectCycles -and -not $sweepOnly -and $deadImmediate.Count -gt 0 -and $deadByHid.Count -gt 0) {
                    if ($null -eq $revTailSet) { $revTailSet = Get-PhpCycleArrayGarbage $deadByHid $deadArrByHid $true }
                    if ($revTailSet.Count -gt 0) {
                        $immCycleCount = [long]0
                        foreach ($immObj in $deadImmediate) {
                            $ihid = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($immObj)
                            if (-not $revTailSet.Contains('O:' + $ihid)) {
                                $immCycleCount++
                            }
                        }
                    }
                }
                $collectedCount = $immCycleCount + $cycleArrCollected
                $state.InReclaim = $false
                if (-not $sweepOnly -and $dtorTargets.Count -gt 0) {
                    $state['LastGcRanDestructors'] = $true
                    $dtorSw = [System.Diagnostics.Stopwatch]::StartNew()
                    $gcChainEx = $null
                    try {
                        if ($null -ne $state.ActiveFiber) {
                            Invoke-PhpGcDestructorsInFiber $dtorTargets
                        } else {
                            foreach ($dObj in $dtorTargets) {
                                if ($null -eq $dObj -or ($dObj.PSObject.Properties['Destructed'] -and [bool]$dObj.Destructed)) { continue }
                                try {
                                    Invoke-PhpSingleDestructor $dObj
                                } catch {
                                    if ($isCli -and (Test-PhpCliExit $_)) { throw }
                                    $exObj = Get-PhpThrown $_
                                    if ($null -eq $exObj) { throw }
                                    Remove-PhpCaughtThrown $_
                                    if ($null -eq $gcChainEx) {
                                        $gcChainEx = $exObj
                                    } else {
                                        Link-PhpExceptionPrevious $exObj $gcChainEx
                                        $gcChainEx = $exObj
                                    }
                                }
                            }
                        }
                    } finally {
                        $state.GcDestructorTime += $dtorSw.Elapsed.TotalSeconds
                        if ($state.TrackedObjects.Count -gt 0 -or $state.TrackedArrays.Count -gt 0) {
                            $freeSw = [System.Diagnostics.Stopwatch]::StartNew()
                            Reclaim-PhpUnreachableObjects $extraRoot1 $extraRoot2 $true $false $true
                            $collectedCount += [long]$state['LastGcCollected']
                            $state.GcFreeTime += $freeSw.Elapsed.TotalSeconds
                        }
                    }
                    if ($null -ne $gcChainEx) {
                        Throw-PhpObject $gcChainEx
                    }
                }
            } finally {
                Remove-PhpReferenceTemporaryRoots $reclaimExtraRootMark
                $state.InReclaim = $false
            }
            if ($collectCycles -and -not $sweepOnly) {
                Update-PhpHasDestructibleTracked
            }
            if ($collectCycles -and -not $sweepOnly -and $removedWeakMapValues -and ($state.TrackedObjects.Count -gt 0 -or $state.TrackedArrays.Count -gt 0)) {
                Reclaim-PhpUnreachableObjects $extraRoot1 $extraRoot2 $true $false $false
                $collectedCount += [long]$state['LastGcCollected']
            }
            if ($collectCycles -and -not $sweepOnly -and [bool]$state.GcEnabled) {
                $state.GcCycleThreshold = [Math]::Max([long]10000, [long]$state.TrackedObjects.Count * 2)
            }
            $state['LastGcCollected'] = $collectedCount
        }
        function Parse-PhpQuantity([string]$raw) {
            if ($null -eq $raw) { return [long]0 }
            $t = $raw.Trim()
            if ($t.Length -eq 0) { return [long]0 }
            if ($t -ceq '-1') { return [long]-1 }
            $m = [regex]::Match($t, '^([+-]?\d+)\s*([kKmMgGtT])?')
            if (-not $m.Success) { return [long]0 }
            [decimal]$num = 0
            if (-not [decimal]::TryParse($m.Groups[1].Value, [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$num)) {
                return [long]::MaxValue
            }
            $unit = $m.Groups[2].Value.ToLowerInvariant()
            $mult = switch ($unit) {
                'k' { [decimal]1024 }
                'm' { [decimal]1048576 }
                'g' { [decimal]1073741824 }
                't' { [decimal]1099511627776 }
                default { [decimal]1 }
            }
            $prod = $num * $mult
            if ($prod -lt -1) { return [long]-1 }
            if ($prod -gt [decimal][long]::MaxValue) { return [long]::MaxValue }
            return [long]$prod
        }
        function Add-PhpMemoryAllocation([long]$bytes, [bool]$allowDefer = $false) {
            if ($bytes -le 0 -or $null -eq $state -or -not $state.ContainsKey('MemoryBytes')) { return }
            $aligned = ($bytes + 15) -band (-bnot [long]15)
            $next = $state.MemoryBytes + $aligned
            $lim = [long]$state.MemoryLimitBytes
            if ($lim -ge 0 -and $next -gt $lim) {
                if ($allowDefer -and $next -le ($lim * 2)) {
                    $state.MemoryBytes = $next
                    if ($next -gt $state.PeakMemoryBytes) { $state.PeakMemoryBytes = $next }
                    $state['PendingOomBytes'] = [Math]::Max($aligned, $bytes)
                    $state['PendingOomLine'] = [long]$state.Line
                    return
                }
                Throw-PhpRuntimeFatalError ('Allowed memory size of ' + $lim + ' bytes exhausted (tried to allocate ' + ([Math]::Max($aligned, $bytes)) + ' bytes)')
            }
            $state.MemoryBytes = $next
            if ($next -gt $state.PeakMemoryBytes) { $state.PeakMemoryBytes = $next }
        }
        function Test-PhpPendingOom {
            if ($null -ne $state -and $state.ContainsKey('PendingOomBytes') -and [long]$state['PendingOomBytes'] -gt 0) {
                $pb = [long]$state['PendingOomBytes']
                $pl = [long]$state['PendingOomLine']
                $state['PendingOomBytes'] = [long]0
                $state['PendingOomLine'] = [long]0
                if ($pl -gt 0) { $state.Line = $pl }
                $lim = [long]$state.MemoryLimitBytes
                Throw-PhpRuntimeFatalError ('Allowed memory size of ' + $lim + ' bytes exhausted (tried to allocate ' + $pb + ' bytes)')
            }
        }
        function Free-PhpMemoryAllocation([long]$bytes) {
            if ($bytes -le 0 -or $null -eq $state -or -not $state.ContainsKey('MemoryBytes')) { return }
            $aligned = ($bytes + 15) -band (-bnot [long]15)
            $after = $state.MemoryBytes - $aligned
            $state.MemoryBytes = if ($after -lt 393216) { [long]393216 } else { $after }
        }
        function Check-PhpExecutionTimeout {
            if ($null -eq $state -or -not $state.ContainsKey('MaxExecSeconds')) { return }
            $maxSec = [long]$state.MaxExecSeconds
            if ($maxSec -gt 0 -and $null -ne $state.ExecStopwatch -and $state.ExecStopwatch.Elapsed.TotalSeconds -ge $maxSec) {
                $plural = if ($maxSec -eq 1) { '' } else { 's' }
                Throw-PhpRuntimeFatalError ('Maximum execution time of ' + $maxSec + ' second' + $plural + ' exceeded')
            }
        }
        function Trigger-PhpObReentrantFatal([string]$caller) {
            $state['ObDeactivated'] = $true
            $state['InObHandler'] = $false
            if ($state.ContainsKey('OutputBuffers')) {
                $state.OutputBuffers.Clear()
            }
            if ($state.TrackedObjects.Count -gt 0) {
                $prevObClean = [bool]$state['InObReentrantCleanup']
                $state['InObReentrantCleanup'] = $true
                try { [void](Reclaim-PhpUnreachableObjects $null $null $true $false) }
                finally { $state['InObReentrantCleanup'] = $prevObClean }
            }
            Throw-PhpRuntimeFatalError ($caller + '(): Cannot use output buffering in output buffering display handlers')
        }
        function Throw-PhpRuntimeFatalError([string]$message, [string]$legacyText = '') {
            if (-not $isCli) {
                Throw-PhpError 'Error' $message $(if ($legacyText.Length -gt 0) { $legacyText } else { 'ALL PHP: ' + $message })
            }
            if ($null -ne $state -and $state.ContainsKey('OutputBuffers')) {
                $state.OutputBuffers.Clear()
            }
            $fatalFile = if ($null -ne $state) { [string]$state.ScriptName } else { 'Unknown' }
            $fatalLine = if ($null -ne $state) { [long]$state.Line } else { [long]0 }
            if ($null -ne $state -and -not [string]::IsNullOrEmpty([string]$state.ClassContext) -and
                $state.Classes.ContainsKey($state.ClassContext) -and
                $state.Classes[$state.ClassContext].PSObject.Properties['IsInternalPrelude'] -and
                [bool]$state.Classes[$state.ClassContext].IsInternalPrelude -and
                $state.CallStack.Count -gt 0) {
                for ($fi = $state.CallStack.Count - 1; $fi -ge 0; $fi--) {
                    $cFr = $state.CallStack[$fi]
                    if ($null -eq $cFr) { continue }
                    if ($cFr.PSObject.Properties['IsInternalCallback'] -and [bool]$cFr.IsInternalCallback) { continue }
                    $frNameStr = if ($cFr.PSObject.Properties['Name']) { [string]$cFr.Name } else { '' }
                    $frCls = ''
                    $frSep = $frNameStr.IndexOf('::')
                    if ($frSep -le 0) { $frSep = $frNameStr.IndexOf('->') }
                    if ($frSep -gt 0) { $frCls = $frNameStr.Substring(0, $frSep) }
                    $frIsInternalCls = (-not [string]::IsNullOrEmpty($frCls) -and $state.Classes.ContainsKey($frCls) -and $state.Classes[$frCls].PSObject.Properties['IsInternalPrelude'] -and [bool]$state.Classes[$frCls].IsInternalPrelude)
                    if ($cFr.PSObject.Properties['Line'] -and [long]$cFr.Line -gt 0 -and
                        $cFr.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$cFr.SourcePath)) {
                        $fatalFile = [string]$cFr.SourcePath
                        $fatalLine = [long]$cFr.Line
                    }
                    if (-not $frIsInternalCls) { break }
                }
            }
            if ($null -ne $state) {
                $state['PendingOomBytes'] = [long]0
                $state['PendingOomLine'] = [long]0
                if ($message -like 'Allowed memory size*exhausted*' -and $state.ContainsKey('MemoryLimitBytes') -and [long]$state['MemoryLimitBytes'] -ge 0) {
                    $state['MemoryLimitBytes'] = [long]-1
                }
                $state['LastError'] = @{
                    type = [long]1
                    message = (To-PhpBytes $message)
                    file = (To-PhpBytes $fatalFile)
                    line = [long]$fatalLine
                }
            }
            Write-PhpBytesDirect ([AllPhp.ByteValues.PhpBytes]::FromUtf8('Fatal error: ' + $message + ' in ' + $fatalFile + ' on line ' + $fatalLine + "`n")) $true
            $CliContext['ExitCode'] = [long]255
            $CliContext['Terminated'] = $true
            $CliContext['TerminationReason'] = 'fatal_error'
            $signal = [System.Exception]::new('ALL PHP: private runtime fatal')
            $signal.Data['AllPhpCliExit'] = $cliExitToken
            throw $signal
        }
