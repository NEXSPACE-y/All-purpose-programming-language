        function Resolve-PhpNamespaceTokens($tokens, $lines) {
            $total = $tokens.Count
            $declFunctions = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            $declConsts = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Constant)
            $outTokens = [System.Collections.Generic.List[string]]::new()
            $outLines = [System.Collections.Generic.List[int]]::new()
            $outFallbacks = [System.Collections.Generic.Dictionary[int,string]]::new()
            $outLeadingSlash = [System.Collections.Generic.HashSet[int]]::new()
            $outDocs = [System.Collections.Generic.Dictionary[int,string]]::new()
            $outSourceNames = [System.Collections.Generic.Dictionary[int,string]]::new()
            foreach ($pass in 1, 2) {
                $seenNamespace = $false
                $ns = ''
                $nsStyle = ''
                $seenTopCodeBeforeNs = $false
                $inBracketedNs = $false
                $inDeclareHeader = $false
                $declareParenDepth = 0
                $expectDeclareSemi = $false
                $depth = 0
                $classStack = [System.Collections.Generic.Stack[int]]::new()
                $nsStack = [System.Collections.Generic.Stack[int]]::new()
                $nsLineStack = [System.Collections.Generic.Stack[long]]::new()
                $pendingClass = $false
                $classList = $false
                $attrDepth = 0
                $attrParenDepth = 0
                $expectAttrName = $false
                $useClass = [System.Collections.Generic.Dictionary[string,string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                $useFunc = [System.Collections.Generic.Dictionary[string,string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                $useConst = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::Ordinal)
                $nsDeclConsts = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Constant)
                $nsDeclFuncs = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                $nsDeclClasses = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                $prefix = { param($name) if ($ns.Length -gt 0) { return ($ns + '\' + $name) }; return $name }
                $qualify = {
                    param($name)   # shared rules for names that are not unqualified
                    if ($name.StartsWith('\')) { return $name.Substring(1) }
                    if ($name.StartsWith('namespace\', [System.StringComparison]::OrdinalIgnoreCase)) {
                        return (& $prefix $name.Substring(10))
                    }
                    $cut = $name.IndexOf('\')
                    if ($cut -gt 0) {
                        $head = $name.Substring(0, $cut)
                        if ($useClass.ContainsKey($head)) { return ($useClass[$head] + $name.Substring($cut)) }
                        return (& $prefix $name)
                    }
                    return $null
                }
                $resolveClass = {
                    param($name)
                    $q = & $qualify $name
                    if ($null -ne $q) { return $q }
                    if ($phpReservedNames.Contains($name)) { return $name }
                    if ($useClass.ContainsKey($name)) { return $useClass[$name] }
                    return (& $prefix $name)
                }
                $resolveFunc = {
                    param($name)
                    $q = & $qualify $name
                    if ($null -ne $q) { return $q }
                    if ($useFunc.ContainsKey($name)) { return $useFunc[$name] }
                    return (& $prefix $name)
                }
                $resolveConst = {
                    param($name)
                    $q = & $qualify $name
                    if ($null -ne $q) { return $q }
                    if ($useConst.ContainsKey($name)) { return $useConst[$name] }
                    return (& $prefix $name)
                }
                for ($i = 0; $i -lt $total; $i++) {
                    $t = $tokens[$i]
                    $prev = if ($i -gt 0) { $tokens[$i - 1] } else { '' }
                    $next = if ($i + 1 -lt $total) { $tokens[$i + 1] } else { '' }
                    $inClass = ($classStack.Count -gt 0)
                    $atMember = ($inClass -and $depth -eq $classStack.Peek())
                    $emit = $t
                    $fallback = $null
                    $wasInDeclare = ($inDeclareHeader -or $declareParenDepth -gt 0 -or $expectDeclareSemi)
                    if ($inDeclareHeader -and $t -ceq '(') {
                        $inDeclareHeader = $false
                        $declareParenDepth = 1
                    } elseif ($declareParenDepth -gt 0) {
                        if ($t -ceq '(') { $declareParenDepth++ }
                        elseif ($t -ceq ')') {
                            $declareParenDepth--
                            if ($declareParenDepth -eq 0) { $expectDeclareSemi = $true }
                        }
                    } elseif ($expectDeclareSemi) {
                        $expectDeclareSemi = $false
                    }
                    if ($t -ceq '#[') {
                        $attrDepth++
                        $expectAttrName = $true
                    } elseif ($attrDepth -gt 0 -and $t -ceq '[') {
                        $attrDepth++
                    } elseif ($attrDepth -gt 0 -and $t -ceq ']') {
                        $attrDepth--
                        if ($attrDepth -le 0) { $attrDepth = 0; $attrParenDepth = 0; $expectAttrName = $false }
                    } elseif ($attrDepth -gt 0 -and $t -ceq '(') {
                        $attrParenDepth++
                        $expectAttrName = $false
                    } elseif ($attrDepth -gt 0 -and $t -ceq ')') {
                        if ($attrParenDepth -gt 0) { $attrParenDepth-- }
                    } elseif ($attrDepth -gt 0 -and $attrParenDepth -eq 0 -and $t -ceq ',') {
                        $expectAttrName = $true
                    } elseif ($t -ceq '{') {
                        $depth++
                        if ($pendingClass) { $classStack.Push($depth); $pendingClass = $false }
                        $classList = $false
                    } elseif ($t -ceq '}') {
                        if ($nsStack.Count -gt 0 -and $depth -eq $nsStack.Peek()) {
                            [void]$nsStack.Pop()
                            if ($nsLineStack.Count -gt 0) { [void]$nsLineStack.Pop() }
                            $ns = ''
                            $inBracketedNs = $false
                            $useClass.Clear(); $useFunc.Clear(); $useConst.Clear(); $nsDeclConsts.Clear(); $nsDeclFuncs.Clear(); $nsDeclClasses.Clear()
                            continue
                        }
                        if ($inClass -and $depth -eq $classStack.Peek()) { [void]$classStack.Pop() }
                        $depth--
                    } elseif ($t -ceq ';') {
                        $classList = $false
                    } elseif ($phpNameRx.IsMatch($t)) {
                        $lower = (ConvertTo-PhpAsciiLower $t)
                        # Reserved words are legal as constant, method and member names ("const USE",
                        # "function namespace()", "namespace as bar"); in those positions they are plain names.
                        $isMember = ($prev -ceq '->' -or $prev -ceq '?->' -or $prev -ceq '::')
                        $isTraitAdaptAliasTarget = $false
                        if ($inClass -and -not $isMember) {
                            for ($bk = $i - 1; $bk -ge 0 -and $bk -ge ($i - 5); $bk--) {
                                $bt = $tokens[$bk]
                                if ($bt -ceq ';' -or $bt -ceq '{' -or $bt -ceq '}') { break }
                                if ($bt -ieq 'as') { $isTraitAdaptAliasTarget = $true; break }
                                if ($bt -in @('public','protected','private','final')) { continue }
                                break
                            }
                        }
                        $plainName = ($prev -ieq 'const' -or $prev -ieq 'function' -or $prev -ieq 'as' -or
                            $prev -ieq 'case' -or $isTraitAdaptAliasTarget -or ($inClass -and ($next -ieq 'as' -or $next -ieq 'insteadof')))
                        $startsStatement = ($prev -ceq '' -or $prev -ceq ';' -or $prev -ceq '{' -or $prev -ceq '}' -or $state.InlineHtml.ContainsKey($prev))
                        if ($wasInDeclare) {
                            if ($pass -eq 2) { [void]$outTokens.Add($t); [void]$outLines.Add($lines[$i]) }
                            continue
                        } elseif (-not $isMember -and -not $plainName -and $startsStatement -and
                            $lower -ceq 'declare' -and $next -ceq '(') {
                            if ($seenNamespace -and ($i + 2 -lt $total) -and $tokens[$i + 2] -ieq 'strict_types') {
                                $stMsg = 'strict_types declaration must be the very first statement in the script'
                                $stLine = [long]$lines[$i]
                                $stDiag = [pscustomobject]@{Type='CompileError';Reason='strict_types_placement';Message=$stMsg;SourcePath=$state.ScriptName;Line=$stLine;NoFatalBacktrace=$true}
                                $state.SourceCompileDiagnostic = $stDiag
                                if ($isCli) { $CliContext['CompileError'] = $stDiag }
                                throw ('ALL PHP: ' + $stMsg)
                            }
                            $inDeclareHeader = $true
                        } elseif (-not $isMember -and -not $plainName -and $startsStatement -and
                            $lower -ceq 'namespace' -and $next -cne '(') {
                            # namespace A\B;   namespace A\B { ... }   namespace { ... }
                            $j = $i + 1
                            $name = ''
                            $nameLine = [long]$lines[$i]
                            if ($j -lt $total -and $tokens[$j] -cne '{' -and $tokens[$j] -cne ';') {
                                $name = $tokens[$j]
                                $nameLine = [long]$lines[$j]
                                $j++
                            }
                            if ($name -ieq 'namespace') {
                                $message = "Cannot use '" + $name + "' as namespace name"
                                $state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='namespace_name_namespace';Message=$message;SourcePath=$state.ScriptName;Line=[long]$lines[$i];NoFatalBacktrace=$true}
                                if ($isCli) {
                                    $CliContext['CompileError'] = [pscustomobject]@{
                                        Type='CompileError'; Reason='namespace_name_namespace'; Message=$message
                                        SourcePath=$state.ScriptName; Line=[long]$lines[$i]; NoFatalBacktrace=$true
                                    }
                                }
                                throw ('ALL PHP: ' + $message)
                            }
                            if ($name.StartsWith('namespace\', [System.StringComparison]::OrdinalIgnoreCase)) {
                                Throw-PhpLiteralParseError ('syntax error, unexpected namespace-relative name "' + $name + '", expecting "{"') $nameLine
                            }
                            $isBracketed = ($j -lt $total -and $tokens[$j] -ceq '{')
                            if (($nsStyle -ceq 'bracketed' -and -not $isBracketed) -or ($nsStyle -ceq 'unbracketed' -and $isBracketed)) {
                                $message = 'Cannot mix bracketed namespace declarations with unbracketed namespace declarations'
                                $state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='namespace_mix';Message=$message;SourcePath=$state.ScriptName;Line=[long]$lines[$i];NoFatalBacktrace=$true}
                                if ($isCli) {
                                    $CliContext['CompileError'] = [pscustomobject]@{
                                        Type='CompileError'; Reason='namespace_mix'; Message=$message
                                        SourcePath=$state.ScriptName; Line=[long]$lines[$i]; NoFatalBacktrace=$true
                                    }
                                }
                                throw ('ALL PHP: ' + $message)
                            }
                            if ($inBracketedNs) {
                                $message = 'Namespace declarations cannot be nested'
                                $state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='namespace_nested';Message=$message;SourcePath=$state.ScriptName;Line=[long]$lines[$i];NoFatalBacktrace=$true}
                                if ($isCli) {
                                    $CliContext['CompileError'] = [pscustomobject]@{
                                        Type='CompileError'; Reason='namespace_nested'; Message=$message
                                        SourcePath=$state.ScriptName; Line=[long]$lines[$i]; NoFatalBacktrace=$true
                                    }
                                }
                                throw ('ALL PHP: ' + $message)
                            }
                            if (-not $seenNamespace -and ($seenTopCodeBeforeNs -or ($i -gt 0 -and $state.InlineHtml.ContainsKey($tokens[0])))) {
                                $message = 'Namespace declaration statement has to be the very first statement or after any declare call in the script'
                                $state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='namespace_after_inline_html';Message=$message;SourcePath=$state.ScriptName;Line=[long]$lines[$i];NoFatalBacktrace=$true}
                                if ($isCli) {
                                    $CliContext['CompileError'] = [pscustomobject]@{
                                        Type='CompileError'; Reason='namespace_after_inline_html'; Message=$message
                                        SourcePath=$state.ScriptName; Line=[long]$lines[$i]; NoFatalBacktrace=$true
                                    }
                                }
                                throw ('ALL PHP: '+$message)
                            }
                            $seenNamespace = $true
                            $nsStyle = if ($isBracketed) { 'bracketed' } else { 'unbracketed' }
                            $inBracketedNs = $isBracketed
                            $ns = $name.TrimStart('\')
                            $useClass.Clear(); $useFunc.Clear(); $useConst.Clear(); $nsDeclConsts.Clear(); $nsDeclFuncs.Clear(); $nsDeclClasses.Clear()
                            if ($isBracketed) { $nsStack.Push($depth); $nsLineStack.Push([long]$lines[$j]) }
                            $i = $j
                            continue
                        } elseif (-not $wasInDeclare -and $depth -eq 0 -and $nsStack.Count -eq 0) {
                            if ($nsStyle -ceq 'bracketed' -and -not $inBracketedNs) {
                                $message = 'No code may exist outside of namespace {}'
                                $state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='code_outside_namespace';Message=$message;SourcePath=$state.ScriptName;Line=[long]$lines[$i];NoFatalBacktrace=$true}
                                if ($isCli) {
                                    $CliContext['CompileError'] = [pscustomobject]@{
                                        Type='CompileError'; Reason='code_outside_namespace'; Message=$message
                                        SourcePath=$state.ScriptName; Line=[long]$lines[$i]; NoFatalBacktrace=$true
                                    }
                                }
                                throw ('ALL PHP: ' + $message)
                            }
                            if (-not $seenNamespace) { $seenTopCodeBeforeNs = $true }
                        }
                        if (-not $isMember -and -not $plainName -and $startsStatement -and
                            $lower -ceq 'use' -and -not $inClass -and $next -cne '(') {
                            # use A\B;  use A\B as C;  use function A\f;  use const A\C;  use A\{B, C as D};
                            $kind = 'class'
                            $j = $i + 1
                            if ($tokens[$j] -ieq 'function') { $kind = 'function'; $j++ }
                            elseif ($tokens[$j] -ieq 'const') { $kind = 'const'; $j++ }
                            # PHP attributes the entire import list to its first target token.
                            $importLine = [long]$lines[$j]
                            $group = ''
                            $inGroup = $false
                            $groupItemCount = 0
                            $justSawComma = $false
                            $isUnmixedGroup = ($kind -ne 'class')
                            $groupExpectIdent = if ($isUnmixedGroup) { 'expecting identifier or namespaced name' } else { 'expecting identifier or namespaced name or "function" or "const"' }
                            while ($j -lt $total -and $tokens[$j] -cne ';') {
                                $item = $tokens[$j]
                                if ($item -ceq ',' ) {
                                    if ($inGroup) {
                                        if ($groupItemCount -eq 0) {
                                            $msg = 'syntax error, unexpected token ",", ' + $groupExpectIdent
                                            $errLn = [long]$lines[$j]
                                            if ($isCli) { $CliContext['CompileError'] = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$msg; SourcePath=$state.ScriptName; Line=$errLn } }
                                            if (-not $isCli) { $state.SourceCompileDiagnostic = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$msg; SourcePath=$state.ScriptName; Line=$errLn } }
                                            throw ('ALL PHP: ' + $msg)
                                        }
                                        if ($justSawComma) {
                                            $msg = 'syntax error, unexpected token ",", expecting "}"'
                                            $errLn = [long]$lines[$j]
                                            if ($isCli) { $CliContext['CompileError'] = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$msg; SourcePath=$state.ScriptName; Line=$errLn } }
                                            if (-not $isCli) { $state.SourceCompileDiagnostic = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$msg; SourcePath=$state.ScriptName; Line=$errLn } }
                                            throw ('ALL PHP: ' + $msg)
                                        }
                                        $justSawComma = $true
                                    }
                                    $j++; continue
                                }
                                if ($item -ceq '}') {
                                    if ($inGroup -and $groupItemCount -eq 0) {
                                        $msg = 'syntax error, unexpected token "}", ' + $groupExpectIdent
                                        $errLn = [long]$lines[$j]
                                        if ($isCli) { $CliContext['CompileError'] = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$msg; SourcePath=$state.ScriptName; Line=$errLn } }
                                        if (-not $isCli) { $state.SourceCompileDiagnostic = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$msg; SourcePath=$state.ScriptName; Line=$errLn } }
                                        throw ('ALL PHP: ' + $msg)
                                    }
                                    $inGroup = $false; $group = ''; $justSawComma = $false; $j++; continue
                                }
                                if ($item -ceq '{') {
                                    $errMsg = if ($inGroup) { 'syntax error, unexpected token "{", expecting "}"' } else { 'syntax error, unexpected token "{"' }
                                    $errLn = [long]$lines[$j]
                                    if ($isCli) { $CliContext['CompileError'] = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$errMsg; SourcePath=$state.ScriptName; Line=$errLn } }
                                    if (-not $isCli) { $state.SourceCompileDiagnostic = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$errMsg; SourcePath=$state.ScriptName; Line=$errLn } }
                                    throw ('ALL PHP: ' + $errMsg)
                                }
                                $itemKind = $kind
                                if ($item -ieq 'function' -or $item -ieq 'const') {
                                    if ($inGroup) {
                                        if ($isUnmixedGroup) {
                                            $errMsg = 'syntax error, unexpected token "' + (ConvertTo-PhpAsciiLower $item) + '", expecting "}"'
                                            $errLn = [long]$lines[$j]
                                            if ($isCli) { $CliContext['CompileError'] = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$errMsg; SourcePath=$state.ScriptName; Line=$errLn } }
                                            if (-not $isCli) { $state.SourceCompileDiagnostic = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$errMsg; SourcePath=$state.ScriptName; Line=$errLn } }
                                            throw ('ALL PHP: ' + $errMsg)
                                        }
                                        if ($group.Length -gt 0) {
                                            $itemKind = ConvertTo-PhpAsciiLower $item
                                            $j++
                                            $item = $tokens[$j]
                                        }
                                    }
                                }
                                if (-not $inGroup -and $j + 2 -lt $total -and $tokens[$j + 1] -ceq '\' -and $tokens[$j + 2] -ceq '{') {
                                    $group = $item.TrimStart('\')
                                    if (-not $group.EndsWith('\')) { $group += '\' }
                                    $inGroup = $true; $groupItemCount = 0; $justSawComma = $false
                                    $j += 3
                                    continue
                                }
                                if ($j + 1 -lt $total -and $tokens[$j + 1] -ceq '{') {
                                    if ($inGroup) {
                                        $errMsg = 'syntax error, unexpected token "{", expecting "}"'
                                        $errLn = [long]$lines[$j + 1]
                                        if ($isCli) { $CliContext['CompileError'] = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$errMsg; SourcePath=$state.ScriptName; Line=$errLn } }
                                        if (-not $isCli) { $state.SourceCompileDiagnostic = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$errMsg; SourcePath=$state.ScriptName; Line=$errLn } }
                                        throw ('ALL PHP: ' + $errMsg)
                                    }
                                    $group = $item.TrimStart('\')
                                    if (-not $group.EndsWith('\')) { $group += '\' }
                                    $inGroup = $true; $groupItemCount = 0; $justSawComma = $false
                                    $j += 2
                                    continue
                                }
                                if ($inGroup -and $j + 2 -lt $total -and $tokens[$j + 1] -ceq '\' -and $tokens[$j + 2] -ceq '{') {
                                    $errMsg = 'syntax error, unexpected token "{", expecting "}"'
                                    $errLn = [long]$lines[$j + 2]
                                    if ($isCli) { $CliContext['CompileError'] = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$errMsg; SourcePath=$state.ScriptName; Line=$errLn } }
                                    if (-not $isCli) { $state.SourceCompileDiagnostic = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$errMsg; SourcePath=$state.ScriptName; Line=$errLn } }
                                    throw ('ALL PHP: ' + $errMsg)
                                }
                                if ($inGroup -and $item.StartsWith('\')) {
                                    $errMsg = 'syntax error, unexpected fully qualified name "' + $item + '", ' + $groupExpectIdent
                                    $errLn = [long]$lines[$j]
                                    if ($isCli) { $CliContext['CompileError'] = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$errMsg; SourcePath=$state.ScriptName; Line=$errLn } }
                                    if (-not $isCli) { $state.SourceCompileDiagnostic = [pscustomobject]@{ Type='ParseError'; Reason='group_use_syntax'; Message=$errMsg; SourcePath=$state.ScriptName; Line=$errLn } }
                                    throw ('ALL PHP: ' + $errMsg)
                                }
                                $itemLine = [long]$lines[$j]
                                $target = $group + $item.TrimStart('\')
                                $alias = $target.Substring($target.LastIndexOf('\') + 1)
                                $j++
                                $hasAlias = $false
                                if ($j + 1 -lt $total -and $tokens[$j] -ieq 'as') { $alias = $tokens[$j + 1]; $j += 2; $hasAlias = $true }
                                if ($itemKind -eq 'class') {
                                    $aliasLowUse = ConvertTo-PhpAsciiLower $alias
                                    if ($aliasLowUse -in @('int','float','string','bool','true','false','null','void','iterable','object','mixed','never','self','parent')) {
                                        $message = "Cannot use " + $target + " as " + $alias + " because '" + $alias + "' is a special class name"
                                        if ($isCli) {
                                            $CliContext['CompileError'] = [pscustomobject]@{
                                                Type='CompileError'; Reason='reserved_class_alias'; ImportKind='class'
                                                Target=$target; Alias=$alias; Message=$message
                                                SourcePath=$state.ScriptName; Line=$importLine; NoFatalBacktrace=$true
                                            }
                                        }
                                        if (-not $isCli) { $state.SourceCompileDiagnostic = [pscustomobject]@{ Type='CompileError'; Reason='reserved_class_alias'; Message=$message; SourcePath=$state.ScriptName; Line=$importLine; NoFatalBacktrace=$true } }
                                        throw ('ALL PHP: ' + $message)
                                    }
                                }
                                $imports = if ($itemKind -eq 'function') { $useFunc }
                                    elseif ($itemKind -eq 'const') { $useConst } else { $useClass }
                                $isDupImport = $imports.ContainsKey($alias) -or ($itemKind -eq 'const' -and $nsDeclConsts.Contains($alias) -and -not (Test-PhpNameEqual $target (& $prefix $alias))) -or ($itemKind -eq 'function' -and $nsDeclFuncs.Contains($alias) -and -not (Test-PhpNameEqual $target (& $prefix $alias))) -or ($itemKind -eq 'class' -and $nsDeclClasses.Contains($alias) -and -not (Test-PhpNameEqual $target (& $prefix $alias)))
                                if ($isDupImport) {
                                    $label = if ($itemKind -eq 'class') { '' } else { $itemKind + ' ' }
                                    $message = 'Cannot use ' + $label + $target + ' as ' + $alias +
                                        ' because the name is already in use'
                                    if ($isCli) {
                                        $CliContext['CompileError'] = [pscustomobject]@{
                                            Type='CompileError'; Reason='duplicate_import'; ImportKind=$itemKind
                                            Target=$target; Alias=$alias; Message=$message
                                            SourcePath=$state.ScriptName; Line=$importLine; NoFatalBacktrace=$true
                                        }
                                    }
                                    if(-not$isCli){$state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='duplicate_import';Message=$message;SourcePath=$state.ScriptName;Line=$importLine;NoFatalBacktrace=$true}}
                                    throw ('ALL PHP: ' + $message)
                                }
                                if ($pass -eq 2 -and [string]::IsNullOrEmpty($ns) -and -not $inGroup -and -not $hasAlias -and -not $target.Contains('\')) {
                                    [void]$state.LiteralWarnings.Add([pscustomobject]@{
                                        Level=[long]2
                                        Message=("The use statement with non-compound name '" + $target + "' has no effect")
                                        Line=$itemLine
                                    })
                                }
                                $imports[$alias] = $target
                                if ($inGroup) { $groupItemCount++; $justSawComma = $false }
                            }
                            $i = $j
                            continue
                        }
                        if ($attrDepth -gt 0 -and $attrParenDepth -eq 0 -and $expectAttrName) {
                            $emit = & $resolveClass $t
                            $expectAttrName = $false
                        } elseif ($isMember) {
                            # member name: never resolved
                        } elseif ($inClass -and ($isTraitAdaptAliasTarget -or $prev -ieq 'as' -or $next -ieq 'as' -or $next -ieq 'insteadof')) {
                            # trait adaptation identifier / alias name: never resolved
                        } elseif ($lower -ceq '__namespace__' -and -not $plainName) {
                            $emit = "'" + $ns.Replace('\', '\\') + "'"
                        } elseif (-not $plainName -and -not $t.Contains('\') -and $phpReservedNames.Contains($t) -and
                                  -not (($prev -ieq 'class' -or $prev -ieq 'interface' -or $prev -ieq 'trait') -and $lower -cnotin @('extends','implements')) -and
                                  -not ($prev -ieq 'enum' -and $lower -cnotin @('extends','implements') -and ($i -lt 2 -or $tokens[$i - 2] -cnotin @('class','interface','trait'))) -and
                                  ($lower -cne 'enum' -or ($phpNameRx.IsMatch($next) -and $i + 2 -lt $total -and $tokens[$i + 2] -in @('{',':','implements')))) {
                            if ($lower -in @('class','interface','trait','enum')) {
                                $pendingClass = $true
                            }
                            if ($lower -in @('extends','implements')) { $classList = $true }
                            if ($lower -ceq 'use' -and $atMember) { $classList = $true }
                        } elseif ($next -ceq '::') {
                            $resolved = & $resolveClass $t
                            if ($i + 2 -lt $total -and $tokens[$i + 2] -ieq 'class' -and
                                ($i + 3 -ge $total -or $tokens[$i + 3] -cne '(') -and
                                (-not $phpReservedNames.Contains($t) -or $lower -ceq 'enum')) {
                                $emit = "'" + $resolved.Replace('\', '\\') + "'"
                                if ($pass -eq 2) { [void]$outTokens.Add($emit); [void]$outLines.Add($lines[$i]) }
                                $i += 2
                                continue
                            }
                            $emit = $resolved
                        } elseif ($prev -ieq 'class' -or $prev -ieq 'interface' -or $prev -ieq 'trait' -or $prev -ieq 'enum') {
                            if ($useClass.ContainsKey($t) -and -not (Test-PhpNameEqual $useClass[$t] (& $prefix $t))) {
                                $declKindWord = ConvertTo-PhpAsciiLower $prev
                                $declFullName = & $prefix $t
                                $message = 'Cannot redeclare ' + $declKindWord + ' ' + $declFullName + ' (previously declared as local import)'
                                if ($isCli) {
                                    $CliContext['CompileError'] = [pscustomobject]@{
                                        Type='CompileError'; Reason='duplicate_import'; ImportKind='class'
                                        Target=$declFullName; Alias=$t; Message=$message
                                        SourcePath=$state.ScriptName; Line=[long]$lines[$i]
                                    }
                                }
                                if(-not$isCli){$state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='duplicate_import';Message=$message;SourcePath=$state.ScriptName;Line=[long]$lines[$i]}}
                                throw ('ALL PHP: ' + $message)
                            }
                            [void]$nsDeclClasses.Add($t)
                            $emit = & $prefix $t
                        } elseif ($prev -ieq 'function' -or ($prev -ceq '&' -and $i -gt 1 -and $tokens[$i - 2] -ieq 'function')) {
                            if (-not $atMember) {
                                if ($useFunc.ContainsKey($t) -and -not (Test-PhpNameEqual $useFunc[$t] (& $prefix $t))) {
                                    $declFullName = & $prefix $t
                                    $message = 'Cannot redeclare function ' + $declFullName + '() (previously declared as local import)'
                                    if ($isCli) {
                                        $CliContext['CompileError'] = [pscustomobject]@{
                                            Type='CompileError'; Reason='duplicate_import'; ImportKind='function'
                                            Target=$declFullName; Alias=$t; Message=$message
                                            SourcePath=$state.ScriptName; Line=[long]$lines[$i]
                                        }
                                    }
                                    if(-not$isCli){$state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='duplicate_import';Message=$message;SourcePath=$state.ScriptName;Line=[long]$lines[$i]}}
                                    throw ('ALL PHP: ' + $message)
                                }
                                [void]$nsDeclFuncs.Add($t)
                                $emit = & $prefix $t
                                if ($pass -eq 1) { [void]$declFunctions.Add($emit) }
                            }
                        } elseif ($prev -ieq 'const') {
                            if (-not $inClass) {
                                if ($t -ieq 'null' -or $t -ieq 'true' -or $t -ieq 'false') {
                                    $message = "Cannot redeclare constant '" + $t + "'"
                                    if ($isCli) {
                                        $CliContext['CompileError'] = [pscustomobject]@{
                                            Type='CompileError'; Reason='redeclare_const'; Message=$message
                                            SourcePath=$state.ScriptName; Line=[long]$lines[$i]; NoFatalBacktrace=$true
                                        }
                                    }
                                    if(-not$isCli){$state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='redeclare_const';Message=$message;SourcePath=$state.ScriptName;Line=[long]$lines[$i];NoFatalBacktrace=$true}}
                                    throw ('ALL PHP: ' + $message)
                                }
                                if ($useConst.ContainsKey($t) -and -not (Test-PhpNameEqual $useConst[$t] (& $prefix $t))) {
                                    $declFullName = & $prefix $t
                                    $message = 'Cannot declare const ' + $declFullName + ' because the name is already in use'
                                    if ($isCli) {
                                        $CliContext['CompileError'] = [pscustomobject]@{
                                            Type='CompileError'; Reason='duplicate_import'; ImportKind='const'
                                            Target=$declFullName; Alias=$t; Message=$message
                                            SourcePath=$state.ScriptName; Line=[long]$lines[$i]
                                        }
                                    }
                                    if(-not$isCli){$state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='duplicate_import';Message=$message;SourcePath=$state.ScriptName;Line=[long]$lines[$i]}}
                                    throw ('ALL PHP: ' + $message)
                                }
                                [void]$nsDeclConsts.Add($t)
                                $emit = & $prefix $t
                                if ($pass -eq 1) { [void]$declConsts.Add($emit) }
                            }
                        } elseif ($classList -or $prev -ieq 'new' -or $prev -ieq 'instanceof' -or
                                  $prev -ieq 'extends' -or $prev -ieq 'implements' -or $prev -ieq 'insteadof') {
                            $emit = & $resolveClass $t
                        } elseif ($prev -ieq 'goto' -or ($next -ceq ':' -and ($prev -ceq '(' -or $prev -ceq ',' -or $i -eq 0 -or $prev -in @(';','{','}',':','endif','endwhile','endfor','endforeach','endswitch','enddeclare')))) {
                            # label or named argument
                        } elseif ($prev -ieq 'case' -and $atMember) {
                            # enum case name
                        } elseif ($inClass -and ($lower -ceq 'get' -or $lower -ceq 'set') -and
                                  ($next -ceq '{' -or $next -ceq '=>' -or $next -ceq ';' -or $next -ceq '(')) {
                            # property hook
                        } else {
                            # A type? Look right for "... $variable", look left for "): Type" or "catch (Type".
                            $isType = $false
                            if ($next -cne '(') {
                                $k = $i + 1
                                while ($k -lt $total -and $tokens[$k] -in @('|','&','(',')','?')) {
                                    if ($tokens[$k] -in @('|','&')) {
                                        if ($k + 1 -lt $total -and ($phpNameRx.IsMatch($tokens[$k + 1]) -or $tokens[$k + 1] -in @('?','('))) {
                                            $k += 2; continue
                                        }
                                        break
                                    }
                                    $k++
                                }
                                if ($k -lt $total) {
                                    $after = $tokens[$k]
                                    if ($after.StartsWith('$')) { $isType = $true }
                                    elseif (($after -ceq '&' -or $after -ceq '...') -and $k + 1 -lt $total -and
                                            $tokens[$k + 1].StartsWith('$')) { $isType = $true }
                                }
                            }
                            if (-not $isType) {
                                $k = $i - 1
                                while ($k -ge 0 -and ($tokens[$k] -in @('|','&','(',')','?') -or $phpNameRx.IsMatch($tokens[$k]))) {
                                    if ($tokens[$k] -ceq '(') {
                                        if ($k -ge 1 -and ($tokens[$k - 1] -ceq ':' -or $tokens[$k - 1] -ceq '|')) { $k--; continue }
                                        break
                                    }
                                    if ($phpNameRx.IsMatch($tokens[$k])) {
                                        if ($k -ge 1 -and $tokens[$k - 1] -in @('|','&','(',':','?')) { $k--; continue }
                                        break
                                    }
                                    $k--
                                }
                                if ($k -ge 1 -and $tokens[$k] -ceq ':' -and $tokens[$k - 1] -ceq ')') {
                                    # "): Type" is a return type only when the parentheses belong to a
                                    # function signature (otherwise it is the else branch of a ternary).
                                    $m = $k - 1
                                    $nesting = 0
                                    while ($m -ge 0) {
                                        if ($tokens[$m] -ceq ')') { $nesting++ }
                                        elseif ($tokens[$m] -ceq '(') { $nesting--; if ($nesting -eq 0) { break } }
                                        $m--
                                    }
                                    if ($m -ge 1) {
                                        $before = $tokens[$m - 1]
                                        if ($before -ieq 'function' -or $before -ieq 'fn' -or $before -ieq 'use') { $isType = $true }
                                        elseif ($m -ge 2 -and $tokens[$m - 2] -ieq 'function') { $isType = $true }
                                        elseif ($m -ge 3 -and $tokens[$m - 2] -ceq '&' -and $tokens[$m - 3] -ieq 'function') { $isType = $true }
                                        elseif ($before -ceq '&' -and $m -ge 2 -and ($tokens[$m - 2] -ieq 'function' -or $tokens[$m - 2] -ieq 'fn')) { $isType = $true }
                                    }
                                }
                                elseif ($k -ge 1 -and $tokens[$k] -ceq '(' -and $tokens[$k - 1] -ieq 'catch') { $isType = $true }
                            }
                            if ($isType) {
                                $qType = & $qualify $t
                                if ($null -ne $qType) {
                                    $qTypeLower = ConvertTo-PhpAsciiLower $qType
                                    if ($t.StartsWith('\') -and $qTypeLower -in @('self','parent')) {
                                        $message = "'" + $t + "' is an invalid class name"
                                        if ($isCli) {
                                            $CliContext['CompileError'] = [pscustomobject]@{
                                                Type='CompileError'; Reason='invalid_class_name'; Message=$message
                                                SourcePath=$state.ScriptName; Line=[long]$lines[$i]
                                            }
                                        }
                                        if (-not $isCli) { $state.SourceCompileDiagnostic = [pscustomobject]@{ Type='CompileError'; Reason='invalid_class_name'; Message=$message; SourcePath=$state.ScriptName; Line=[long]$lines[$i] } }
                                        throw ('ALL PHP: ' + $message)
                                    }
                                    if (-not $qType.Contains('\') -and $qTypeLower -in @('int','float','bool','string','iterable','object','mixed','void','never','null','false','true','static')) {
                                        $message = "Type declaration '" + $qTypeLower + "' must be unqualified"
                                        if ($isCli) {
                                            $CliContext['CompileError'] = [pscustomobject]@{
                                                Type='CompileError'; Reason='qualified_scalar_type'; Message=$message
                                                SourcePath=$state.ScriptName; Line=[long]$lines[$i]
                                            }
                                        }
                                        if(-not$isCli){$state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='qualified_scalar_type';Message=$message;SourcePath=$state.ScriptName;Line=[long]$lines[$i]}}
                                        throw ('ALL PHP: ' + $message)
                                    }
                                }
                                if ($t.Contains('\') -and -not $t.StartsWith('\')) {
                                    $relSegs = $t.Split([char]'\')
                                    $relLastLow = ConvertTo-PhpAsciiLower $relSegs[$relSegs.Length - 1]
                                    if ($relLastLow -in @('int','float','bool','string','iterable','object','mixed','void','never','null','false','true')) {
                                        $message = 'Cannot use "' + $t + '" as a type name as it is reserved'
                                        if ($isCli) {
                                            $CliContext['CompileError'] = [pscustomobject]@{
                                                Type='CompileError'; Reason='reserved_relative_type'; Message=$message
                                                SourcePath=$state.ScriptName; Line=[long]$lines[$i]
                                            }
                                        }
                                        if (-not $isCli) { $state.SourceCompileDiagnostic = [pscustomobject]@{ Type='CompileError'; Reason='reserved_relative_type'; Message=$message; SourcePath=$state.ScriptName; Line=[long]$lines[$i] } }
                                        throw ('ALL PHP: ' + $message)
                                    }
                                }
                                if ($pass -eq 2 -and -not $t.Contains('\') -and -not $useClass.ContainsKey($t)) {
                                    $tWarnLow = ConvertTo-PhpAsciiLower $t
                                    $warnSuggest = switch -CaseSensitive ($tWarnLow) {
                                        'integer' { 'int' }
                                        'double' { 'float' }
                                        'boolean' { 'bool' }
                                        'resource' { '' }
                                        default { $null }
                                    }
                                    if ($null -ne $warnSuggest) {
                                        $fqDisp = if ($ns.Length -gt 0) { '\' + $ns + '\' + $t } else { '\' + $t }
                                        $supHint = if ($ns.Length -gt 0) { 'Write "' + $fqDisp + '" or import the class with "use" to suppress this warning' } else { 'Write "' + $fqDisp + '" to suppress this warning' }
                                        $wMsg = if ($warnSuggest.Length -gt 0) { '"' + $t + '" will be interpreted as a class name. Did you mean "' + $warnSuggest + '"? ' + $supHint } else { '"' + $t + '" is not a supported builtin type and will be interpreted as a class name. ' + $supHint }
                                        [void]$state.LiteralWarnings.Add([pscustomobject]@{ Level=[long]2; Message=$wMsg; Line=[long]$lines[$i] })
                                    }
                                }
                                $emit = & $resolveClass $t
                            }
                            elseif ($next -ceq '(') {
                                $emit = & $resolveFunc $t
                                if ($ns.Length -gt 0 -and -not $t.Contains('\') -and -not $useFunc.ContainsKey($t)) {
                                    $fallback = $t
                                }
                            } else {
                                $emit = & $resolveConst $t
                                if ($ns.Length -gt 0 -and -not $t.Contains('\') -and -not $useConst.ContainsKey($t)) {
                                    $fallback = $t
                                }
                            }
                        }
                    } elseif (-not $wasInDeclare -and $t -cne '(EOF)' -and $depth -eq 0 -and $nsStack.Count -eq 0 -and
                              -not ($state.InlineHtml.ContainsKey($t) -and $state.InlineHtml[$t].Trim().Length -eq 0)) {
                        if ($nsStyle -ceq 'bracketed' -and -not $inBracketedNs) {
                            $message = 'No code may exist outside of namespace {}'
                            $state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='code_outside_namespace';Message=$message;SourcePath=$state.ScriptName;Line=[long]$lines[$i];NoFatalBacktrace=$true}
                            if ($isCli) {
                                $CliContext['CompileError'] = [pscustomobject]@{
                                    Type='CompileError'; Reason='code_outside_namespace'; Message=$message
                                    SourcePath=$state.ScriptName; Line=[long]$lines[$i]; NoFatalBacktrace=$true
                                }
                            }
                            throw ('ALL PHP: ' + $message)
                        }
                        if (-not $seenNamespace) { $seenTopCodeBeforeNs = $true }
                    }
                    if ($pass -eq 2) {
                        if ($null -ne $fallback) { $outFallbacks[$outTokens.Count] = $fallback }
                        if ($t.StartsWith('\')) { [void]$outLeadingSlash.Add($outTokens.Count) }
                        if ($t.StartsWith('\') -or $t.StartsWith('namespace\', [System.StringComparison]::OrdinalIgnoreCase) -or $emit -cne $t) {
                            $outSourceNames[$outTokens.Count] = $t
                        }
                        if ($null -ne $state -and $state.ContainsKey('TokenDocs') -and $state.TokenDocs.ContainsKey($i)) {
                            $outDocs[$outTokens.Count] = $state.TokenDocs[$i]
                        }
                        [void]$outTokens.Add($emit); [void]$outLines.Add($lines[$i])
                    }
                }
                if ($isCli -and $pass -eq 2 -and $nsStack.Count -gt 0) {
                    $unclosedNsLine = if ($nsLineStack.Count -gt 0) { $nsLineStack.Peek() } else { [long]$lines[0] }
                    $eofNsLine = if ($total -gt 0) { [long]$lines[$total - 1] } else { $unclosedNsLine }
                    Throw-PhpLiteralParseError ("Unclosed '{' on line " + $unclosedNsLine) $eofNsLine
                }
            }
            return [pscustomobject]@{ Tokens=$outTokens; Lines=$outLines; Fallbacks=$outFallbacks; LeadingSlash=$outLeadingSlash; Docs=$outDocs; SourceNames=$outSourceNames }
        }
        function Peek-Token {
            return $state.Tokens[$state.Pos]
        }
        function Next-Token {
            $token = Peek-Token
            if ($token -ne '(EOF)') { $state.Pos++ }
            return $token
        }
        function Expect-Token([string]$expected) {
            if ((-not (Test-PhpNameEqual (Peek-Token) $expected))) {
                $unexpected = Peek-Token
                if ($isCli -and $expected -ceq ';' -and $unexpected.StartsWith([string][char]29 + 'DOC:')) {
                    Throw-PhpLiteralParseError 'syntax error, unexpected token "<<<"' ([long]$state.TokenLines[$state.Pos])
                }
                if ($isCli -and $expected -ceq '{' -and $unexpected.Contains('\')) {
                    Throw-PhpLiteralParseError ('syntax error, unexpected namespaced name "' + $unexpected + '", expecting "{"') ([long]$state.TokenLines[$state.Pos])
                }
                if ($isCli -and $expected -ceq ';' -and $unexpected.Length -ge 2 -and
                    ($unexpected.StartsWith("'") -or $unexpected.StartsWith('"'))) {
                    $tokenKind = if ($unexpected.StartsWith("'")) { 'single-quoted string' } else { 'double-quoted string' }
                    $tokenContent = $unexpected.Substring(1, $unexpected.Length - 2)
                    $message = 'syntax error, unexpected ' + $tokenKind + ' "' + $tokenContent + '"'
                    $info = [pscustomobject]@{
                        Type='ParseError'; TokenKind=$tokenKind; TokenContent=$tokenContent
                        Message=$message; SourcePath=$state.ScriptName
                        Line=[long]$state.TokenLines[$state.Pos]
                    }
                    $state.SourceCompileDiagnostic=$info
                    $CliContext['CompileError'] = $info
                    $compileSignal = [System.Exception]::new('ALL PHP: structured compilation error')
                    $compileSignal.Data['AllPhpCompileError'] = $info
                    throw $compileSignal
                }
                if ($isCli -and $expected -ceq ';' -and $unexpected -cne '(EOF)' -and $phpNameRx.IsMatch($unexpected)) {
                    $message = 'syntax error, unexpected identifier "' + $unexpected + '"'
                    $info = [pscustomobject]@{
                        Type='ParseError'; TokenKind='identifier'; TokenContent=$unexpected
                        Message=$message; SourcePath=$state.ScriptName
                        Line=[long]$state.TokenLines[$state.Pos]
                    }
                    $state.SourceCompileDiagnostic=$info
                    $CliContext['CompileError'] = $info
                    $compileSignal = [System.Exception]::new('ALL PHP: structured compilation error')
                    $compileSignal.Data['AllPhpCompileError'] = $info
                    throw $compileSignal
                }
                if ($isCli -and $expected -ceq ';' -and $unexpected -in @('->','?->','[','(','\')) {
                    Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $unexpected + '"') ([long]$state.TokenLines[$state.Pos])
                }
                if ($isCli -and $expected -ceq ';' -and $unexpected -cmatch '^[0-9]+$') {
                    Throw-PhpLiteralParseError ('syntax error, unexpected integer "' + $unexpected + '"') ([long]$state.TokenLines[$state.Pos])
                }
                if ($isCli -and $expected -ceq ')' -and $unexpected -cne '(EOF)') {
                    if ($phpNameRx.IsMatch($unexpected)) {
                        Throw-PhpLiteralParseError ('syntax error, unexpected identifier "' + $unexpected + '", expecting ")"') ([long]$state.TokenLines[$state.Pos])
                    }
                    if ($unexpected -cmatch '^[0-9]+$') {
                        Throw-PhpLiteralParseError ('syntax error, unexpected integer "' + $unexpected + '", expecting ")"') ([long]$state.TokenLines[$state.Pos])
                    }
                    Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $unexpected + '", expecting ")"') ([long]$state.TokenLines[$state.Pos])
                }
                throw "ALL PHP: Expected '$expected', got '$(Peek-Token)'"
            }
            [void](Next-Token)
        }
        function Decode-PhpString([string]$text) {
            $quote = $text[0]
            $sb = [System.Text.StringBuilder]::new()
            for ($i = 1; $i -lt $text.Length - 1; $i++) {
                $ch = $text[$i]
                if ($ch -eq '\') {
                    if ($i + 1 -ge $text.Length - 1) {
                        throw 'ALL PHP: Unterminated string escape'
                    }
                    $i++
                    $next = $text[$i]
                    if ($quote -eq "'") {
                        if ($next -eq "'" -or $next -eq '\') {
                            [void]$sb.Append($next)
                        } else {
                            [void]$sb.Append('\')
                            [void]$sb.Append($next)
                        }
                    } else {
                        switch ([string]$next) {
                            'n' { [void]$sb.Append("`n") }
                            'r' { [void]$sb.Append("`r") }
                            't' { [void]$sb.Append("`t") }
                            '\' { [void]$sb.Append('\') }
                            '"' { [void]$sb.Append('"') }
                            '$' { [void]$sb.Append('$') }
                            default {
                                [void]$sb.Append('\')
                                [void]$sb.Append($next)
                            }
                        }
                    }
                } elseif ($ch -eq '$' -and $quote -eq '"') {
                    throw 'ALL PHP: String interpolation is not implemented'
                } else {
                    [void]$sb.Append($ch)
                }
            }
            if ($sb.Length -eq 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
            return [AllPhp.ByteValues.PhpBytes]::FromBytes((ConvertTo-PhpLiteralBytes $sb.ToString()))
        }
        function Find-PhpClosingBrace([string]$body, [int]$openIndex) {
            $depth = 1
            for ($k = $openIndex + 1; $k -lt $body.Length; $k++) {
                $c = $body[$k]
                if ($c -ceq '''' -or $c -ceq '"') {
                    $q = $c
                    $k++
                    while ($k -lt $body.Length) {
                        if ($body[$k] -ceq '\') { $k += 2; continue }
                        if ($body[$k] -ceq $q) { break }
                        $k++
                    }
                    continue
                }
                if ($c -ceq '{') { $depth++ }
                elseif ($c -ceq '}') {
                    $depth--
                    if ($depth -eq 0) { return $k }
                }
            }
            return -1
        }
        function Invoke-PhpInlineExprText([string]$exprText, [long]$line) {
            $savedTokens = $state.Tokens
            $savedTokenLines = $state.TokenLines
            $savedPos = $state.Pos
            $savedFallbacks = $state.NamespaceFallbacks
            $savedLine = $state.Line
            try {
                $inlineTokens = [System.Collections.Generic.List[string]]::new()
                $inlineLines = [System.Collections.Generic.List[long]]::new()
                ConvertTo-PhpTokens $exprText $inlineTokens $inlineLines $false $true
                for ($ti = 0; $ti -lt $inlineLines.Count; $ti++) { $inlineLines[$ti] = $line }
                [void]$inlineTokens.Add('(EOF)')
                [void]$inlineLines.Add($line)
                $state.Tokens = $inlineTokens
                $state.TokenLines = $inlineLines
                $state.Pos = 0
                $state.NamespaceFallbacks = [System.Collections.Generic.Dictionary[int,string]]::new()
                $state.Line = $line
                $exprAst = Read-Expr 1
                if ((Peek-Token) -cne '(EOF)') {
                    throw ('ALL PHP: Unexpected trailing token in interpolated expression: ' + (Peek-Token))
                }
                return (Invoke-PhpExpr $exprAst)
            } finally {
                $state.Tokens = $savedTokens
                $state.TokenLines = $savedTokenLines
                $state.Pos = $savedPos
                $state.NamespaceFallbacks = $savedFallbacks
                $state.Line = $savedLine
            }
        }
        function Expand-PhpDoubleString([string]$token,[bool]$IsBody=$false,[bool]$Heredoc=$false,[bool]$ValidateOnly=$false,[long]$LineBase=0) {
            $body=if($IsBody){$token}else{$token.Substring(1,$token.Length-2)}
            $output=[Collections.Generic.List[byte]]::new()
            if($LineBase-le0){$LineBase=[long]$state.Line}
            $braceInterpEnd=-1
            for($i=0;$i-lt$body.Length;$i++) {
                $ch=$body[$i]
                if($ch-ceq'\') {
                    if($i+1-ge$body.Length){[void]$output.Add([byte]92);continue}
                    $next=$body[$i+1]
                    if($next-ceq'x'-or$next-ceq'X') {
                        $hex='';$j=$i+2
                        while($j-lt$body.Length-and$hex.Length-lt2-and[string]$body[$j]-cmatch'^[0-9A-Fa-f]$'){$hex+=$body[$j];$j++}
                        if($hex.Length-gt0){[void]$output.Add([Convert]::ToByte($hex,16));$i=$j-1;continue}
                    }
                    if([string]$next-cmatch'^[0-7]$') {
                        $octal='';$j=$i+1
                        while($j-lt$body.Length-and$octal.Length-lt3-and[string]$body[$j]-cmatch'^[0-7]$'){$octal+=$body[$j];$j++}
                        $value=[Convert]::ToInt32($octal,8)
                        if($value-gt255-and$ValidateOnly){
                            [void]$state.LiteralWarnings.Add([pscustomobject]@{Level=[long]2;Message=('Octal escape sequence overflow \'+$octal+' is greater than \377');Line=($LineBase+[regex]::Matches($body.Substring(0,$i),"`r`n|`r|`n").Count)})
                        }
                        [void]$output.Add([byte]($value-band255));$i=$j-1;continue
                    }
                    if($next-ceq'u'-and$i+2-lt$body.Length-and$body[$i+2]-ceq'{') {
                        $end=$body.IndexOf('}',$i+3)
                        $errorLine=$LineBase+[regex]::Matches($body.Substring(0,$i),"`r`n|`r|`n").Count
                        if($end-lt0){Throw-PhpLiteralParseError 'Invalid UTF-8 codepoint escape sequence' $errorLine}
                        $hex=$body.Substring($i+3,$end-$i-3)
                        if($hex-cnotmatch'\A[0-9A-Fa-f]+\z'){Throw-PhpLiteralParseError 'Invalid UTF-8 codepoint escape sequence' $errorLine}
                        $point=[long]0
                        foreach($digit in $hex.ToCharArray()) {
                            if($point-le0x10ffff){$point=$point*16+[Convert]::ToInt32([string]$digit,16)}
                        }
                        if($point-gt0x10ffff){Throw-PhpLiteralParseError 'Invalid UTF-8 codepoint escape sequence: Codepoint too large' $errorLine}
                        if($point-ge0xd800-and$point-le0xdfff){
                            [void]$output.Add([byte](0xe0-bor($point-shr12)))
                            [void]$output.Add([byte](0x80-bor(($point-shr6)-band0x3f)))
                            [void]$output.Add([byte](0x80-bor($point-band0x3f)))
                            $i=$end;continue
                        }
                        Add-PhpLiteralText $output ([char]::ConvertFromUtf32([int]$point));$i=$end;continue
                    }
                    $recognized=$true
                    switch -CaseSensitive ([string]$next) {
                        'n' {[void]$output.Add([byte]10)}
                        'r' {[void]$output.Add([byte]13)}
                        't' {[void]$output.Add([byte]9)}
                        'v' {[void]$output.Add([byte]11)}
                        'e' {[void]$output.Add([byte]27)}
                        'f' {[void]$output.Add([byte]12)}
                        '\' {[void]$output.Add([byte]92)}
                        '"' {if($Heredoc){$recognized=$false}else{[void]$output.Add([byte]34)}}
                        '$' {[void]$output.Add([byte]36)}
                        default {$recognized=$false}
                    }
                    if($recognized){$i++;continue}
                    if($next -ceq '{'){
                        [void]$output.Add([byte]92)
                        [void]$output.Add([byte]123)
                        $i++
                        continue
                    }
                    [void]$output.Add([byte]92);continue
                }
                if ($ch -ceq '{' -and $i+1 -lt $body.Length -and $body[$i+1] -ceq '$') {
                    $cb = Find-PhpClosingBrace $body $i
                    if ($ValidateOnly -and $i -gt $braceInterpEnd -and $cb -gt $i) {
                        $brInner = $body.Substring($i+1, $cb - ($i+1))
                        $brLine = $LineBase + [regex]::Matches($body.Substring(0, $i), "`r`n|`r|`n").Count
                        if ($brInner.Contains('"') -or $brInner.Contains('<<<') -or $brInner.Contains('${') -or $brInner.Contains('{')) {
                            $savedTokens = $state.Tokens; $savedTokenLines = $state.TokenLines; $savedPos = $state.Pos; $savedFallbacks = $state.NamespaceFallbacks; $savedLine = $state.Line
                            try {
                                $bToks = [System.Collections.Generic.List[string]]::new()
                                $bLines = [System.Collections.Generic.List[long]]::new()
                                ConvertTo-PhpTokens $brInner $bToks $bLines $false $true
                                for ($bi = 0; $bi -lt $bLines.Count; $bi++) { $bLines[$bi] = $brLine + $bLines[$bi] - 1 }
                                [void]$bToks.Add('(EOF)'); [void]$bLines.Add($brLine)
                                $state.Tokens = $bToks; $state.TokenLines = $bLines; $state.Pos = 0
                                $state.NamespaceFallbacks = [System.Collections.Generic.Dictionary[int,string]]::new()
                                $state.Line = $brLine
                                [void](Read-Expr 1)
                                if ($isCli -and (Peek-Token) -ceq '{') {
                                    Throw-PhpLiteralParseError 'syntax error, unexpected token "{", expecting "->" or "?->" or "["' $brLine
                                }
                            } finally {
                                $state.Tokens = $savedTokens; $state.TokenLines = $savedTokenLines; $state.Pos = $savedPos; $state.NamespaceFallbacks = $savedFallbacks; $state.Line = $savedLine
                            }
                        }
                        if ($cb -gt $braceInterpEnd) { $braceInterpEnd = $cb }
                        $i = $cb; continue
                    }
                    if ($cb -gt $braceInterpEnd) { $braceInterpEnd = $cb }
                } elseif ($ch -ceq '$' -and $i+1 -lt $body.Length -and $body[$i+1] -ceq '{') {
                    $cb = Find-PhpClosingBrace $body ($i+1)
                    if ($ValidateOnly -and $i -gt $braceInterpEnd -and $cb -gt ($i+1)) {
                        $rawInner = $body.Substring($i+2, $cb - ($i+2))
                        $exprInner = $rawInner.Trim()
                        $depLine = $LineBase + [regex]::Matches($body.Substring(0, $i), "`r`n|`r|`n").Count
                        $isSimpleDepVar = ($rawInner -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*(?:\[[\s\S]+\])?$')
                        if (-not $isSimpleDepVar -and $exprInner.Length -gt 0) {
                            $savedTokens = $state.Tokens; $savedTokenLines = $state.TokenLines; $savedPos = $state.Pos; $savedFallbacks = $state.NamespaceFallbacks; $savedLine = $state.Line
                            try {
                                $sToks = [System.Collections.Generic.List[string]]::new()
                                $sLines = [System.Collections.Generic.List[long]]::new()
                                ConvertTo-PhpTokens $rawInner $sToks $sLines $false $true
                                for ($si = 0; $si -lt $sLines.Count; $si++) { $sLines[$si] = $depLine + $sLines[$si] - 1 }
                                [void]$sToks.Add('(EOF)'); [void]$sLines.Add($depLine)
                                $state.Tokens = $sToks; $state.TokenLines = $sLines; $state.Pos = 0
                                $state.NamespaceFallbacks = [System.Collections.Generic.Dictionary[int,string]]::new()
                                $state.Line = $depLine
                                [void](Read-Expr 1)
                            } finally {
                                $state.Tokens = $savedTokens; $state.TokenLines = $savedTokenLines; $state.Pos = $savedPos; $state.NamespaceFallbacks = $savedFallbacks; $state.Line = $savedLine
                            }
                        }
                        if (-not ($state.ContainsKey('InAssertArgDepth') -and [int]$state.InAssertArgDepth -gt 0)) {
                            $depMsg = if ($isSimpleDepVar) {
                                'Using ${var} in strings is deprecated, use {$var} instead'
                            } else {
                                'Using ${expr} (variable variables) in strings is deprecated, use {${expr}} instead'
                            }
                            [void]$state.LiteralWarnings.Add([pscustomobject]@{ Level=[long]8192; Message=$depMsg; Line=$depLine })
                        }
                        if ($cb -gt $braceInterpEnd) { $braceInterpEnd = $cb }
                        $i = $cb; continue
                    }
                    if ($cb -gt $braceInterpEnd) { $braceInterpEnd = $cb }
                } elseif (($isCli -or $PhpDiagnostics) -and $i -gt $braceInterpEnd -and $ch -ceq '$' -and
                    $i+1 -lt $body.Length -and ([string]$body[$i+1] -cmatch '[A-Za-z_\x80-\uffff]')) {
                    $vEnd = $i + 2
                    while ($vEnd -lt $body.Length -and ([string]$body[$vEnd] -cmatch '[A-Za-z_0-9\x80-\uffff]')) { $vEnd++ }
                    if ($vEnd -lt $body.Length -and $body[$vEnd] -ceq '[' -and $vEnd+1 -lt $body.Length -and
                        ($body[$vEnd+1] -ceq "'" -or $body[$vEnd+1] -ceq '"' -or $body[$vEnd+1] -ceq ']')) {
                        $errLine = $LineBase + [regex]::Matches($body.Substring(0, $i), "`r`n|`r|`n").Count
                        Throw-PhpLiteralParseError 'syntax error, unexpected string content "", expecting "-" or identifier or variable or number' $errLine
                    }
                }
                # Compilation validates escape syntax but must not evaluate or
                # reject valid, presently unsupported interpolation in dead code.
                if($ValidateOnly){continue}
                $interpLine=$LineBase+[regex]::Matches($body.Substring(0,$i),"`r`n|`r|`n").Count
                if($ch-ceq'$'-and$i+1-lt$body.Length-and$body[$i+1]-ceq'{'){
                    $closeIdx=Find-PhpClosingBrace $body ($i+1)
                    if($closeIdx-lt0){throw 'ALL PHP: Unterminated ${...} string interpolation'}
                    $rawInner=$body.Substring($i+2,$closeIdx-($i+2))
                    $inner=$rawInner.Trim()
                    $interpVal=$null
                    if($rawInner-cmatch'^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$'){
                        $interpVal=Invoke-PhpInlineExprText ('$'+$rawInner) $interpLine
                    }elseif($rawInner-cmatch'^([A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*)(\[[\s\S]+\])$'){
                        $arrIdent=$matches[1];$arrRest=$matches[2]
                        if($arrRest-cmatch'^\[([A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*)\]$'){
                            $arrRest="['"+$matches[1]+"']"
                        }
                        $interpVal=Invoke-PhpInlineExprText ('$'+$arrIdent+$arrRest) $interpLine
                    }else{
                        $vName=To-PhpText (Invoke-PhpInlineExprText $inner $interpLine)
                        $interpVal=Get-PhpVariableValue $vName
                    }
                    [byte[]]$tmpB = (To-PhpBytes $interpVal).ToArray()
                    if ($tmpB.Length -gt 0) { $output.AddRange($tmpB) }
                    $i=$closeIdx;continue
                }
                if($ch-ceq'{'-and$i+1-lt$body.Length-and$body[$i+1]-ceq'$'){
                    $closeIdx=Find-PhpClosingBrace $body $i
                    if($closeIdx-lt0){throw 'ALL PHP: Complex braced string interpolation is not implemented'}
                    $exprText=$body.Substring($i+1,$closeIdx-($i+1))
                    $savedLine=$state.Line
                    try{
                        $state.Line=$interpLine
                        if($exprText-cmatch'^\$([A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*)$'){
                            $name=$matches[1]
                            $slot=Get-PhpVariableSlot $name
                            if($slot.Store.ContainsKey($slot.Key)-or$PhpDiagnostics-or$isCli){
                                [byte[]]$tmpB = (To-PhpBytes (Get-PhpVariableValue $name)).ToArray()
                                if ($tmpB.Length -gt 0) { $output.AddRange($tmpB) }
                            }
                        }else{
                            $interpVal=Invoke-PhpInlineExprText $exprText $interpLine
                            [byte[]]$tmpB = (To-PhpBytes $interpVal).ToArray()
                            if ($tmpB.Length -gt 0) { $output.AddRange($tmpB) }
                        }
                    }finally{$state.Line=$savedLine}
                    $i=$closeIdx;continue
                }
                if($ch-cne'$') {
                    $length=1
                    if([char]::IsHighSurrogate($ch)-and$i+1-lt$body.Length-and[char]::IsLowSurrogate($body[$i+1])){$length=2}
                    Add-PhpLiteralText $output $body.Substring($i,$length);$i+=$length-1;continue
                }
                if($i+1-ge$body.Length-or-not([string]$body[$i+1]-cmatch'[A-Za-z_\x80-\uffff]')) {Add-PhpLiteralText $output ([string]$ch);continue}
                $end=$i+2
                while($end-lt$body.Length-and[string]$body[$end]-cmatch'[A-Za-z_0-9\x80-\uffff]'){$end++}
                $name=$body.Substring($i+1,$end-$i-1)
                if(-not($isCli-or$PhpDiagnostics)){
                    if($end-lt$body.Length-and($body[$end]-ceq'['-or($end+1-lt$body.Length-and$body.Substring($end,2)-ceq'->'))){throw 'ALL PHP: Complex string interpolation is not implemented'}
                }else{
                    if($end-lt$body.Length-and$body[$end]-ceq'['){
                        $closeBracket=$body.IndexOf(']',$end+1)
                        if($closeBracket-lt0){throw 'ALL PHP: Unterminated array index in string interpolation'}
                        $rawIdx=$body.Substring($end+1,$closeBracket-($end+1))
                        [long]$tmpNumIdx = 0
                        $evalIdx = if ($rawIdx -cmatch '^\$[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                            $rawIdx
                        } elseif ($rawIdx -cmatch '^(?:0|-?[1-9][0-9]*)$' -and [long]::TryParse($rawIdx, [System.Globalization.NumberStyles]::Integer, [System.Globalization.CultureInfo]::InvariantCulture, [ref]$tmpNumIdx)) {
                            $rawIdx
                        } else {
                            "'" + $rawIdx.Replace('\', '\\').Replace("'", "\'") + "'"
                        }
                        $interpVal=Invoke-PhpInlineExprText ('$'+$name+'['+$evalIdx+']') $interpLine
                        [byte[]]$tmpB = (To-PhpBytes $interpVal).ToArray()
                        if ($tmpB.Length -gt 0) { $output.AddRange($tmpB) }
                        $i=$closeBracket;continue
                    }
                    $propOpLen=0
                    if($end+2-lt$body.Length-and$body.Substring($end,2)-ceq'->'-and([string]$body[$end+2]-cmatch'[A-Za-z_\x80-\uffff]')){$propOpLen=2}
                    elseif($end+3-lt$body.Length-and$body.Substring($end,3)-ceq'?->'-and([string]$body[$end+3]-cmatch'[A-Za-z_\x80-\uffff]')){$propOpLen=3}
                    if($propOpLen-gt0){
                        $pEnd=$end+$propOpLen+1
                        while($pEnd-lt$body.Length-and[string]$body[$pEnd]-cmatch'[A-Za-z_0-9\x80-\uffff]'){$pEnd++}
                        $interpVal=Invoke-PhpInlineExprText ($body.Substring($i,$pEnd-$i)) $interpLine
                        [byte[]]$tmpB = (To-PhpBytes $interpVal).ToArray()
                        if ($tmpB.Length -gt 0) { $output.AddRange($tmpB) }
                        $i=$pEnd-1;continue
                    }
                }
                if(-not$ValidateOnly) {
                    $savedLine=$state.Line
                    try{
                        $state.Line=$interpLine
                        $slot=Get-PhpVariableSlot $name
                        # The existing default API intentionally omits the PHP
                        # notice/warning while CLI and PhpDiagnostics expose it.
                        if($slot.Store.ContainsKey($slot.Key)-or$PhpDiagnostics-or$isCli){
                            [byte[]]$tmpB = (To-PhpBytes (Get-PhpVariableValue $name)).ToArray()
                            if ($tmpB.Length -gt 0) { $output.AddRange($tmpB) }
                        }
                    }
                    finally{$state.Line=$savedLine}
                }
                $i=$end-1
            }
            if($ValidateOnly){return ''}
            return [AllPhp.ByteValues.PhpBytes]::FromBytes($output.ToArray())
        }
        function Take-PhpFirstClassCallableArgs {
            if ((Peek-Token) -cne '(' -or $state.Pos + 2 -ge $state.Tokens.Count) {
                return $false
            }
            if ($state.Tokens[$state.Pos + 1] -cne '...' -or
                $state.Tokens[$state.Pos + 2] -cne ')') { return $false }
            Expect-Token '('
            Expect-Token '...'
            Expect-Token ')'
            return $true
        }
        function Read-PhpAttributes {
            $attrs = [System.Collections.Generic.List[object]]::new()
            $pendingFccAttrErr = $false
            while ((Peek-Token) -ceq '#[') {
                [void](Next-Token)
                while ((Peek-Token) -cne ']' -and (Peek-Token) -cne '(EOF)') {
                    $attrLine = [long]$state.TokenLines[$state.Pos]
                    $attrName = Next-Token
                    if ($attrName.StartsWith('$')) {
                        Throw-PhpLiteralParseError ('syntax error, unexpected variable "' + $attrName + '"') $attrLine
                    }
                    if ($attrName -cnotmatch '^\\?[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                        Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $attrName + '"') $attrLine
                    }
                    if ($attrName.StartsWith('\')) { $attrName = $attrName.Substring(1) }
                    $attrArgs = @()
                    if ((Peek-Token) -ceq '(') {
                        if (Take-PhpFirstClassCallableArgs) {
                            $pendingFccAttrErr = $true
                        } else {
                            $prevAttrDepth = if ($state.ContainsKey('InConstExprParseDepth')) { [int]$state['InConstExprParseDepth'] } else { 0 }
                            $state['InConstExprParseDepth'] = $prevAttrDepth + 1
                            try {
                                $attrArgs = Read-Arguments $true
                            } finally {
                                $state['InConstExprParseDepth'] = $prevAttrDepth
                            }
                            foreach ($aArgNode in @($attrArgs)) {
                                if ($null -ne $aArgNode -and $aArgNode.PSObject.Properties['Kind'] -and $aArgNode.Kind -ceq 'spread_argument') {
                                    Throw-PhpStrictCompileError 'Cannot use unpacking in attribute argument list' $attrLine
                                }
                                $chkAttrExpr = if ($aArgNode.PSObject.Properties['Kind'] -and $aArgNode.Kind -ceq 'named_argument') { $aArgNode.Expr } else { $aArgNode }
                                Assert-PhpConstantExpression $chkAttrExpr $attrLine
                            }
                        }
                    }
                    [void]$attrs.Add([pscustomobject]@{
                        Name = $attrName
                        Args = @($attrArgs)
                        Line = $attrLine
                        StrictTypes = [bool]$state.CompiledStrictTypes
                        File = [string]$state.ScriptName
                    })
                    if ((Peek-Token) -ceq ',') {
                        [void](Next-Token)
                        if ((Peek-Token) -ceq ']') { break }
                    } else {
                        break
                    }
                }
                Expect-Token ']'
            }
            if ($pendingFccAttrErr) {
                $declErrLine = if ($state.Pos -lt $state.TokenLines.Count) { [long]$state.TokenLines[$state.Pos] } else { [long]$state.TokenLines[$state.TokenLines.Count - 1] }
                Throw-PhpStrictCompileError 'Cannot create Closure as attribute argument' $declErrLine 'ALL PHP: Cannot create Closure as attribute argument'
            }
            return ,($attrs.ToArray())
        }
        function Test-PhpHasAttrName($attrs, [string]$targetName) {
            if ($null -eq $attrs) { return $false }
            foreach ($a in @($attrs)) {
                if (Test-PhpNameEqual ([string]$a.Name).TrimStart([char]92) $targetName) { return $true }
            }
            return $false
        }
        function Get-PhpAttributeTargetBit([string]$targetKind) {
            switch ($targetKind) {
                { $_ -in @('class','interface','trait','enum') } { return [long]1 }
                'function' { return [long]2 }
                { $_ -in @('method','property_hook') } { return [long]4 }
                'property' { return [long]8 }
                'class_constant' { return [long]16 }
                'parameter' { return [long]32 }
                'promoted_parameter' { return [long]40 }
                'constant' { return [long]64 }
                default { return [long]0 }
            }
        }
        function Format-PhpAttributeTargetLabel([string]$targetKind) {
            switch ($targetKind) {
                'class_constant' { return 'class constant' }
                'property_hook' { return 'method' }
                'promoted_parameter' { return 'parameter' }
                { $_ -in @('interface','trait','enum') } { return 'class' }
                default { return $targetKind }
            }
        }
        function Format-PhpAttributeAllowedTargets([long]$mask) {
            $allowedNames = [System.Collections.Generic.List[string]]::new()
            if (($mask -band 1) -ne 0) { [void]$allowedNames.Add('class') }
            if (($mask -band 2) -ne 0) { [void]$allowedNames.Add('function') }
            if (($mask -band 4) -ne 0) { [void]$allowedNames.Add('method') }
            if (($mask -band 8) -ne 0) { [void]$allowedNames.Add('property') }
            if (($mask -band 16) -ne 0) { [void]$allowedNames.Add('class constant') }
            if (($mask -band 32) -ne 0) { [void]$allowedNames.Add('parameter') }
            if (($mask -band 64) -ne 0) { [void]$allowedNames.Add('constant') }
            if ($allowedNames.Count -gt 0) { return ($allowedNames -join ', ') }
            return 'none'
        }
        function Get-PhpBuiltinAttributeSpec([string]$cleanAttr) {
            switch ($cleanAttr.ToLowerInvariant()) {
                'attribute' { return [pscustomobject]@{ Name='Attribute'; Mask=[long]1 } }
                'allowdynamicproperties' { return [pscustomobject]@{ Name='AllowDynamicProperties'; Mask=[long]1 } }
                'deprecated' { return [pscustomobject]@{ Name='Deprecated'; Mask=[long]87 } }
                'nodiscard' { return [pscustomobject]@{ Name='NoDiscard'; Mask=[long]6 } }
                'override' { return [pscustomobject]@{ Name='Override'; Mask=[long]12 } }
                'returntypewillchange' { return [pscustomobject]@{ Name='ReturnTypeWillChange'; Mask=[long]4 } }
                'sensitiveparameter' { return [pscustomobject]@{ Name='SensitiveParameter'; Mask=[long]32 } }
                'delayedtargetvalidation' { return [pscustomobject]@{ Name='DelayedTargetValidation'; Mask=[long]127 } }
                default { return $null }
            }
        }
        function Invoke-PhpBuiltinAttributeSpecialCheck([string]$cleanAttr, [string]$targetKind, [string]$declSubKind, [string]$declName, [bool]$isCompileTime, [long]$aLine) {
            $attrLow = $cleanAttr.ToLowerInvariant()
            $tBit = Get-PhpAttributeTargetBit $targetKind
            $errMsg = ''
            if ($attrLow -ceq 'attribute') {
                if ($declSubKind -in @('abstract class','enum','interface','trait')) {
                    $errMsg = 'Cannot apply #[\Attribute] to ' + $declSubKind + ' ' + (Format-PhpClassDisplayName $declName)
                }
            } elseif ($attrLow -ceq 'allowdynamicproperties') {
                if ($declSubKind -in @('readonly class','enum','interface','trait')) {
                    $errMsg = 'Cannot apply #[\AllowDynamicProperties] to ' + $declSubKind + ' ' + (Format-PhpClassDisplayName $declName)
                }
            } elseif ($attrLow -ceq 'nodiscard') {
                if ($targetKind -ceq 'property_hook') {
                    $errMsg = '#[\NoDiscard] is not supported for property hooks'
                }
            } elseif ($attrLow -ceq 'deprecated') {
                if ($tBit -eq 1 -and $declSubKind -cne '' -and $declSubKind -cne 'trait') {
                    $depLabel = switch ($declSubKind) {
                        'interface' { 'interface' }
                        'enum' { 'enum' }
                        default { 'class' }
                    }
                    $errMsg = 'Cannot apply #[\Deprecated] to ' + $depLabel + ' ' + (Format-PhpClassDisplayName $declName)
                }
            }
            if ($errMsg.Length -gt 0) {
                if ($isCompileTime) {
                    Throw-PhpStrictCompileError $errMsg $aLine
                } else {
                    Throw-PhpError 'Error' $errMsg
                }
            }
        }
        function Assert-PhpBuiltinAttributeTargets($attrs, [string]$targetKind, [string]$declSubKind = '', [string]$declName = '') {
            if ($null -eq $attrs -or $attrs.Count -eq 0 -or $state.ParsingInternalPrelude) { return }
            $hasDelayed = $false
            foreach ($attr in $attrs) {
                $cleanAttr = ([string]$attr.Name).TrimStart([char]92)
                if (Test-PhpNameEqual $cleanAttr 'DelayedTargetValidation') { $hasDelayed = $true; break }
            }
            $seenBuiltins = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            $tBit = Get-PhpAttributeTargetBit $targetKind
            foreach ($attr in $attrs) {
                $cleanAttr = ([string]$attr.Name).TrimStart([char]92)
                $spec = Get-PhpBuiltinAttributeSpec $cleanAttr
                if ($null -eq $spec) { continue }
                $aLine = if ($attr.PSObject.Properties['Line'] -and $null -ne $attr.Line) { [long]$attr.Line } else { [long]$state.TokenLines[$state.Pos] }
                if (-not $seenBuiltins.Add($spec.Name)) {
                    Throw-PhpStrictCompileError ('Attribute "' + $spec.Name + '" must not be repeated') $aLine
                }
            }
            if ($hasDelayed) { return }
            foreach ($attr in $attrs) {
                $cleanAttr = ([string]$attr.Name).TrimStart([char]92)
                $spec = Get-PhpBuiltinAttributeSpec $cleanAttr
                if ($null -eq $spec) { continue }
                $aLine = if ($attr.PSObject.Properties['Line'] -and $null -ne $attr.Line) { [long]$attr.Line } else { [long]$state.TokenLines[$state.Pos] }
                if ($spec.Name -ceq 'NoDiscard' -and $targetKind -ceq 'property_hook') {
                    Throw-PhpStrictCompileError '#[\NoDiscard] is not supported for property hooks' $aLine
                }
                if ($tBit -ne 0 -and (($spec.Mask -band $tBit) -eq 0)) {
                    $tLabel = Format-PhpAttributeTargetLabel $targetKind
                    $allowedStr = Format-PhpAttributeAllowedTargets $spec.Mask
                    Throw-PhpStrictCompileError ('Attribute "' + $spec.Name + '" cannot target ' + $tLabel + ' (allowed targets: ' + $allowedStr + ')') $aLine
                }
                Invoke-PhpBuiltinAttributeSpecialCheck $spec.Name $targetKind $declSubKind $declName $true $aLine
            }
        }
        function Assert-PhpNoDiscardCallable($callableNode, $attrs, [string]$ownerClass) {
            if ($null -eq $attrs -or $attrs.Count -eq 0 -or $state.ParsingInternalPrelude) { return }
            foreach ($attr in $attrs) {
                if (Test-PhpNameEqual ([string]$attr.Name).TrimStart([char]92) 'DelayedTargetValidation') { return }
            }
            foreach ($attr in $attrs) {
                $cleanAttr = ([string]$attr.Name).TrimStart([char]92)
                if (Test-PhpNameEqual $cleanAttr 'NoDiscard') {
                    $aLine = if ($callableNode.PSObject.Properties['DefinitionLine'] -and $null -ne $callableNode.DefinitionLine) { [long]$callableNode.DefinitionLine } elseif ($attr.PSObject.Properties['Line'] -and $null -ne $attr.Line) { [long]$attr.Line } else { [long]$state.TokenLines[$state.Pos] }
                    if ($ownerClass.Length -gt 0 -and (Test-PhpNameIn ([string]$callableNode.Name) @('__construct','__clone'))) {
                        Throw-PhpStrictCompileError ('Method ' + $ownerClass + '::' + $callableNode.Name + ' cannot be #[\NoDiscard]') $aLine
                    }
                    $retType = if ($callableNode.PSObject.Properties['ReturnType'] -and $null -ne $callableNode.ReturnType) { ([string]$callableNode.ReturnType).Trim() } else { '' }
                    if ($retType -ieq 'void') {
                        Throw-PhpStrictCompileError 'A void function does not return a value, but #[\NoDiscard] requires a return value' $aLine
                    }
                    if ($retType -ieq 'never') {
                        Throw-PhpStrictCompileError 'A never returning function does not return a value, but #[\NoDiscard] requires a return value' $aLine
                    }
                }
            }
        }
        function Test-PhpContainsYield($root) {
            if ($null -eq $root) { return $false }
            $stack = [System.Collections.Generic.Stack[object]]::new()
            $stack.Push($root)
            while ($stack.Count -gt 0) {
                $curr = $stack.Pop()
                if ($null -eq $curr -or $curr -is [string] -or $curr -is [ValueType] -or $curr -is [AllPhp.ByteValues.PhpBytes]) { continue }
                if ($curr -is [System.Collections.IList]) {
                    foreach ($item in $curr) { $stack.Push($item) }
                    continue
                }
                if ($curr -isnot [pscustomobject]) { continue }
                if ($curr.PSObject.Properties['Kind']) {
                    $k = [string]$curr.Kind
                    if ($k -ceq 'yield' -or $k -ceq 'yield_from') { return $true }
                    if ($k -in @('functiondef','closure','classdef','traitdef','interfacedef','enumdef')) { continue }
                }
                foreach ($prop in $curr.PSObject.Properties) {
                    if ($prop.Name -in @('StrictSourceUnit','Attributes','Params')) { continue }
                    $stack.Push($prop.Value)
                }
            }
            return $false
        }
        function Get-PhpArrowCapturedVariables($exprNode, $paramDefs) {
            $excluded = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            [void]$excluded.Add('this')
            foreach ($sg in @('GLOBALS','_GET','_POST','_COOKIE','_FILES','_SERVER','_ENV','_REQUEST','_SESSION')) {
                [void]$excluded.Add($sg)
            }
            foreach ($p in @($paramDefs)) {
                if ($null -ne $p -and $p.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$p.Name)) {
                    [void]$excluded.Add([string]$p.Name)
                }
            }
            $captured = [System.Collections.Generic.List[string]]::new()
            $seenCap = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            if ($null -eq $exprNode) { return ,($captured.ToArray()) }
            $stack = [System.Collections.Generic.Stack[object]]::new()
            $stack.Push($exprNode)
            while ($stack.Count -gt 0) {
                $curr = $stack.Pop()
                if ($null -eq $curr -or $curr -is [string] -or $curr -is [ValueType] -or $curr -is [AllPhp.ByteValues.PhpBytes]) { continue }
                if ($curr -is [System.Collections.IList]) {
                    foreach ($item in $curr) { $stack.Push($item) }
                    continue
                }
                if ($curr -isnot [pscustomobject]) { continue }
                if ($curr.PSObject.Properties['Kind']) {
                    $k = [string]$curr.Kind
                    if ($k -ceq 'variable') {
                        $vn = [string]$curr.Name
                        if (-not [string]::IsNullOrEmpty($vn) -and -not $excluded.Contains($vn) -and $seenCap.Add($vn)) {
                            [void]$captured.Add($vn)
                        }
                        continue
                    }
                    if ($k -ceq 'double_string' -or $k -ceq 'heredoc') {
                        $rawTxt = if ($curr.PSObject.Properties['Raw'] -and $null -ne $curr.Raw) { [string]$curr.Raw } elseif ($curr.PSObject.Properties['Content'] -and $null -ne $curr.Content) { [string]$curr.Content } else { '' }
                        if ($rawTxt.Length -gt 0) {
                            $mColl = [regex]::Matches($rawTxt, '(?<!\\)\$\{?([A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*)')
                            foreach ($m in $mColl) {
                                $vn = $m.Groups[1].Value
                                if (-not $excluded.Contains($vn) -and $seenCap.Add($vn)) {
                                    [void]$captured.Add($vn)
                                }
                            }
                        }
                        continue
                    }
                    if ($k -ceq 'closure') {
                        if ($curr.PSObject.Properties['Arrow'] -and [bool]$curr.Arrow) {
                            foreach ($nestedCap in (Get-PhpArrowCapturedVariables $curr.Expr $curr.Params)) {
                                if (-not $excluded.Contains($nestedCap) -and $seenCap.Add($nestedCap)) {
                                    [void]$captured.Add($nestedCap)
                                }
                            }
                        } else {
                            foreach ($cDef in @($curr.Captures)) {
                                $cn = [string]$cDef.Name
                                if (-not [string]::IsNullOrEmpty($cn) -and -not $excluded.Contains($cn) -and $seenCap.Add($cn)) {
                                    [void]$captured.Add($cn)
                                }
                            }
                        }
                        continue
                    }
                    if ($k -in @('functiondef','classdef','traitdef','interfacedef','enumdef')) { continue }
                }
                foreach ($prop in $curr.PSObject.Properties) {
                    if ($prop.Name -in @('StrictSourceUnit','Attributes','Params')) { continue }
                    $stack.Push($prop.Value)
                }
            }
            return ,($captured.ToArray())
        }
        function Test-PhpAstReferencesThisProperty($root, [string]$propName) {
            if ($null -eq $root -or [string]::IsNullOrEmpty($propName)) { return $false }
            $stack = [System.Collections.Generic.Stack[object]]::new()
            $stack.Push($root)
            while ($stack.Count -gt 0) {
                $curr = $stack.Pop()
                if ($null -eq $curr -or $curr -is [string] -or $curr -is [ValueType] -or $curr -is [AllPhp.ByteValues.PhpBytes]) { continue }
                if ($curr -is [System.Collections.IList]) {
                    foreach ($item in $curr) { $stack.Push($item) }
                    continue
                }
                if ($curr -isnot [pscustomobject]) { continue }
                if ($curr.PSObject.Properties['Kind']) {
                    $k = [string]$curr.Kind
                    if ($k -ceq 'property' -and
                        $curr.PSObject.Properties['Name'] -and $null -ne $curr.Name -and
                        (Test-PhpRawNameEqual ([string]$curr.Name) $propName) -and
                        $curr.PSObject.Properties['Base'] -and $null -ne $curr.Base -and
                        $curr.Base.PSObject.Properties['Kind'] -and $curr.Base.Kind -ceq 'variable' -and
                        $curr.Base.PSObject.Properties['Name'] -and ([string]$curr.Base.Name -ceq 'this')) {
                        return $true
                    }
                    if ($k -in @('functiondef','closure','class','classdef','traitdef','interfacedef','enumdef')) { continue }
                }
                foreach ($prop in $curr.PSObject.Properties) {
                    if ($prop.Name -in @('StrictSourceUnit','Attributes','Params')) { continue }
                    $stack.Push($prop.Value)
                }
            }
            return $false
        }
        function Read-Arguments([bool]$inAttribute = $false) {
            Expect-Token '('
            $callArgs = [System.Collections.Generic.List[object]]::new()
            $prevArgArrayDepth = if ($state.ContainsKey('InArrayLiteralDepth')) { [int]$state['InArrayLiteralDepth'] } else { 0 }
            $state['InArrayLiteralDepth'] = 0
            try {
            $sawSpread = $false
            $sawNamed = $false
            $seenAttrNames = $null
            if ($inAttribute) {
                $seenAttrNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            }
            if ((Peek-Token) -cne ')') {
                while ($true) {
                    $first = Peek-Token
                    $argLine = if ($state.Pos -lt $state.TokenLines.Count) { [long]$state.TokenLines[$state.Pos] } else { [long]$state.Line }
                    if ($isCli -and $first -ceq ',') {
                        Throw-PhpLiteralParseError 'syntax error, unexpected token ","' $argLine
                    }
                    if ($first -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$' -and
                        $state.Pos + 1 -lt $state.Tokens.Count -and
                        $state.Tokens[$state.Pos + 1] -ceq ':') {
                        [void](Next-Token)
                        Expect-Token ':'
                        if ($inAttribute -and -not $seenAttrNames.Add($first)) {
                            Throw-PhpStrictCompileError ('Duplicate named parameter $' + $first) $argLine
                        }
                        $sawNamed = $true
                        $valueExpr = Read-Expr 1
                        [void]$callArgs.Add([pscustomobject]@{
                            Kind='named_argument'; Name=$first; Expr=$valueExpr
                        })
                    } elseif ($first -ceq '...') {
                        [void](Next-Token)
                        if ((Peek-Token) -ceq ')') {
                            throw 'ALL PHP: Unexpected first-class callable syntax'
                        }
                        if ($sawNamed) {
                            Throw-PhpStrictCompileError 'Cannot use argument unpacking after named arguments' $argLine
                        }
                        $sawSpread = $true
                        $spreadExpr = Read-Expr 1
                        [void]$callArgs.Add([pscustomobject]@{
                            Kind='spread_argument'; Expr=$spreadExpr
                        })
                    } else {
                        if ($sawNamed -and -not ($state.ContainsKey('InAssertArgDepth') -and [int]$state.InAssertArgDepth -gt 0)) {
                            Throw-PhpStrictCompileError 'Cannot use positional argument after named argument' $argLine
                        }
                        if ($sawSpread) {
                            Throw-PhpStrictCompileError 'Cannot use positional argument after argument unpacking' $argLine 'ALL PHP: Cannot use positional argument after argument unpacking'
                        }
                        if (-not [bool]$state['SourceIsRawBytes'] -and ([string]::IsNullOrEmpty([string]$state['SourceInternalEncoding']) -or [string]$state['SourceInternalEncoding'] -ceq 'UTF-8') -and $first.Length -ge 2 -and $first[0] -ceq [char]"'" -and $first[$first.Length - 1] -ceq [char]"'" -and $first.IndexOf([char]'\') -lt 0 -and ($state.Pos + 1) -lt $state.Tokens.Count -and ($state.Tokens[$state.Pos + 1] -ceq ',' -or $state.Tokens[$state.Pos + 1] -ceq ')')) {
                            [void]$callArgs.Add([pscustomobject]@{ Kind='literal'; Value=[AllPhp.ByteValues.PhpBytes]::FromUtf8($first.Substring(1, $first.Length - 2)) })
                            $state.Pos++
                        } else {
                            [void]$callArgs.Add((Read-Expr 1))
                        }
                    }
                    if ((Peek-Token) -cne ',') { break }
                    [void](Next-Token)
                    if ((Peek-Token) -ceq ')') { break }
                    if ($isCli -and (Peek-Token) -ceq ',') {
                        Throw-PhpLiteralParseError 'syntax error, unexpected token ",", expecting ")"' ([long]$state.TokenLines[$state.Pos])
                    }
                }
            }
            Expect-Token ')'
            return ,($callArgs.ToArray())
            } finally {
                $state['InArrayLiteralDepth'] = $prevArgArrayDepth
            }
        }
        # PHP numeric literal -> System.Int64 (PHP int) or System.Double (PHP float).
        # Integer literals that do not fit in 64 bits become floats, as in PHP.
        # Correctly rounded (round-half-even) conversion of a non-negative BigInteger to a double.
        function ConvertTo-PhpDoubleFromBigInt($big) {
            if ($big.Sign -lt 0) { return (-1.0 * (ConvertTo-PhpDoubleFromBigInt ([bigint]::Negate($big)))) }
            if ($big.IsZero) { return [double]0 }
            $bytes = $big.ToByteArray()
            $top = $bytes.Length - 1
            while ($top -gt 0 -and $bytes[$top] -eq 0) { $top-- }
            $bitLength = $top * 8
            $lead = [int]$bytes[$top]
            while ($lead -gt 0) { $bitLength++; $lead = $lead -shr 1 }
            $shift = $bitLength - 53
            if ($shift -le 0) { return [double][long]$big }
            if ($shift -gt 1023) { return [double]::PositiveInfinity }
            $scale = [bigint]::Pow(2, $shift)
            $quotient = [bigint]::Divide($big, $scale)
            $remainder = $big - ($quotient * $scale)
            $half = [bigint]::Pow(2, $shift - 1)
            if ($remainder -gt $half -or ($remainder -eq $half -and -not $quotient.IsEven)) {
                $quotient = $quotient + 1
            }
            return ([double][long]$quotient * [Math]::Pow(2, $shift))
        }
        function Parse-PhpExactFloat([string]$rawText) {
            $inv = [System.Globalization.CultureInfo]::InvariantCulture
            $s = $rawText.Trim()
            $neg = $false
            if ($s.StartsWith('-')) { $neg = $true; $s = $s.Substring(1) }
            elseif ($s.StartsWith('+')) { $s = $s.Substring(1) }
            if ($s -cmatch '^(?<int>[0-9]*)(?:\.(?<frac>[0-9]*))?(?:[eE](?<exp>[+-]?[0-9]+))?$') {
                $digits = ($Matches['int'] + $Matches['frac']).TrimStart([char]'0')
                if ($digits.Length -eq 0) {
                    return $(if ($neg) { -0.0 } else { 0.0 })
                }
                $exp10 = [long]0
                if ($Matches['exp'].Length -gt 0) {
                    if (-not [long]::TryParse($Matches['exp'], [System.Globalization.NumberStyles]::AllowLeadingSign, $inv, [ref]$exp10)) {
                        if ($Matches['exp'].StartsWith('-')) { return $(if ($neg) { -0.0 } else { 0.0 }) }
                        return $(if ($neg) { [double]::NegativeInfinity } else { [double]::PositiveInfinity })
                    }
                }
                $fracLen = if ($Matches['frac']) { [long]$Matches['frac'].Length } else { [long]0 }
                $scale10 = $exp10 - $fracLen
                $approxLog10 = $scale10 + $digits.Length - 1
                if ($approxLog10 -lt -326) { return $(if ($neg) { -0.0 } else { 0.0 }) }
                if ($approxLog10 -gt 309) { return $(if ($neg) { [double]::NegativeInfinity } else { [double]::PositiveInfinity }) }
                if ($approxLog10 -le -305) {
                    # Exact IEEE-754 binary64 subnormal/boundary rounding via BigInteger (1 ULP = 2^-1074)
                    $mantBig = [bigint]::Parse($digits, $inv)
                    $pow2 = [int](1074L + $scale10)
                    $pow5 = [int](-$scale10)
                    $num = if ($pow2 -ge 0) { $mantBig -shl $pow2 } else { $mantBig }
                    $den = [bigint]::Pow(5, $pow5)
                    if ($pow2 -lt 0) { $den = $den -shl (-$pow2) }
                    $rem = [bigint]::Zero
                    $q = [bigint]::DivRem($num, $den, [ref]$rem)
                    $twiceRem = $rem -shl 1
                    if ($twiceRem -gt $den -or ($twiceRem -eq $den -and -not $q.IsEven)) {
                        $q = $q + [bigint]::One
                    }
                    if ($q -le ([bigint]::One -shl 53)) {
                        $bits = [long]$q
                        if ($neg) { $bits = $bits -bor [long]0x8000000000000000 }
                        return [BitConverter]::Int64BitsToDouble($bits)
                    }
                }
            }
            $full = if ($neg) { '-' + $s } else { $s }
            try { return [double]::Parse($full, [System.Globalization.NumberStyles]::Float, $inv) }
            catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                return $(if ($neg) { [double]::NegativeInfinity } else { [double]::PositiveInfinity })
            }
        }
        function ConvertFrom-PhpNumberLiteral([string]$token) {
            $text = $token.Replace('_', '')
            $inv = [System.Globalization.CultureInfo]::InvariantCulture
            $radix = 0
            $body = ''
            if ($text -match '^0[xX]') { $radix = 16; $body = $text.Substring(2) }
            elseif ($text -match '^0[bB]') { $radix = 2; $body = $text.Substring(2) }
            elseif ($text -match '^0[oO]') { $radix = 8; $body = $text.Substring(2) }
            elseif ($text -match '^0[0-7]+$') { $radix = 8; $body = $text.Substring(1) }
            if ($radix -ne 0) {
                $big = [bigint]::Zero
                foreach ($ch in $body.ToCharArray()) {
                    $digit = [Convert]::ToInt32([string]$ch, 16)
                    if ($digit -ge $radix) { throw "ALL PHP: Invalid numeric literal '$token'" }
                    $big = $big * $radix + $digit
                }
                if ($big -le [bigint][long]::MaxValue) { return [long]$big }
                return (ConvertTo-PhpDoubleFromBigInt $big)
            }
            if ($text -match '^[0-9]+$') {
                $n = [long]0
                if ([long]::TryParse($text, [System.Globalization.NumberStyles]::None, $inv, [ref]$n)) {
                    return $n
                }
                return (ConvertTo-PhpDoubleFromBigInt ([bigint]::Parse($text, $inv)))
            }
            return (Parse-PhpExactFloat $text)
        }
        function Read-Array([string]$close, [string]$arrayKind = 'short', [long]$startLine = 0) {
            if ($startLine -le 0) {
                $startLine = if ($state.Pos -lt $state.TokenLines.Count) { [long]$state.TokenLines[$state.Pos] } else { [long]$state.Line }
            }
            $entries = [System.Collections.Generic.List[object]]::new()
            $prevArrayLitDepth = if ($state.ContainsKey('InArrayLiteralDepth')) { [int]$state['InArrayLiteralDepth'] } else { 0 }
            $state['InArrayLiteralDepth'] = $prevArrayLitDepth + 1
            if ($state['InArrayLiteralDepth'] -gt 80) {
                Throw-PhpLiteralParseError 'memory exhausted' $startLine
            }
            try {
            if ((Peek-Token) -cne $close) {
                while ($true) {
                    if ((Peek-Token) -ceq ',') {
                        $skipArrLine = if ($entries.Count -gt 0 -and $state.Pos -gt 0) { [long]$state.TokenLines[$state.Pos - 1] } else { [long]$state.TokenLines[$state.Pos] }
                        [void](Next-Token)
                        [void]$entries.Add([pscustomobject]@{
                            Key=$null; Value=$null; Spread=$false; ByReference=$false; Skipped=$true; Line=$skipArrLine
                        })
                        if ((Peek-Token) -ceq $close) { break }
                        continue
                    }
                    $spread = $false
                    $spreadLine = [long]$state.TokenLines[$state.Pos]
                    if ((Peek-Token) -ceq '...') {
                        [void](Next-Token)
                        $spread = $true
                    }
                    $byReference=$false
                    if ((Peek-Token) -ceq '&') {
                        if ($spread) { throw 'ALL PHP: Array spread cannot be by reference' }
                        [void](Next-Token);$byReference=$true
                    }
                    $first = Read-Expr 1
                    $key = $null
                    $value = $first
                    if ((Peek-Token) -ceq '=>') {
                        if ($spread) { throw 'ALL PHP: Spread cannot have explicit key' }
                        if ($byReference) { throw 'ALL PHP: Array key cannot be a reference' }
                        [void](Next-Token)
                        $key = $first
                        if ((Peek-Token) -ceq '&') { [void](Next-Token);$byReference=$true }
                        $value = Read-Expr 1
                    }
                    if ($spread -and $isCli) {
                        $spCat = Get-PhpStaticDefaultCategory $value
                        if ($spCat -in @('int','float','string','true','false','null')) {
                            $spType = if ($spCat -in @('true','false')) { 'bool' } else { $spCat }
                            Throw-PhpStrictCompileError ('Only arrays and Traversables can be unpacked, ' + $spType + ' given') $spreadLine 'ALL PHP: Only arrays can be unpacked in array literals'
                        }
                    }
                    [void]$entries.Add([pscustomobject]@{ Key=$key; Value=$value; Spread=$spread; ByReference=$byReference; Skipped=$false })
                    if ((Peek-Token) -cne ',') { break }
                    [void](Next-Token)
                    if ((Peek-Token) -ceq $close) { break }
                }
            }
            Expect-Token $close
            return [pscustomobject]@{ Kind='array'; Entries=$entries.ToArray(); ArrayKind=$arrayKind; Line=$startLine }
            } finally {
                $state['InArrayLiteralDepth'] = $prevArrayLitDepth
            }
        }
        function Test-PhpDoubleStringHasInterpolation([string]$raw, [bool]$isBody) {
            $s = if ($isBody) { $raw } else {
                if ($raw.Length -ge 2) { $raw.Substring(1, $raw.Length - 2) } else { '' }
            }
            for ($i = 0; $i -lt $s.Length; $i++) {
                if ($s[$i] -ceq '\') { $i++; continue }
                if ($s[$i] -ceq '$' -and ($i + 1) -lt $s.Length -and [string]$s[$i + 1] -cmatch '^[A-Za-z_\x80-\uffff{]$') {
                    return $true
                }
                if ($s[$i] -ceq '{' -and ($i + 1) -lt $s.Length -and $s[$i + 1] -ceq '$') {
                    return $true
                }
            }
            return $false
        }
        function Read-PhpConstExpr {
            $prevDepth = if ($state.ContainsKey('InConstExprParseDepth')) { [int]$state['InConstExprParseDepth'] } else { 0 }
            $state['InConstExprParseDepth'] = $prevDepth + 1
            try { return (Read-Expr 1) } finally { $state['InConstExprParseDepth'] = $prevDepth }
        }
        function Assert-PhpConstantExpression($expr, [long]$errLine, [bool]$allowNew = $true) {
            if ($null -eq $expr -or $state.ParsingInternalPrelude) { return }
            switch ($expr.Kind) {
                'variable' { Throw-PhpStrictCompileError 'Constant expression contains invalid operations' $errLine 'ALL PHP: Variable in constant expression' }
                'dynamic_variable' { Throw-PhpStrictCompileError 'Constant expression contains invalid operations' $errLine 'ALL PHP: Dynamic variable in constant expression' }
                'assign_expr' { Throw-PhpStrictCompileError 'Constant expression contains invalid operations' $errLine 'ALL PHP: Assignment in constant expression' }
                'assign_ref' { Throw-PhpStrictCompileError 'Constant expression contains invalid operations' $errLine 'ALL PHP: Reference assignment in constant expression' }
                'update' { Throw-PhpStrictCompileError 'Constant expression contains invalid operations' $errLine 'ALL PHP: Update in constant expression' }
                'double_string' {
                    $isB = ($expr.PSObject.Properties['IsBody'] -and [bool]$expr.IsBody)
                    if (Test-PhpDoubleStringHasInterpolation ([string]$expr.Raw) $isB) {
                        Throw-PhpStrictCompileError 'Constant expression contains invalid operations' $errLine 'ALL PHP: Interpolation in constant expression'
                    }
                }
                'unary' { Assert-PhpConstantExpression $expr.Arg $errLine $allowNew }
                'binary' { Assert-PhpConstantExpression $expr.Left $errLine $allowNew; Assert-PhpConstantExpression $expr.Right $errLine $allowNew }
                'ternary' {
                    Assert-PhpConstantExpression $expr.Test $errLine $allowNew
                    if ($null -ne $expr.Yes) { Assert-PhpConstantExpression $expr.Yes $errLine $allowNew }
                    Assert-PhpConstantExpression $expr.No $errLine $allowNew
                }
                'array' {
                    foreach ($ent in @($expr.Entries)) {
                        if ($ent.PSObject.Properties['Skipped'] -and [bool]$ent.Skipped) {
                            Throw-PhpStrictCompileError 'Cannot use empty array elements in arrays' $errLine
                        }
                        if ($null -ne $ent.Key) { Assert-PhpConstantExpression $ent.Key $errLine $allowNew }
                        if ($null -ne $ent.Value) { Assert-PhpConstantExpression $ent.Value $errLine $allowNew }
                    }
                }
                'index' {
                    if ($null -eq $expr.Key) { Throw-PhpStrictCompileError 'Cannot use [] for reading' $errLine }
                    Assert-PhpConstantExpression $expr.Base $errLine $allowNew
                    Assert-PhpConstantExpression $expr.Key $errLine $allowNew
                }
                'property' { Assert-PhpConstantExpression $expr.Base $errLine $allowNew }
                'static_property' { Throw-PhpStrictCompileError 'Constant expression contains invalid operations' $errLine 'ALL PHP: Static property in constant expression' }
                'new' {
                    if (-not $allowNew) {
                        Throw-PhpStrictCompileError 'New expressions are not supported in this context' $errLine
                    }
                    foreach ($na in @($expr.Args)) {
                        $naExpr = if ($null -ne $na -and $na.PSObject.Properties['Kind'] -and $na.Kind -ceq 'named_argument') { $na.Expr } else { $na }
                        Assert-PhpConstantExpression $naExpr $errLine $allowNew
                    }
                }
                'cast' {
                    if (-not $allowNew -and $expr.Type -ceq 'object') {
                        Throw-PhpStrictCompileError 'Object casts are not supported in this context' $errLine
                    }
                    Assert-PhpConstantExpression $expr.Arg $errLine $allowNew
                }
                'class_const' {
                    if ($null -ne $expr.Base -and $expr.Base.Kind -cne 'class_name') {
                        if ($expr.PSObject.Properties['Name'] -and [string]$expr.Name -ieq 'class') {
                            Throw-PhpStrictCompileError '(expression)::class cannot be used in constant expressions' $errLine
                        }
                        if ($expr.PSObject.Properties['NameExpr'] -and $null -ne $expr.NameExpr) {
                            Assert-PhpConstantExpression $expr.Base $errLine $allowNew
                            if ($expr.Base.Kind -ceq 'array' -or ($expr.Base.Kind -ceq 'literal' -and -not (Is-PhpStringValue $expr.Base.Value))) {
                                Throw-PhpStrictCompileError 'Class name must be a valid object or a string' $errLine
                            }
                            Assert-PhpConstantExpression $expr.NameExpr $errLine $allowNew
                        } else {
                            Throw-PhpStrictCompileError 'Dynamic class names are not allowed in compile-time class constant references' $errLine
                        }
                    }
                    if ($null -ne $expr.Base -and $expr.Base.Kind -ceq 'class_name' -and [string]$expr.Base.Name -ieq 'static') {
                        if ($expr.PSObject.Properties['Name'] -and [string]$expr.Name -ieq 'class') {
                            Throw-PhpStrictCompileError 'static::class cannot be used for compile-time class name resolution' $errLine 'ALL PHP: static::class in constant expression'
                        }
                        Throw-PhpStrictCompileError '"static::" is not allowed in compile-time constants' $errLine
                    }
                    if ($null -ne $expr.Base -and $expr.Base.Kind -ceq 'class_name' -and
                        $expr.PSObject.Properties['Name'] -and [string]$expr.Name -ieq 'class') {
                        if ([string]$expr.Base.Name -ieq 'parent' -and -not [bool]$state['ParseClassIsTrait'] -and
                            ([string]::IsNullOrEmpty([string]$state.ParseClassName) -or [string]::IsNullOrEmpty([string]$state['ParseClassParent']))) {
                            Throw-PhpStrictCompileError 'Cannot use "parent" when current class scope has no parent' $errLine 'ALL PHP: parent::class without parent in constant expression'
                        }
                    }
                }
                'first_class_function' { }
                'closure' {
                    $clErrLine = if ($expr.PSObject.Properties['DefinitionLine'] -and $null -ne $expr.DefinitionLine) { [long]$expr.DefinitionLine } else { $errLine }
                    if ($expr.PSObject.Properties['Arrow'] -and [bool]$expr.Arrow) {
                        Throw-PhpStrictCompileError 'Arrow functions are not supported in constant expressions' $clErrLine
                    }
                    if (-not ($expr.PSObject.Properties['Static'] -and [bool]$expr.Static)) {
                        Throw-PhpStrictCompileError 'Closures in constant expressions must be static' $clErrLine
                    }
                    if ($expr.PSObject.Properties['Captures'] -and $null -ne $expr.Captures -and @($expr.Captures).Count -gt 0) {
                        Throw-PhpStrictCompileError 'Cannot use(...) variables in constant expression' $clErrLine
                    }
                }
                'first_class_method' { Throw-PhpStrictCompileError 'Constant expression contains invalid operations' $errLine 'ALL PHP: Instance method FCC in constant expression' }
                'first_class_static' {
                    if ($null -eq $expr.Base -or $expr.Base.Kind -cne 'class_name' -or $null -ne $expr.NameExpr) {
                        Throw-PhpStrictCompileError 'Constant expression contains invalid operations' $errLine 'ALL PHP: Dynamic static method FCC in constant expression'
                    }
                    if ([string]$expr.Base.Name -ieq 'static') {
                        Throw-PhpStrictCompileError '"static" is not allowed in compile-time constants' $errLine 'ALL PHP: static:: in constant expression'
                    }
                }
                'first_class_invoke' {
                    if ($null -ne $expr.Callee -and $expr.Callee.Kind -ceq 'literal' -and -not (Is-PhpStringValue $expr.Callee.Value)) {
                        Throw-PhpStrictCompileError 'Illegal function name' $errLine 'ALL PHP: Illegal function name in constant expression'
                    }
                    Throw-PhpStrictCompileError 'Cannot use dynamic function name in constant expression' $errLine 'ALL PHP: Dynamic callable FCC in constant expression'
                }
                { $_ -in @('call','method','static_method','invoke','nullsafe_method','nullsafe_property','clone','yield','yield_from','match','include','eval','exit','print','throw_expr','isset','empty') } {
                    Throw-PhpStrictCompileError 'Constant expression contains invalid operations' $errLine 'ALL PHP: Invalid operation in constant expression'
                }
            }
        }
        function Read-PhpPropertyHooksBlock([string]$ownerName, [string]$propName, [long]$propLine, [string]$visibility, [bool]$isStatic, [bool]$isReadOnly, [bool]$isAbstractProp, [bool]$isInterface, [bool]$isTrait) {
            if ($isStatic) {
                Throw-PhpStrictCompileError 'Cannot declare hooks for static property' $propLine 'ALL PHP: Static property hooks are not supported by PHP'
            }
            if ($isReadOnly) {
                Throw-PhpStrictCompileError 'Hooked properties cannot be readonly' $propLine 'ALL PHP: readonly property cannot declare hooks'
            }
            Expect-Token '{'
            if ((Peek-Token) -ceq '}') {
                Throw-PhpStrictCompileError 'Property hook list must not be empty' $propLine 'ALL PHP: Property hook list must not be empty'
            }
            $getHook = $null
            $setHook = $null
            $seenHookNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            $hookBacked = $false
            while ((Peek-Token) -cne '}') {
                if ((Peek-Token) -ceq '(EOF)') {
                    throw 'ALL PHP: Missing property hook closing brace'
                }
                $hookAttrList = [System.Collections.Generic.List[object]]::new()
                while ((Peek-Token) -ceq '#[') {
                    $hkAttrs = Read-PhpAttributes
                    Assert-PhpBuiltinAttributeTargets $hkAttrs 'property_hook'
                    foreach ($ha in $hkAttrs) { [void]$hookAttrList.Add($ha) }
                }
                $hookFinal = $false
                $hookAbstractMod = $false
                while ((Peek-Token) -in @('final','abstract','public','protected','private','static','readonly')) {
                    $hmLine = [long]$state.TokenLines[$state.Pos]
                    $hmTok = Next-Token
                    $hmLow = ConvertTo-PhpAsciiLower $hmTok
                    if ($hmLow -in @('public','protected','private','static','readonly')) {
                        Throw-PhpStrictCompileError ('Cannot use the ' + $hmLow + ' modifier on a property hook') $hmLine ("ALL PHP: Unknown property hook '$hmLow'")
                    }
                    if ($hmLow -ceq 'final') { $hookFinal = $true }
                    elseif ($hmLow -ceq 'abstract') { $hookAbstractMod = $true }
                }
                $hookByRef = $false
                if ((Peek-Token) -ceq '&') { [void](Next-Token); $hookByRef = $true }
                $phpStrictHookLine = [long]$state.TokenLines[$state.Pos]
                $hookName = Next-Token
                $hookKey = ConvertTo-PhpAsciiLower $hookName
                if ($hookKey -cnotin @('get','set')) {
                    Throw-PhpStrictCompileError ('Unknown hook "' + $hookName + '" for property ' + (Format-PhpClassDisplayName $ownerName) + '::$' + $propName + ', expected "get" or "set"') $phpStrictHookLine ("ALL PHP: Unknown property hook '$hookName'")
                }
                if ($hookFinal -and $visibility -ceq 'private') {
                    Throw-PhpStrictCompileError 'Property hook cannot be both final and private' $phpStrictHookLine 'ALL PHP: Property hook cannot be both final and private'
                }
                if ($hookByRef -and $hookKey -cne 'get') {
                    Throw-PhpStrictCompileError 'Only the get hook can return by reference' $phpStrictHookLine
                }
                if (-not $seenHookNames.Add($hookKey)) {
                    Throw-PhpStrictCompileError ('Cannot redeclare property hook "' + $hookKey + '"') $phpStrictHookLine 'ALL PHP: Duplicate property hook'
                }
                $hookParams = @()
                if ((Peek-Token) -ceq '(') {
                    if ($hookKey -ceq 'get') {
                        Throw-PhpStrictCompileError ('get hook of property ' + (Format-PhpClassDisplayName $ownerName) + '::$' + $propName + ' must not have a parameter list') $phpStrictHookLine 'ALL PHP: Getter hook takes no arguments'
                    }
                    $hookParams = Read-Parameters $false
                    if ($hookParams.Count -ne 1) {
                        Throw-PhpStrictCompileError ('set hook of property ' + (Format-PhpClassDisplayName $ownerName) + '::$' + $propName + ' must have exactly 1 parameter') $phpStrictHookLine 'ALL PHP: Setter hook must have one regular parameter'
                    }
                    $sp = $hookParams[0]
                    if ($sp.ByRef) {
                        Throw-PhpStrictCompileError ('Parameter $' + $sp.Name + ' of set hook ' + (Format-PhpClassDisplayName $ownerName) + '::$' + $propName + ' must not be pass-by-reference') $phpStrictHookLine 'ALL PHP: Setter hook must have one regular parameter'
                    }
                    if ($sp.Variadic) {
                        Throw-PhpStrictCompileError ('Parameter $' + $sp.Name + ' of set hook ' + (Format-PhpClassDisplayName $ownerName) + '::$' + $propName + ' must not be variadic') $phpStrictHookLine 'ALL PHP: Setter hook must have one regular parameter'
                    }
                    if ($null -ne $sp.Default) {
                        Throw-PhpStrictCompileError ('Parameter $' + $sp.Name + ' of set hook ' + (Format-PhpClassDisplayName $ownerName) + '::$' + $propName + ' must not have a default value') $phpStrictHookLine 'ALL PHP: Setter hook must have one regular parameter'
                    }
                }
                $body = $null
                $expr = $null
                $arrow = $false
                $hookIsAbstract = $false
                $hookSourceStart = $state.Pos
                $oldParseHookProp = $state.ParseHookPropName
                $oldParseHookKind = $state.ParseHookKind
                $state.ParseHookPropName = $propName
                $state.ParseHookKind = $hookKey
                try {
                    if ((Peek-Token) -ceq '=>') {
                        if ($isInterface) {
                            Throw-PhpStrictCompileError 'Property hook in interface cannot have body' $phpStrictHookLine
                        }
                        Expect-Token '=>'
                        $expr = Read-Expr 1
                        Expect-Token ';'
                        $arrow = $true
                    } elseif ((Peek-Token) -ceq '{') {
                        if ($isInterface) {
                            Throw-PhpStrictCompileError 'Property hook in interface cannot have body' $phpStrictHookLine
                        }
                        $body = Read-Statement
                    } elseif ((Peek-Token) -ceq ';') {
                        [void](Next-Token)
                        $hookIsAbstract = $true
                    } else {
                        throw 'ALL PHP: Expected property hook body'
                    }
                } finally {
                    $state.ParseHookPropName = $oldParseHookProp
                    $state.ParseHookKind = $oldParseHookKind
                }
                if ($hookIsAbstract -and $hookFinal) {
                    Throw-PhpStrictCompileError 'Property hook cannot be both abstract and final' $phpStrictHookLine
                }
                if ($hookAbstractMod -and -not $hookIsAbstract) {
                    Throw-PhpStrictCompileError ('Abstract property hook ' + (Format-PhpClassDisplayName $ownerName) + '::$' + $propName + '::' + $hookKey + '() cannot contain body') $phpStrictHookLine
                }
                if ($hookKey -ceq 'set' -and $arrow) {
                    $hookBacked = $true
                }
                $astHasThisProp = if ($null -ne $expr) {
                    Test-PhpAstReferencesThisProperty $expr $propName
                } elseif ($null -ne $body) {
                    Test-PhpAstReferencesThisProperty $body $propName
                } else { $false }
                if ($astHasThisProp) {
                    $hookBacked = $true
                }
                $hookIsGen = if ($null -ne $body) { Test-PhpContainsYield $body } else { $false }
                $hook = [pscustomobject]@{
                    Body=$body; Expr=$expr; Arrow=$arrow; Params=$hookParams; DefinitionLine=$phpStrictHookLine; ReturnByRef=$hookByRef
                    Final=$hookFinal; Abstract=($hookIsAbstract -or $isInterface); AbstractMod=$hookAbstractMod; Attributes=$hookAttrList.ToArray()
                    HookOwner=$ownerName; TraitOwner=$(if($isTrait){$ownerName}else{''}); IsGenerator=$hookIsGen
                }
                if ($hookKey -ceq 'get') { $getHook = $hook }
                else { $setHook = $hook }
            }
            Expect-Token '}'
            if ($isAbstractProp -and -not $isInterface) {
                $hasAbsHook = (($null -ne $getHook -and $getHook.Abstract) -or ($null -ne $setHook -and $setHook.Abstract))
                if (-not $hasAbsHook) {
                    Throw-PhpStrictCompileError ('Abstract property ' + (Format-PhpClassDisplayName $ownerName) + '::$' + $propName + ' must specify at least one abstract hook') $propLine
                }
            }
            return [pscustomobject]@{
                GetHook=$getHook; SetHook=$setHook; HookBacked=$hookBacked
            }
        }
        function Read-PhpClassBody([string]$name, [bool]$isTrait, [bool]$isAbstract, [bool]$isReadonlyClass, [string]$parentClassName = '') {
            Expect-Token '{'
            $oldParseClassName = $state.ParseClassName
            $oldParseClassParent = $state['ParseClassParent']
            $oldParseClassIsTrait = [bool]$state['ParseClassIsTrait']
            $oldParseHookProp = $state.ParseHookPropName
            $oldParseHookKind = $state.ParseHookKind
            $oldClassBodyDepth = if ($state.ContainsKey('InClassBodyDepth')) { [int]$state['InClassBodyDepth'] } else { 0 }
            $state.ParseClassName = $name
            $state['ParseClassParent'] = $parentClassName
            $state['ParseClassIsTrait'] = $isTrait
            $state.ParseHookPropName = ''
            $state.ParseHookKind = ''
            $state['InClassBodyDepth'] = $oldClassBodyDepth + 1
            try {
            $methods = [System.Collections.Generic.List[object]]::new()
            $properties = [System.Collections.Generic.List[object]]::new()
            $constants = [System.Collections.Generic.List[object]]::new()
            $traits = [System.Collections.Generic.List[string]]::new()
            $traitUses = [System.Collections.Generic.List[object]]::new()
            while ((Peek-Token) -cne '}') {
                if ((Peek-Token) -ceq '(EOF)') { throw 'ALL PHP: Missing class closing brace' }
                if ((Peek-Token) -eq 'use') {
                    [void](Next-Token)
                    $usedNames=[System.Collections.Generic.List[string]]::new()
                    $usedNameLines=[System.Collections.Generic.List[long]]::new()
                    $adaptations=[System.Collections.Generic.List[object]]::new()
                    while ($true) {
                        $traitNameLine=[long]$state.TokenLines[$state.Pos]
                        $traitName=Next-Token
                        if ($traitName -ieq 'static') {
                            Throw-PhpStrictCompileError 'Cannot use "static" as trait name, as it is reserved' $traitNameLine
                        }
                        if ($traitName -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                            throw 'ALL PHP: Expected trait name'
                        }
                        [void]$traits.Add($traitName)
                        [void]$usedNames.Add($traitName)
                        [void]$usedNameLines.Add($traitNameLine)
                        if ((Peek-Token) -cne ',') { break }
                        [void](Next-Token)
                    }
                    if ((Peek-Token) -eq '{') {
                        [void](Next-Token)
                        while ((Peek-Token) -cne '}') {
                            if ((Peek-Token) -eq '(EOF)') {
                                throw 'ALL PHP: Missing trait adaptation closing brace'
                            }
                            $adaptLine=[long]$state.TokenLines[$state.Pos]
                            $sourceTrait=$null
                            $sourceTraitLine=$adaptLine
                            $member=Next-Token
                            if ((Peek-Token) -ceq '::') {
                                if ($member -ieq 'static') {
                                    Throw-PhpStrictCompileError 'Cannot use "static" as trait name, as it is reserved' $sourceTraitLine
                                }
                                $sourceTrait=$member
                                [void](Next-Token)
                                $member=Next-Token
                            }
                            if ($member -ceq '<?=') {
                                Throw-PhpLiteralParseError 'Cannot use "<?=" as an identifier' ([long]$state.TokenLines[$state.Pos - 1])
                            }
                            if ($member -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                                throw 'ALL PHP: Expected trait method name'
                            }
                            $action=Next-Token
                            if ($action -eq 'insteadof') {
                                if ($null -eq $sourceTrait) {
                                    throw 'ALL PHP: insteadof requires qualified trait method'
                                }
                                $excluded=[System.Collections.Generic.List[string]]::new()
                                $excludedLines=[System.Collections.Generic.List[long]]::new()
                                while ($true) {
                                    $loserLine=[long]$state.TokenLines[$state.Pos]
                                    $loser=Next-Token
                                    if ($loser -ieq 'static') {
                                        Throw-PhpStrictCompileError 'Cannot use "static" as trait name, as it is reserved' $loserLine
                                    }
                                    if ($loser -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                                        throw 'ALL PHP: Expected excluded trait name'
                                    }
                                    [void]$excluded.Add($loser)
                                    [void]$excludedLines.Add($loserLine)
                                    if ((Peek-Token) -cne ',') { break }
                                    [void](Next-Token)
                                }
                                Expect-Token ';'
                                [void]$adaptations.Add([pscustomobject]@{
                                    Kind='insteadof'; Trait=$sourceTrait; TraitLine=$sourceTraitLine
                                    Method=$member; Excluded=$excluded.ToArray(); ExcludedLines=$excludedLines.ToArray(); Line=$adaptLine
                                })
                            } elseif ($action -eq 'as') {
                                $visibility=$null
                                $aliasFinal=$false
                                $alias=$null
                                while ($true) {
                                    $peekMod = Peek-Token
                                    $aliasModLine=[long]$state.TokenLines[$state.Pos]
                                    if ($peekMod -eq 'readonly') {
                                        Throw-PhpStrictCompileError 'Cannot use the readonly modifier on a method' $aliasModLine 'ALL PHP: readonly modifier cannot be applied to method'
                                    }
                                    if ($peekMod -eq 'static') {
                                        Throw-PhpStrictCompileError 'Cannot use "static" as method modifier in trait alias' $aliasModLine
                                    }
                                    if ($peekMod -eq 'abstract') {
                                        Throw-PhpStrictCompileError 'Cannot use "abstract" as method modifier in trait alias' $aliasModLine
                                    }
                                    if ($peekMod -in @('public','protected','private')) {
                                        $vTok = Next-Token
                                        if ($null -ne $visibility) {
                                            Throw-PhpStrictCompileError 'Multiple access type modifiers are not allowed' $aliasModLine '' $false $true
                                        }
                                        $visibility = $vTok
                                        continue
                                    }
                                    if ($peekMod -eq 'final') {
                                        [void](Next-Token)
                                        if ($aliasFinal) {
                                            Throw-PhpStrictCompileError 'Multiple final modifiers are not allowed' $aliasModLine '' $false $true
                                        }
                                        $aliasFinal = $true
                                        continue
                                    }
                                    break
                                }
                                if ((Peek-Token) -cne ';') {
                                    $alias=Next-Token
                                    if ($alias -ceq '<?=') {
                                        Throw-PhpLiteralParseError 'Cannot use "<?=" as an identifier' ([long]$state.TokenLines[$state.Pos - 1])
                                    }
                                    if ($alias -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                                        throw 'ALL PHP: Invalid trait alias name'
                                    }
                                }
                                if ($null -eq $visibility -and -not $aliasFinal -and $null -eq $alias) {
                                    throw 'ALL PHP: Trait alias requires a name or visibility'
                                }
                                Expect-Token ';'
                                [void]$adaptations.Add([pscustomobject]@{
                                    Kind='alias'; Trait=$sourceTrait; TraitLine=$sourceTraitLine
                                    Method=$member; Alias=$alias; Visibility=$visibility; Final=$aliasFinal; Line=$adaptLine
                                })
                            } else {
                                throw 'ALL PHP: Expected as or insteadof in trait adaptation'
                            }
                        }
                        Expect-Token '}'
                    } else { Expect-Token ';' }
                    [void]$traitUses.Add([pscustomobject]@{
                        Names=$usedNames.ToArray(); NameLines=$usedNameLines.ToArray(); Adaptations=$adaptations.ToArray()
                    })
                    continue
                }
                $memberDoc = if ($state.ContainsKey('TokenDocs') -and $state.TokenDocs.ContainsKey($state.Pos)) { [string]$state.TokenDocs[$state.Pos] } else { '' }
                $memberAttrs = @()
                if ((Peek-Token) -ceq '#[') { $memberAttrs = Read-PhpAttributes }
                if ($memberDoc.Length -eq 0 -and $state.ContainsKey('TokenDocs') -and $state.TokenDocs.ContainsKey($state.Pos)) {
                    $memberDoc = [string]$state.TokenDocs[$state.Pos]
                }
                $visibility='public'
                $setVisibility=''
                $setVisibilityLine=[long]0
                $hasExplicitGetVisibility=$false
                $hasVar=$false
                $isStatic=$false
                $isAbstractMethod=$false
                $isFinalMethod=$false
                $isReadonlyProperty=$false
                $modifiers=[System.Collections.Generic.HashSet[string]]::new(
                    [System.StringComparer]::Ordinal)
                while ((Peek-Token) -imatch '^(?:public|protected|private)(?:\(set\))?$|^var$|^static$|^abstract$|^final$|^readonly$') {
                    $modLine=[long]$state.TokenLines[$state.Pos]
                    $rawMod=Next-Token
                    $isSetModifier=$false
                    $modifier = $rawMod.ToLowerInvariant()
                    $parenSetPos = $modifier.IndexOf('(set)')
                    if ($parenSetPos -gt 0) {
                        $modifier = $modifier.Substring(0, $parenSetPos)
                        $isSetModifier=$true
                    }
                    $modKey=if($isSetModifier){$modifier+'(set)'}else{$modifier}
                    $addedMod = $modifiers.Add($modKey)
                    if ($modKey -in @('public','protected','private') -and (-not $addedMod -or $hasVar -or $hasExplicitGetVisibility)) {
                        $legacyVis = if (-not $addedMod) { 'ALL PHP: Duplicate class member modifier' } else { 'ALL PHP: Conflicting visibility modifiers' }
                        Throw-PhpStrictCompileError 'Multiple access type modifiers are not allowed' $modLine $legacyVis $false $true
                    }
                    if (-not $addedMod) {
                        Throw-PhpStrictCompileError ('Multiple ' + $modKey + ' modifiers are not allowed') $modLine 'ALL PHP: Duplicate class member modifier' $false $true
                    }
                    if ($isSetModifier) {
                        if ($hasVar -or -not [string]::IsNullOrEmpty($setVisibility)) {
                            Throw-PhpStrictCompileError 'Multiple access type modifiers are not allowed' $modLine 'ALL PHP: Conflicting set visibility modifiers' $false $true
                        }
                        $setVisibility=$modifier
                        $setVisibilityLine=$modLine
                    } elseif ($modifier -in @('public','private','protected')) {
                        $visibility=$modifier
                        $hasExplicitGetVisibility=$true
                    } elseif ($modifier -eq 'var') {
                        if ($hasExplicitGetVisibility -or -not [string]::IsNullOrEmpty($setVisibility)) {
                            throw 'ALL PHP: Conflicting visibility modifiers'
                        }
                        $hasVar=$true
                        $visibility='public'
                    } elseif ($modifier -eq 'static') { $isStatic=$true }
                    elseif ($modifier -eq 'abstract') { $isAbstractMethod=$true }
                    elseif ($modifier -eq 'final') { $isFinalMethod=$true }
                    elseif ($modifier -eq 'readonly') { $isReadonlyProperty=$true }
                }
                if ((Peek-Token) -eq 'case') {
                    Throw-PhpStrictCompileError 'Case can only be used in enums' ([long]$state.TokenLines[$state.Pos]) 'ALL PHP: Case can only be used in enums'
                }
                if ((Peek-Token) -eq 'function') {
                    if ($hasVar) { throw 'ALL PHP: var modifier cannot be applied to method' }
                    if ($isReadonlyProperty) {
                        Throw-PhpStrictCompileError 'Cannot use the readonly modifier on a method' ([long]$state.TokenLines[$state.Pos]) 'ALL PHP: readonly modifier cannot be applied to method'
                    }
                    if (-not [string]::IsNullOrEmpty($setVisibility)) {
                        Throw-PhpStrictCompileError 'Methods cannot have asymmetric visibility' $setVisibilityLine
                    }
                    if ($isAbstractMethod -and $isFinalMethod) {
                        $errLine = [long]$state.TokenLines[$state.Pos]
                        Throw-PhpStrictCompileError 'Cannot use the final modifier on an abstract method' $errLine 'ALL PHP: Method cannot be both abstract and final'
                    }
                    $method = Read-Function $isAbstractMethod $true '' $name $visibility
                    if ($isAbstractMethod -and $name -like '*@anonymous*') {
                        Throw-PhpStrictCompileError ('Anonymous class method ' + $method.Name + '() must not be abstract') ([long]$method.DefinitionLine) 'ALL PHP: Abstract methods require an abstract class'
                    }
                    if ($isAbstractMethod -and -not $isAbstract -and -not $isTrait) {
                        Throw-PhpStrictCompileError ('Class ' + $name + ' declares abstract method ' + $method.Name + '() and must therefore be declared abstract') ([long]$method.DefinitionLine) 'ALL PHP: Abstract methods require an abstract class'
                    }
                    if ($isAbstractMethod -and $visibility -eq 'private' -and -not $isTrait) {
                        Throw-PhpStrictCompileError ('Abstract function ' + $name + '::' + $method.Name + '() cannot be declared private') ([long]$method.DefinitionLine) 'ALL PHP: Abstract methods cannot be private'
                    }
                    $effectiveFinal = $isFinalMethod
                    if ($isFinalMethod -and $visibility -eq 'private' -and $method.Name -ine '__construct') {
                        [void]$state.LiteralWarnings.Add([pscustomobject]@{
                            Level = [long]2
                            Message = 'Private methods cannot be final as they are never overridden by other classes'
                            Line = [long]$method.DefinitionLine
                        })
                        if (-not $isTrait) { $effectiveFinal = $false }
                    }
                    Assert-PhpMagicMethodSignature $name $method $isStatic $visibility
                    $method.Visibility=$visibility
                    $method.Static=$isStatic
                    $method.Owner=$name
                    $method.Abstract=$isAbstractMethod
                    $method.Final=$effectiveFinal
                    $method | Add-Member -NotePropertyName Attributes -NotePropertyValue $memberAttrs -Force
                    $method | Add-Member -NotePropertyName DocComment -NotePropertyValue $memberDoc -Force
                    Assert-PhpBuiltinAttributeTargets $memberAttrs 'method'
                    Assert-PhpNoDiscardCallable $method $memberAttrs $name
                    if ($isTrait) {
                        $method | Add-Member -NotePropertyName TraitOwner -NotePropertyValue $name -Force
                    }
                    [void]$methods.Add($method)
                    if ($method.Name -ieq '__construct') {
                        foreach ($parameter in $method.Params) {
                            if (-not $parameter.Promoted) { continue }
                            $paramSetVis=if($parameter.PSObject.Properties['SetVisibility']){[string]$parameter.SetVisibility}else{''}
                            if (-not [string]::IsNullOrEmpty($paramSetVis)) {
                                if ([string]::IsNullOrEmpty($parameter.TypeName)) {
                                    Throw-PhpStrictCompileError ('Property with asymmetric visibility ' + $name + '::$' + $parameter.Name + ' must have type') ([long]$parameter.DefinitionLine)
                                }
                                $getRank=if($parameter.Visibility-ceq'public'){3}elseif($parameter.Visibility-ceq'protected'){2}else{1}
                                $setRank=if($paramSetVis-ceq'public'){3}elseif($paramSetVis-ceq'protected'){2}else{1}
                                if ($setRank -gt $getRank) {
                                    Throw-PhpStrictCompileError ('Visibility of property ' + $name + '::$' + $parameter.Name + ' must not be weaker than set visibility') ([long]$parameter.DefinitionLine)
                                }
                            }
                            if (($isReadonlyClass -or [bool]$parameter.Readonly) -and [string]::IsNullOrEmpty($parameter.TypeName)) {
                                Throw-PhpStrictCompileError ('Readonly property ' + (Format-PhpClassDisplayName $name) + '::$' + $parameter.Name + ' must have type') ([long]$parameter.DefinitionLine) 'ALL PHP: Promoted readonly property must have a type'
                            }
                            $prmHasHooks = ($parameter.PSObject.Properties['HasHooks'] -and [bool]$parameter.HasHooks)
                            if (($isReadonlyClass -or [bool]$parameter.Readonly) -and $prmHasHooks) {
                                Throw-PhpStrictCompileError 'Hooked properties cannot be readonly' ([long]$parameter.DefinitionLine) 'ALL PHP: readonly property cannot declare hooks'
                            }
                            $prmFinal = ($parameter.PSObject.Properties['Final'] -and [bool]$parameter.Final)
                            if ($prmFinal -and $parameter.Visibility -ceq 'private') {
                                Throw-PhpStrictCompileError 'Property cannot be both final and private' ([long]$parameter.DefinitionLine)
                            }
                            if (-not [string]::IsNullOrEmpty([string]$parameter.TypeName)) {
                                foreach ($ptAtom in ([string]$parameter.TypeName -split '[\?\s\|&\(\)]+')) {
                                    $ptClean = $ptAtom.Trim().ToLowerInvariant()
                                    if ($ptClean -ceq 'static') {
                                        Throw-PhpLiteralParseError 'syntax error, unexpected token "static"' ([long]$parameter.DefinitionLine)
                                    }
                                    if ($ptClean -in @('callable','void','never')) {
                                        Throw-PhpStrictCompileError ('Property ' + (Format-PhpClassDisplayName $name) + '::$' + $parameter.Name + ' cannot have type ' + (Get-PhpDeclaredTypeDisplay ([string]$parameter.TypeName))) ([long]$parameter.DefinitionLine)
                                    }
                                }
                            }
                            [void]$properties.Add([pscustomobject]@{
                                Name=$parameter.Name; Default=$null
                                Visibility=$parameter.Visibility; SetVisibility=$paramSetVis; Static=$false
                                Owner=$name; TypeName=$parameter.TypeName
                                Readonly=([bool]$parameter.Readonly -or $isReadonlyClass)
                                Abstract=$false; Final=$prmFinal
                                GetHook=$(if($parameter.PSObject.Properties['GetHook']){$parameter.GetHook}else{$null})
                                SetHook=$(if($parameter.PSObject.Properties['SetHook']){$parameter.SetHook}else{$null})
                                HookBacked=$(if($parameter.PSObject.Properties['HookBacked']){[bool]$parameter.HookBacked}else{$false})
                                HasHooks=$prmHasHooks
                                Attributes=$parameter.Attributes; Promoted=$true
                                DefinitionLine=([long]$parameter.DefinitionLine)
                            })
                        }
                    }
                } elseif ((Peek-Token) -eq 'const') {
                    if ($memberDoc.Length -eq 0 -and $state.ContainsKey('TokenDocs') -and $state.TokenDocs.ContainsKey($state.Pos)) {
                        $memberDoc = [string]$state.TokenDocs[$state.Pos]
                    }
                    $constDeclLine = [long]$state.TokenLines[$state.Pos]
                    if ($isStatic) { Throw-PhpStrictCompileError 'Cannot use the static modifier on a class constant' $constDeclLine 'ALL PHP: Unsupported constant modifier' }
                    if ($isAbstractMethod) { Throw-PhpStrictCompileError 'Cannot use the abstract modifier on a class constant' $constDeclLine 'ALL PHP: Unsupported constant modifier' }
                    if ($isReadonlyProperty) { Throw-PhpStrictCompileError 'Cannot use the readonly modifier on a class constant' $constDeclLine 'ALL PHP: Unsupported constant modifier' }
                    if ($hasVar -or -not [string]::IsNullOrEmpty($setVisibility)) {
                        Throw-PhpStrictCompileError "Cannot use 'var' or set-visibility as constant modifier" $constDeclLine 'ALL PHP: Unsupported constant modifier'
                    }
                    [void](Next-Token)
                    $constType = ''
                    if ($state.Pos + 1 -lt $state.Tokens.Count -and $state.Tokens[$state.Pos + 1] -cne '=' -and
                        (Test-PhpStartsTypeAnnotation)) {
                        $constType = Read-PhpTypeAnnotation
                    }
                    $constIdx = 0
                    while ($true) {
                        $eachConstDoc = if ($state.ContainsKey('TokenDocs') -and $state.TokenDocs.ContainsKey($state.Pos)) { [string]$state.TokenDocs[$state.Pos] } else { $memberDoc }
                        $eachConstLine = [long]$state.TokenLines[$state.Pos]
                        $constName = Next-Token
                        if ($constName -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                            throw 'ALL PHP: Expected class constant name'
                        }
                        if (Test-PhpNameEqual $constName 'class') {
                            Throw-PhpStrictCompileError "A class constant must not be called 'class'; it is reserved for class name fetching" $eachConstLine
                        }
                        if (-not [string]::IsNullOrEmpty($constType)) {
                            Assert-PhpClassConstantTypeValid $constType $name $constName $eachConstLine
                        }
                        if ($isFinalMethod -and $visibility -ceq 'private') {
                            Throw-PhpStrictCompileError ('Private constant ' + (Format-PhpClassDisplayName $name) + '::' + $constName + ' cannot be final as it is not visible to other classes') $eachConstLine
                        }
                        Expect-Token '='
                        $constValue=Read-PhpConstExpr
                        Assert-PhpConstantExpression $constValue $eachConstLine $false
                        [void]$constants.Add([pscustomobject]@{
                            Name=$constName; Value=$constValue; Visibility=$visibility; Final=$isFinalMethod
                            TypeName=$constType; Attributes=$memberAttrs; Line=$eachConstLine; DocComment=$eachConstDoc
                            ContinueGroup=($constIdx -gt 0)
                        })
                        $constIdx++
                        if ((Peek-Token) -cne ',') { break }
                        [void](Next-Token)
                    }
                    Assert-PhpBuiltinAttributeTargets $memberAttrs 'class_constant'
                    Expect-Token ';'
                } else {
                    $propertyType=''
                    $propTypeLine = if ($state.Pos -lt $state.TokenLines.Count) { [long]$state.TokenLines[$state.Pos] } else { [long]$state.Line }
                    if (Test-PhpStartsTypeAnnotation) {
                        $propertyType=Read-PhpTypeAnnotation 'variable'
                        foreach ($ptAtom in ($propertyType -split '[\?\s\|&\(\)]+')) {
                            $ptLow = $ptAtom.Trim().ToLowerInvariant()
                            if ($ptLow -ceq 'static') {
                                Throw-PhpLiteralParseError 'syntax error, unexpected token "static"' $propTypeLine
                            }
                        }
                    }
                    if ((Peek-Token) -cnotmatch '^\$[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                        throw "ALL PHP: Unsupported class member '$(Peek-Token)'"
                    }
                    $isReadOnly=($isReadonlyProperty -or $isReadonlyClass)
                    $compilerPropertyPosition=[long]$state.Pos
                    $phpStrictPropertyLine=[long]$state.TokenLines[$state.Pos]
                    $propName = (Next-Token).Substring(1)
                    if (-not [string]::IsNullOrEmpty($propertyType)) {
                        foreach ($ptAtom in ($propertyType -split '[\?\s\|&\(\)]+')) {
                            $ptLow = $ptAtom.Trim().ToLowerInvariant()
                            if ($ptLow -in @('callable','void','never')) {
                                Throw-PhpStrictCompileError ('Property ' + (Format-PhpClassDisplayName $name) + '::$' + $propName + ' cannot have type ' + (Get-PhpDeclaredTypeDisplay $propertyType)) $phpStrictPropertyLine 'ALL PHP: callable/void/never cannot be used as property types'
                            }
                        }
                    }
                    if ($isAbstractMethod -and $isFinalMethod) {
                        Throw-PhpStrictCompileError 'Cannot use the final modifier on an abstract property' $phpStrictPropertyLine
                    }
                    if ($isFinalMethod -and $visibility -ceq 'private') {
                        Throw-PhpStrictCompileError 'Property cannot be both final and private' $phpStrictPropertyLine
                    }
                    if ($isReadOnly -and $isStatic) {
                        $roStaticMsg = ('Static property ' + (Format-PhpClassDisplayName $name) + '::$' + $propName + ' cannot be readonly')
                        Throw-PhpStrictCompileError $roStaticMsg $phpStrictPropertyLine 'ALL PHP: readonly static property is not allowed'
                    }
                    if ($isReadOnly -and [string]::IsNullOrEmpty($propertyType)) {
                        Throw-PhpStrictCompileError ('Readonly property ' + (Format-PhpClassDisplayName $name) + '::$' + $propName + ' must have type') $phpStrictPropertyLine 'ALL PHP: readonly property requires a type'
                    }
                    if (-not [string]::IsNullOrEmpty($setVisibility)) {
                        if ([string]::IsNullOrEmpty($propertyType)) {
                            Throw-PhpStrictCompileError ('Property with asymmetric visibility ' + $name + '::$' + $propName + ' must have type') $phpStrictPropertyLine
                        }
                        $getRank=if($visibility-ceq'public'){3}elseif($visibility-ceq'protected'){2}else{1}
                        $setRank=if($setVisibility-ceq'public'){3}elseif($setVisibility-ceq'protected'){2}else{1}
                        if ($setRank -gt $getRank) {
                            Throw-PhpStrictCompileError ('Visibility of property ' + $name + '::$' + $propName + ' must not be weaker than set visibility') $phpStrictPropertyLine
                        }
                    }
                    $defaultExpr = $null
                    if ((Peek-Token) -ceq '=') {
                        [void](Next-Token)
                        $defaultExpr = Read-PhpConstExpr
                        Assert-PhpConstantExpression $defaultExpr $phpStrictPropertyLine $false
                    }
                    $getHook=$null
                    $setHook=$null
                    $hasHooks=((Peek-Token) -ceq '{')
                    if ($isAbstractMethod -and -not $hasHooks) {
                        Throw-PhpStrictCompileError 'Only hooked properties may be declared abstract' $phpStrictPropertyLine
                    }
                    if ($isAbstractMethod -and $visibility -ceq 'private') {
                        Throw-PhpStrictCompileError 'Property hook cannot be both abstract and private' $phpStrictPropertyLine
                    }
                    if ($isReadOnly -and $null -ne $defaultExpr -and -not $hasHooks) {
                        Throw-PhpStrictCompileError ('Readonly property ' + (Format-PhpClassDisplayName $name) + '::$' + $propName + ' cannot have default value') $phpStrictPropertyLine 'ALL PHP: readonly property cannot have a default value'
                    }
                    $hookBacked = (-not $hasHooks -and $null -ne $defaultExpr)
                    if ($hasHooks) {
                        $hkRes = Read-PhpPropertyHooksBlock $name $propName $phpStrictPropertyLine $visibility $isStatic $isReadOnly $isAbstractMethod $false $isTrait
                        $getHook = $hkRes.GetHook
                        $setHook = $hkRes.SetHook
                        $hookBacked = $hkRes.HookBacked
                        if (-not $hookBacked -and -not [string]::IsNullOrEmpty($setVisibility)) {
                            if ($null -ne $getHook -and $null -eq $setHook) {
                                Throw-PhpStrictCompileError ('Read-only virtual property ' + (Format-PhpClassDisplayName $name) + '::$' + $propName + ' must not specify asymmetric visibility') $phpStrictPropertyLine
                            }
                            if ($null -ne $setHook -and $null -eq $getHook) {
                                Throw-PhpStrictCompileError ('Write-only virtual property ' + (Format-PhpClassDisplayName $name) + '::$' + $propName + ' must not specify asymmetric visibility') $phpStrictPropertyLine
                            }
                        }
                    }
                    Assert-PhpBuiltinAttributeTargets $memberAttrs 'property'
                    [void]$properties.Add([pscustomobject]@{
                        Name=$propName; Default=$defaultExpr; DefinitionLine=$phpStrictPropertyLine; CompilerPosition=$compilerPropertyPosition
                        Visibility=$visibility; SetVisibility=$setVisibility; Static=$isStatic; Owner=$name
                        TypeName=$propertyType; Readonly=$isReadOnly; Abstract=$isAbstractMethod; Final=$isFinalMethod
                        GetHook=$getHook; SetHook=$setHook; HookBacked=$hookBacked; HasHooks=$hasHooks; Attributes=$memberAttrs; Promoted=$false
                        ContinueGroup=$false; DocComment=$memberDoc
                    })
                    if (-not $hasHooks) {
                        while ((Peek-Token) -ceq ',') {
                            [void](Next-Token)
                            if ((Peek-Token) -cnotmatch '^\$[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                                $badGrpTok = Peek-Token
                                $badGrpLine = [long]$state.TokenLines[$state.Pos]
                                if ($phpNameRx.IsMatch($badGrpTok)) {
                                    Throw-PhpLiteralParseError ('syntax error, unexpected identifier "' + $badGrpTok + '", expecting variable') $badGrpLine
                                }
                                Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $badGrpTok + '", expecting variable') $badGrpLine
                            }
                            $compilerPropertyPosition=[long]$state.Pos
                            $phpStrictPropertyLine=[long]$state.TokenLines[$state.Pos]
                            $propName = (Next-Token).Substring(1)
                            $defaultExpr = $null
                            if ((Peek-Token) -ceq '=') {
                                [void](Next-Token)
                                $defaultExpr = Read-PhpConstExpr
                                Assert-PhpConstantExpression $defaultExpr $phpStrictPropertyLine $false
                            }
                            if ($isReadOnly -and $null -ne $defaultExpr) {
                                throw 'ALL PHP: readonly property cannot have a default value'
                            }
                            [void]$properties.Add([pscustomobject]@{
                                Name=$propName; Default=$defaultExpr; DefinitionLine=$phpStrictPropertyLine; CompilerPosition=$compilerPropertyPosition
                                Visibility=$visibility; SetVisibility=$setVisibility; Static=$isStatic; Owner=$name
                                TypeName=$propertyType; Readonly=$isReadOnly; Abstract=$false; Final=$isFinalMethod
                                GetHook=$null; SetHook=$null; HookBacked=($null -ne $defaultExpr); HasHooks=$false; Attributes=$memberAttrs; Promoted=$false
                                ContinueGroup=$true
                            })
                        }
                        Expect-Token ';'
                    }
                }
            }
            $classEndLine = if ($state.Pos -lt $state.TokenLines.Count) { [long]$state.TokenLines[$state.Pos] } else { [long]$state.Line }
            Expect-Token '}'
            return [pscustomobject]@{
                Methods=$methods.ToArray(); Properties=$properties.ToArray()
                Constants=$constants.ToArray(); Traits=$traits.ToArray()
                TraitUses=$traitUses.ToArray(); EndLine=$classEndLine
            }
            } finally {
                $state.ParseClassName = $oldParseClassName
                $state['ParseClassParent'] = $oldParseClassParent
                $state['ParseClassIsTrait'] = $oldParseClassIsTrait
                $state.ParseHookPropName = $oldParseHookProp
                $state.ParseHookKind = $oldParseHookKind
                $state['InClassBodyDepth'] = $oldClassBodyDepth
            }
        }
        function Read-Primary {
            $compilerDefinitionPosition=[long]$state.Pos
            $phpStrictDefinitionLine=[long]$state.TokenLines[$state.Pos]
            $token = Peek-Token
            if(Test-PhpNameIn $token @('include','include_once','require','require_once','eval')) {
                $construct=ConvertTo-PhpAsciiLower $token
                $sourceLine=[long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                if($construct-ceq'eval'){
                    Expect-Token '('
                    $evalArgPos=$state.Pos
                    $operand=Read-Expr 1
                    if ($evalArgPos -lt $state.Tokens.Count) {
                        $evalTok=$state.Tokens[$evalArgPos]
                        $evalTokLine=[long]$state.TokenLines[$evalArgPos]
                        if ($state.ContainsKey('DocStrings') -and $state.DocStrings.ContainsKey($evalTok)) {
                            $sourceLine = $evalTokLine + [long]1
                        } else {
                            $sourceLine = $evalTokLine
                        }
                    }
                    Expect-Token ')'
                }
                else{$operand=Read-Expr 1}
                return [pscustomobject]@{Kind='source_construct';Construct=$construct;Operand=$operand;Line=$sourceLine}
            }
            if(Test-PhpNameIn $token @('__FILE__','__DIR__','__LINE__')) {
                $line=[long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                if(Test-PhpNameEqual $token '__LINE__'){return [pscustomobject]@{Kind='literal';Value=$line}}
                $text=[string]$state.ScriptName
                if(Test-PhpNameEqual $token '__DIR__'){
                    $text=[IO.Path]::GetDirectoryName($text)
                    if([string]::IsNullOrEmpty($text)){$text=[Environment]::CurrentDirectory}
                }
                return [pscustomobject]@{Kind='literal';Value=[AllPhp.ByteValues.PhpBytes]::FromUtf8($text)}
            }
            if(Test-PhpNameIn $token @('__FUNCTION__','__CLASS__','__TRAIT__','__METHOD__','__PROPERTY__')) {
                [void](Next-Token)
                return [pscustomobject]@{Kind='magic_constant'; Name=($token.ToUpperInvariant())}
            }
            $fallbackName = $null
            if ($state.NamespaceFallbacks.ContainsKey($state.Pos)) {
                $fallbackName = $state.NamespaceFallbacks[$state.Pos]
            }
            $leadingSlash = ($state.ContainsKey('NamespaceLeadingSlash') -and $null -ne $state.NamespaceLeadingSlash -and $state.NamespaceLeadingSlash.Contains($state.Pos))
            if ($token -ceq '(') {
                [void](Next-Token)
                $prevParenArrayDepth = if ($state.ContainsKey('InArrayLiteralDepth')) { [int]$state['InArrayLiteralDepth'] } else { 0 }
                $state['InArrayLiteralDepth'] = 0
                try {
                    $expr = Read-Expr 1
                    Expect-Token ')'
                } finally {
                    $state['InArrayLiteralDepth'] = $prevParenArrayDepth
                }
                if ($null -ne $expr) {
                    $expr | Add-Member -NotePropertyName Parenthesized -NotePropertyValue $true -Force
                }
                return $expr
            }
            if ($token -ceq '[') {
                $arrStartLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                return (Read-Array ']' 'short' $arrStartLine)
            }
            if ($token -cmatch '^(?:[0-9]|\.[0-9])') {
                [void](Next-Token)
                return [pscustomobject]@{
                    Kind='literal'; Value=(ConvertFrom-PhpNumberLiteral $token)
                }
            }
            if ($state.DocStrings.ContainsKey($token)) {
                $doc=$state.DocStrings[$token]
                [void](Next-Token)
                if ($doc.Nowdoc) { return [pscustomobject]@{Kind='literal';Value=$doc.Body} }
                [void](Expand-PhpDoubleString $doc.Body $true $true $true $doc.BodyLine)
                return [pscustomobject]@{Kind='double_string';Raw=$doc.Body;IsBody=$true;Heredoc=$true;StringLine=$doc.BodyLine}
            }
            if ($token.StartsWith('"')) {
                $literalLine=[long]$state.TokenLines[$state.Pos]
                [void](Expand-PhpDoubleString $token $false $false $true $literalLine)
                [void](Next-Token)
                return [pscustomobject]@{ Kind='double_string'; Raw=$token;IsBody=$false;Heredoc=$false;StringLine=$literalLine }
            }
            if ($token.StartsWith('`')) {
                $literalLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                return [pscustomobject]@{ Kind='shell_exec'; Raw=$token; Line=$literalLine }
            }
            if ($token.StartsWith("'")) {
                [void](Next-Token)
                return [pscustomobject]@{
                    Kind='literal'; Value=(Decode-PhpString $token)
                }
            }
            if ($token -cmatch '^(\${2,})([A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*)$') {
                $dollarCount = $Matches[1].Length
                $innerNode = [pscustomobject]@{ Kind='variable'; Name=$Matches[2] }
                for ($di = 1; $di -lt $dollarCount; $di++) {
                    $innerNode = [pscustomobject]@{ Kind='dynamic_variable'; NameExpr=$innerNode }
                }
                [void](Next-Token)
                return $innerNode
            }
            if ($token -ceq '$') {
                [void](Next-Token)
                $nextAfterDollar = Peek-Token
                if ($isCli -and ($nextAfterDollar.StartsWith('"') -or $nextAfterDollar.StartsWith("'"))) {
                    $qStrKind = if ($nextAfterDollar.StartsWith('"')) { 'double-quoted string ' + $nextAfterDollar } else { 'single-quoted string ' + $nextAfterDollar }
                    Throw-PhpLiteralParseError ('syntax error, unexpected ' + $qStrKind + ', expecting variable or "{" or "$"') ([long]$state.TokenLines[$state.Pos])
                }
                if ((Peek-Token) -ceq '{') {
                    [void](Next-Token)
                    $nameExpression=Read-Expr 1
                    Expect-Token '}'
                } else {
                    $nameExpression=Read-Primary
                }
                return [pscustomobject]@{
                    Kind='dynamic_variable'; NameExpr=$nameExpression
                }
            }
            if ($token -cmatch '^\$[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                [void](Next-Token)
                return [pscustomobject]@{ Kind='variable'; Name=$token.Substring(1) }
            }
            if ((Test-PhpNameEqual $token 'match')) {
                [void](Next-Token)
                Expect-Token '('
                $subject = Read-Expr 1
                Expect-Token ')'
                Expect-Token '{'
                $arms = [System.Collections.Generic.List[object]]::new()
                $seenDefault = $false
                while ((Peek-Token) -cne '}') {
                    $patterns = [System.Collections.Generic.List[object]]::new()
                    $isDefault = $false
                    if ((Peek-Token) -eq 'default') {
                        $defaultLine = [long]$state.TokenLines[$state.Pos]
                        [void](Next-Token)
                        if ($seenDefault) {
                            Throw-PhpStrictCompileError 'Match expressions may only contain one default arm' $defaultLine 'ALL PHP: Match expressions may only contain one default arm'
                        }
                        $seenDefault = $true
                        $isDefault = $true
                        if ((Peek-Token) -ceq ',') { [void](Next-Token) }
                    } else {
                        [void]$patterns.Add((Read-Expr 1))
                        while ((Peek-Token) -ceq ',') {
                            [void](Next-Token)
                            if ((Peek-Token) -ceq '=>') { break }
                            [void]$patterns.Add((Read-Expr 1))
                        }
                    }
                    Expect-Token '=>'
                    $valueExpr = Read-Expr 1
                    [void]$arms.Add([pscustomobject]@{
                        IsDefault=$isDefault; Patterns=$patterns.ToArray(); Value=$valueExpr
                    })
                    if ((Peek-Token) -cne ',') { break }
                    [void](Next-Token)
                    if ((Peek-Token) -ceq '}') { break }
                }
                Expect-Token '}'
                return [pscustomobject]@{
                    Kind='match'; Subject=$subject; Arms=$arms.ToArray()
                }
            }
            $primaryAttrs = @()
            if ($token -ceq '#[') {
                $primaryAttrs = Read-PhpAttributes
                $token = Peek-Token
            }
            if ((Test-PhpNameEqual $token 'yield')) {
                $yieldLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                $nextTok = Peek-Token
                if (Test-PhpNameEqual $nextTok 'from') {
                    [void](Next-Token)
                    return [pscustomobject]@{ Kind='yield_from'; Expr=(Read-Expr 4); Line=$phpStrictDefinitionLine }
                }
                $nextTokLow = ConvertTo-PhpAsciiLower $nextTok
                if ($nextTok -in @(';', ')', ',', ']', '}', '(EOF)', '*', '/', '%', '.', '==', '===', '!=', '<>', '!==', '<', '<=', '>', '>=', '<=>', '&&', '||', '|', '^', '<<', '>>', '??', '?', ':', '|>', '=', '+=', '-=', '.=', '??=', '*=', '/=', '%=', '**=', '&=', '|=', '^=', '<<=', '>>=', '**') -or
                    $nextTokLow -in @('and', 'or', 'xor', 'instanceof')) {
                    return [pscustomobject]@{ Kind='yield'; Key=$null; Value=$null; Line=$phpStrictDefinitionLine }
                }
                $firstExpr = Read-Expr 4
                if ((Peek-Token) -ceq '=>') {
                    [void](Next-Token)
                    $secondExpr = Read-Expr 4
                    if ($state.ContainsKey('ParseReturnByRef') -and [bool]$state['ParseReturnByRef'] -and (Test-PhpContainsNullsafeChain $secondExpr)) {
                        Throw-PhpStrictCompileError 'Cannot take reference of a nullsafe chain' $yieldLine
                    }
                    return [pscustomobject]@{ Kind='yield'; Key=$firstExpr; Value=$secondExpr; Line=$phpStrictDefinitionLine }
                }
                if ($state.ContainsKey('ParseReturnByRef') -and [bool]$state['ParseReturnByRef'] -and (Test-PhpContainsNullsafeChain $firstExpr)) {
                    Throw-PhpStrictCompileError 'Cannot take reference of a nullsafe chain' $yieldLine
                }
                return [pscustomobject]@{ Kind='yield'; Key=$null; Value=$firstExpr; Line=$phpStrictDefinitionLine }
            }
            $closureStatic = $false
            if ((Test-PhpNameEqual $token 'static') -and $state.Pos + 1 -lt $state.Tokens.Count -and
                (Test-PhpNameIn $state.Tokens[$state.Pos + 1] @('function','fn'))) {
                [void](Next-Token)
                $closureStatic = $true
                $token = Peek-Token
            }
            if ((Test-PhpNameEqual $token 'function') -or (Test-PhpNameEqual $token 'fn')) {
                $arrow=((Test-PhpNameEqual $token 'fn'))
                [void](Next-Token)
                $returnByRef=$false
                if ((Peek-Token) -ceq '&') {
                    [void](Next-Token)
                    $returnByRef=$true
                }
                $params=Read-Parameters
                foreach ($cp in $params) {
                    if ($cp.Promoted) {
                        Throw-PhpStrictCompileError 'Cannot declare promoted property outside a constructor' ([long]$cp.DefinitionLine) 'ALL PHP: Only constructor parameters may be promoted'
                    }
                }
                $returnType=''
                $compilerReturnTypePosition=$null
                $captures=[System.Collections.Generic.List[object]]::new()
                $body=$null
                $expr=$null
                $oldClParseHookProp = $state.ParseHookPropName
                $oldClParseHookKind = $state.ParseHookKind
                $oldClParseReturnByRef = ($state.ContainsKey('ParseReturnByRef') -and [bool]$state['ParseReturnByRef'])
                $oldClParseConstDepth = if ($state.ContainsKey('InConstExprParseDepth')) { [int]$state['InConstExprParseDepth'] } else { 0 }
                $oldClLoopDepth = if ($state.ContainsKey('ParserLoopDepth')) { [int]$state['ParserLoopDepth'] } else { 0 }
                $oldClClosureDepth = if ($state.ContainsKey('ParserClosureDepth')) { [int]$state['ParserClosureDepth'] } else { 0 }
                $state.ParseHookPropName = ''
                $state.ParseHookKind = ''
                $state['ParseReturnByRef'] = [bool]$returnByRef
                $state['InConstExprParseDepth'] = 0
                $state['ParserLoopDepth'] = 0
                $state['ParserClosureDepth'] = $oldClClosureDepth + 1
                try {
                if ($arrow) {
                    if ((Peek-Token) -ceq ':') {
                        [void](Next-Token)
                        $compilerReturnTypePosition=[long]$state.Pos
                        $returnType=Read-PhpTypeAnnotation '"=>"'
                    }
                    Expect-Token '=>'
                    $expr=Read-Expr 1
                    if ($returnByRef -and (Test-PhpContainsNullsafeChain $expr)) {
                        Throw-PhpStrictCompileError 'Cannot take reference of a nullsafe chain' $phpStrictDefinitionLine
                    }
                } else {
                    if ((Peek-Token) -eq 'use') {
                        [void](Next-Token)
                        Expect-Token '('
                        while ((Peek-Token) -cne ')') {
                            $byRef=$false
                            if ((Peek-Token) -ceq '&') {
                                [void](Next-Token)
                                $byRef=$true
                            }
                            $capVarLine = [long]$state.TokenLines[$state.Pos]
                            $name=Next-Token
                            if ($name -cnotmatch '^\$[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                                throw 'ALL PHP: Invalid closure capture variable'
                            }
                            if ($name -ceq '$this') {
                                Throw-PhpStrictCompileError 'Cannot use $this as lexical variable' $capVarLine 'ALL PHP: Cannot use $this as lexical variable'
                            }
                            if ($name -cin @('$GLOBALS','$_SERVER','$_GET','$_POST','$_FILES','$_COOKIE','$_SESSION','$_REQUEST','$_ENV')) {
                                Throw-PhpStrictCompileError 'Cannot use auto-global as lexical variable' $capVarLine 'ALL PHP: Cannot use auto-global as lexical variable'
                            }
                            $capShortName = $name.Substring(1)
                            foreach ($pCheck in $params) {
                                if ($pCheck.Name -ceq $capShortName -and -not ($state.ContainsKey('InAssertArgDepth') -and [int]$state.InAssertArgDepth -gt 0)) {
                                    Throw-PhpStrictCompileError ('Cannot use lexical variable ' + $name + ' as a parameter name') $capVarLine 'ALL PHP: Cannot use lexical variable as parameter name'
                                }
                            }
                            foreach ($cCheck in $captures) {
                                if ($cCheck.Name -ceq $capShortName) {
                                    Throw-PhpStrictCompileError ('Cannot use variable ' + $name + ' twice') $capVarLine 'ALL PHP: Cannot use variable twice'
                                }
                            }
                            [void]$captures.Add([pscustomobject]@{
                                Name=$capShortName; ByRef=$byRef
                            })
                            if ((Peek-Token) -cne ',') { break }
                            [void](Next-Token)
                        }
                        Expect-Token ')'
                    }
                    if ((Peek-Token) -ceq ':') {
                        [void](Next-Token)
                        $compilerReturnTypePosition=[long]$state.Pos
                        $returnType=Read-PhpTypeAnnotation '"{"'
                    }
                    if ((Peek-Token) -cne '{') { throw 'ALL PHP: Closure body must be a block' }
                    $body=Read-Statement
                }
                } finally {
                    $state.ParseHookPropName = $oldClParseHookProp
                    $state.ParseHookKind = $oldClParseHookKind
                    $state['ParseReturnByRef'] = $oldClParseReturnByRef
                    $state['InConstExprParseDepth'] = $oldClParseConstDepth
                    $state['ParserLoopDepth'] = $oldClLoopDepth
                    $state['ParserClosureDepth'] = $oldClClosureDepth
                }
                Assert-PhpBuiltinAttributeTargets $primaryAttrs 'function'
                $isClosGen = if ($arrow) { Test-PhpContainsYield $expr } else { Test-PhpContainsYield $body }
                $closureAst = [pscustomobject]@{
                    Kind='closure'; Params=@($params); Body=$body; Expr=$expr
                    Captures=$captures.ToArray(); Arrow=$arrow
                    ReturnByRef=$returnByRef; ReturnType=$returnType; DefinitionLine=$phpStrictDefinitionLine; SourcePath=[string]$state.ScriptName
                    CompilerPosition=$compilerDefinitionPosition; CompilerEndPosition=([long]$state.Pos-1); ReturnTypePosition=$compilerReturnTypePosition
                    Name='(closure)'; Attributes=$primaryAttrs; Static=$closureStatic; IsGenerator=$isClosGen
                    InAssertArg=($state.ContainsKey('InAssertArgDepth') -and [long]$state['InAssertArgDepth'] -gt 0)
                }
                Assert-PhpNoDiscardCallable $closureAst $primaryAttrs ''
                return $closureAst
            }
            if ((Test-PhpNameEqual $token 'throw')) {
                [void](Next-Token)
                return [pscustomobject]@{ Kind='throw'; Arg=(Read-Expr 1) }
            }
            if ((Test-PhpNameEqual $token 'new')) {
                [void](Next-Token)
                $anonAttrs = @()
                if ((Peek-Token) -ceq '#[') { $anonAttrs = Read-PhpAttributes }
                $anonReadonly = $false
                while (Test-PhpNameIn (Peek-Token) @('readonly','abstract','final')) {
                    $anonModLine = [long]$state.TokenLines[$state.Pos]
                    $anonMod = (Next-Token).ToLowerInvariant()
                    if ($anonMod -ceq 'abstract') {
                        Throw-PhpStrictCompileError 'Cannot use the abstract modifier on an anonymous class' $anonModLine
                    } elseif ($anonMod -ceq 'final') {
                        Throw-PhpStrictCompileError 'Cannot use the final modifier on an anonymous class' $anonModLine
                    } elseif ($anonMod -ceq 'readonly') {
                        if ($anonReadonly) {
                            Throw-PhpStrictCompileError 'Multiple readonly modifiers are not allowed' $anonModLine
                        }
                        $anonReadonly = $true
                    }
                }
                if ((Test-PhpNameEqual (Peek-Token) 'class')) {
                    [void](Next-Token)
                    $callArgs = @()
                    if ((Peek-Token) -ceq '(') {
                        if (Take-PhpFirstClassCallableArgs) {
                            Throw-PhpStrictCompileError 'Cannot create Closure for new expression' $phpStrictDefinitionLine 'ALL PHP: Cannot create Closure for new expression'
                        }
                        $callArgs = Read-Arguments
                    }
                    $parent = $null
                    if ((Peek-Token) -eq 'extends') {
                        [void](Next-Token)
                        $parent = Next-Token
                        if ($parent -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                            throw 'ALL PHP: Expected parent class name'
                        }
                    }
                    $interfaces = [System.Collections.Generic.List[string]]::new()
                    if ((Peek-Token) -eq 'implements') {
                        [void](Next-Token)
                        while ($true) {
                            $iface = Next-Token
                            if ($iface -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                                throw 'ALL PHP: Expected implemented interface name'
                            }
                            [void]$interfaces.Add($iface)
                            if ((Peek-Token) -cne ',') { break }
                            [void](Next-Token)
                        }
                    }
                    $state.AnonymousClassSeq++
                    $anonPrefix = if ($null -ne $parent) {
                        $parent.TrimStart('\')
                    } elseif ($interfaces.Count -gt 0) {
                        $interfaces[0].TrimStart('\')
                    } else {
                        'class'
                    }
                    $anonBase = $anonPrefix + '@anonymous'
                    $anonName = if ($isCli -or $anonPrefix -cne 'class') {
                        $anonBase + [string][char]0 + [string]$state.ScriptName + ':' + [string]$phpStrictDefinitionLine + '$' + $state.AnonymousClassSeq.ToString('x')
                    } elseif ($state.AnonymousClassSeq -eq 1) {
                        'class@anonymous'
                    } else {
                        'class@anonymous' + [string]$state.AnonymousClassSeq
                    }
                    $body = Read-PhpClassBody $anonName $false $false $anonReadonly $(if ($null -ne $parent) { [string]$parent } else { '' })
                    $anonSubKind = if ($anonReadonly) { 'readonly class' } else { 'class' }
                    Assert-PhpBuiltinAttributeTargets $anonAttrs 'class' $anonSubKind $anonName
                    $anonDef = [pscustomobject]@{
                        Kind='classdef'; Name=$anonName; Parent=$parent
                        Methods=$body.Methods; Properties=$body.Properties
                        Constants=$body.Constants; Interfaces=$interfaces.ToArray()
                        Abstract=$false; Final=$false; Readonly=$anonReadonly; Traits=$body.Traits
                        TraitUses=$body.TraitUses; Attributes=$anonAttrs; Anonymous=$true; Line=$phpStrictDefinitionLine; EndLine=$body.EndLine
                    }
                    return [pscustomobject]@{ Kind='new'; Name=''; Args=@($callArgs); AnonymousClass=$anonDef; AllowPostfix=$true }
                }
                if ($anonAttrs.Count -gt 0 -or $anonReadonly) {
                    throw 'ALL PHP: Attributes or readonly in new require anonymous class'
                }
                $nextTok = Peek-Token
                $classExpr = $null
                if ($nextTok -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                    $ctorCallLine = [long]$state.TokenLines[$state.Pos]
                    $newTokPos = $state.Pos
                    $newSourceName = if ($state.ContainsKey('NamespaceSourceNames') -and $null -ne $state['NamespaceSourceNames'] -and $state['NamespaceSourceNames'].ContainsKey($newTokPos)) { [string]$state['NamespaceSourceNames'][$newTokPos] } else { $null }
                    $className = Next-Token
                    if ((Peek-Token) -ceq '::') {
                        if ($isCli -and $className -ieq 'namespace') {
                            Throw-PhpLiteralParseError 'syntax error, unexpected token "namespace", expecting ":"' ([long]$state.TokenLines[$newTokPos])
                        }
                        $afterCol = if (($state.Pos + 1) -lt $state.Tokens.Count) { $state.Tokens[$state.Pos + 1] } else { '' }
                        if ($afterCol.StartsWith('$')) {
                            $classExpr = [pscustomobject]@{ Kind='class_name'; Name=$className; SourceName=$newSourceName }
                        } elseif ($isCli -and $phpNameRx.IsMatch($afterCol)) {
                            Throw-PhpLiteralParseError ('syntax error, unexpected identifier "' + $afterCol + '", expecting variable or "$"') ([long]$state.TokenLines[$state.Pos + 1])
                        } elseif ($isCli) {
                            Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $afterCol + '", expecting variable or "$"') ([long]$state.TokenLines[$state.Pos + 1])
                        } else {
                            throw 'ALL PHP: Expected variable after :: in new expression'
                        }
                    } elseif ((Peek-Token) -ceq '(') {
                        if (Take-PhpFirstClassCallableArgs) {
                            Throw-PhpStrictCompileError 'Cannot create Closure for new expression' $phpStrictDefinitionLine 'ALL PHP: Cannot create Closure for new expression'
                        }
                        $callArgs = Read-Arguments
                        return [pscustomobject]@{ Kind='new'; Name=$className; SourceName=$newSourceName; Args=@($callArgs); AllowPostfix=$true; CtorLine=$ctorCallLine }
                    } else {
                        return [pscustomobject]@{ Kind='new'; Name=$className; SourceName=$newSourceName; Args=@(); AllowPostfix=$false; CtorLine=$ctorCallLine }
                    }
                } elseif ((Peek-Token) -ceq '(') {
                    [void](Next-Token)
                    $classExpr = Read-Expr 1
                    Expect-Token ')'
                } else {
                    $classExpr = Read-Primary
                }
                while ($null -ne $classExpr -and $classExpr.Kind -in @('class_name','variable','dynamic_variable','property','static_property','index','call','method','static_method','invoke') -and (Peek-Token) -in @('[','->','?->','::')) {
                    $classExpr = Read-PhpMemberChainStep $classExpr (Peek-Token) $false
                }
                $callArgs = @()
                $hasCtorParens = $false
                $ctorCallLine = $null
                if ((Peek-Token) -ceq '(') {
                    $hasCtorParens = $true
                    if (Take-PhpFirstClassCallableArgs) {
                        Throw-PhpStrictCompileError 'Cannot create Closure for new expression' $phpStrictDefinitionLine 'ALL PHP: Cannot create Closure for new expression'
                    }
                    $ctorCallLine = [long]$state.TokenLines[$state.Pos]
                    $callArgs = Read-Arguments
                }
                return [pscustomobject]@{ Kind='new'; Name=''; ClassExpr=$classExpr; Args=@($callArgs); AllowPostfix=$hasCtorParens; CtorLine=$ctorCallLine }
            }
            if ((Test-PhpNameEqual $token 'array')) {
                $arrStartLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                Expect-Token '('
                return (Read-Array ')' 'array' $arrStartLine)
            }
            if ((Test-PhpNameEqual $token 'list')) {
                $listStartLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                Expect-Token '('
                return (Read-Array ')' 'list' $listStartLine)
            }
            if ($isCli -and (Test-PhpNameIn $token @('exit','die')) -and
                $state.Tokens[$state.Pos + 1] -cne '(') {
                [void](Next-Token)
                return [pscustomobject]@{ Kind='cli_exit'; Args=@() }
            }
            switch ($token) {
                'true'  { [void](Next-Token); return [pscustomobject]@{ Kind='literal'; Value=$true } }
                'false' { [void](Next-Token); return [pscustomobject]@{ Kind='literal'; Value=$false } }
                'null'  { [void](Next-Token); return [pscustomobject]@{ Kind='literal'; Value=$null } }
            }
            if ($token -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                $callKeywordLine = [long]$state.TokenLines[$state.Pos]
                $identTokPos = $state.Pos
                $identSourceName = if ($state.ContainsKey('NamespaceSourceNames') -and $null -ne $state['NamespaceSourceNames'] -and $state['NamespaceSourceNames'].ContainsKey($identTokPos)) { [string]$state['NamespaceSourceNames'][$identTokPos] } else { $null }
                [void](Next-Token)
                if ($isCli -and -not $token.Contains('\')) {
                    $kwLow = ConvertTo-PhpAsciiLower $token
                    if ($kwLow -in @('abstract','as','break','case','catch','class','const','continue','declare','default','do','echo','else','elseif','enddeclare','endfor','endforeach','endif','endswitch','endwhile','extends','final','finally','for','foreach','global','goto','if','implements','insteadof','interface','namespace','private','protected','public','return','switch','trait','try','use','var','while')) {
                        $expSuffix = if ($state.ContainsKey('InArrayLiteralDepth') -and [int]$state['InArrayLiteralDepth'] -gt 0) { ', expecting "]"' } else { '' }
                        Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $kwLow + '"' + $expSuffix) $callKeywordLine
                    }
                }
                if ((Test-PhpNameEqual $token 'clone') -and (Peek-Token) -ceq '(') {
                    if (Take-PhpFirstClassCallableArgs) {
                        return [pscustomobject]@{
                            Kind='first_class_function'; Name='clone'; Fallback=$null; ResolvedName='clone'; SourceName=$identSourceName
                        }
                    }
                    $cloneCallArgs = Read-Arguments
                    return [pscustomobject]@{ Kind='call'; Name='clone'; Args=@($cloneCallArgs); Fallback=$null; ResolvedName='clone'; Line=$callKeywordLine; SourceName=$identSourceName }
                }
                if ((Test-PhpNameEqual $token 'stdClass')) {
                    return [pscustomobject]@{ Kind='class_name'; Name=$token; SourceName=$identSourceName; Line=$callKeywordLine }
                }
                if ((Peek-Token) -ceq '(') {
                    if (Take-PhpFirstClassCallableArgs) {
                        return [pscustomobject]@{
                            Kind='first_class_function'; Name=$token; Fallback=$fallbackName; ResolvedName=$null; LeadingSlash=$leadingSlash; SourceName=$identSourceName
                        }
                    }
                    $isAssertAstCall = (Test-PhpNameEqual $token 'assert')
                    if ($isAssertAstCall) { $state.InAssertArgDepth = [int]$state.InAssertArgDepth + 1 }
                    try {
                        $callArgs = Read-Arguments
                    } finally {
                        if ($isAssertAstCall -and [int]$state.InAssertArgDepth -gt 0) { $state.InAssertArgDepth = [int]$state.InAssertArgDepth - 1 }
                    }
                    # Only the engine-owned prelude can create this opcode. A
                    # user function with this spelling remains an ordinary call.
                    if ($state.ParsingInternalPrelude -and $token -ceq '__all_throwable_string') {
                        if ($callArgs.Count -ne 1) { throw 'ALL PHP: Invalid internal Throwable formatting call' }
                        return [pscustomobject]@{ Kind='internal_throwable_string'; Object=$callArgs[0] }
                    }
                    if ($state.ParsingInternalPrelude -and $token -ceq '__all_internal_dispatch') {
                        return [pscustomobject]@{ Kind='internal_dispatch'; Args=@($callArgs) }
                    }
                    if (Test-PhpNameEqual $token 'unset') {
                        foreach ($uArg in @($callArgs)) {
                            if ($isCli -and $null -ne $uArg -and $uArg.PSObject.Properties['Kind'] -and $uArg.Kind -ceq 'new') {
                                Throw-PhpLiteralParseError 'syntax error, unexpected token ")", expecting "->" or "?->" or "["' $callKeywordLine
                            }
                            if ($null -ne $uArg -and $uArg.PSObject.Properties['Kind'] -and $uArg.Kind -ceq 'variable' -and $uArg.Name -ceq 'this') {
                                Throw-PhpStrictCompileError 'Cannot unset $this' $callKeywordLine 'ALL PHP: Cannot unset $this'
                            }
                            if ($null -ne $uArg -and $uArg.PSObject.Properties['Kind'] -and $uArg.Kind -in @('call','invoke')) {
                                Throw-PhpStrictCompileError "Can't use function return value in write context" $callKeywordLine
                            }
                            if ($null -ne $uArg -and $uArg.PSObject.Properties['Kind'] -and $uArg.Kind -in @('method','static_method','parent_hook_call')) {
                                Throw-PhpStrictCompileError "Can't use method return value in write context" $callKeywordLine
                            }
                            if (Test-PhpContainsNullsafeChain $uArg) {
                                Throw-PhpStrictCompileError "Can't use nullsafe operator in write context" $callKeywordLine 'ALL PHP: Cannot use nullsafe access as assignment target'
                            }
                            if (Test-PhpIsTemporaryWriteChain $uArg) {
                                Throw-PhpStrictCompileError 'Cannot use temporary expression in write context' $callKeywordLine
                            }
                            $chkUnsetIdx = $uArg
                            while ($null -ne $chkUnsetIdx -and $chkUnsetIdx.PSObject.Properties['Kind'] -and $chkUnsetIdx.Kind -ceq 'index') {
                                if ($null -eq $chkUnsetIdx.Key) {
                                    Throw-PhpStrictCompileError 'Cannot use [] for unsetting' $callKeywordLine 'ALL PHP: unset requires array key'
                                }
                                $chkUnsetIdx = $chkUnsetIdx.Base
                            }
                        }
                    }
                    if (Test-PhpNameEqual $token 'isset') {
                        foreach ($iArg in @($callArgs)) {
                            if ($null -eq $iArg -or -not $iArg.PSObject.Properties['Kind'] -or
                                $iArg.Kind -cnotin @('variable','dynamic_variable','index','property','static_property')) {
                                Throw-PhpStrictCompileError 'Cannot use isset() on the result of an expression (you can use "null !== expression" instead)' $callKeywordLine 'ALL PHP: Cannot use isset() on expression'
                            }
                        }
                    }
                    return [pscustomobject]@{ Kind='call'; Name=$token; Args=@($callArgs); Fallback=$fallbackName; ResolvedName=$null; LeadingSlash=$leadingSlash; Line=$phpStrictDefinitionLine; SourceName=$identSourceName }
                }
                if ((Test-PhpNameEqual $token 'empty') -and -not $leadingSlash -and ($token.IndexOf('\') -lt 0) -and ((Peek-Token) -ceq '(EOF)')) {
                    Throw-PhpLiteralParseError 'syntax error, unexpected end of file, expecting "("' $callKeywordLine
                }
                return [pscustomobject]@{ Kind='class_name'; Name=$token; Fallback=$fallbackName; ResolvedName=$null; LeadingSlash=$leadingSlash; SourceName=$identSourceName; Line=$callKeywordLine }
            }
            if ($isCli -and $token -ceq '&') {
                Throw-PhpLiteralParseError 'syntax error, unexpected token "&"' ([long]$state.TokenLines[$state.Pos])
            }
            throw "ALL PHP: Unsupported expression starting with '$token'"
        }
        function Test-PhpIsTemporaryWriteChain($expr) {
            if ($null -eq $expr -or -not ($expr -is [pscustomobject]) -or -not $expr.PSObject.Properties['Kind']) { return $false }
            if ($expr.Kind -notin @('index','property')) { return $false }
            $cur = $expr
            while ($null -ne $cur -and $cur.PSObject.Properties['Kind'] -and $cur.Kind -in @('index','property')) {
                $cur = $cur.Base
            }
            if ($null -ne $cur -and $cur.PSObject.Properties['Kind'] -and (
                $cur.Kind -in @('array','double_string','class_const','class_name') -or
                ($cur.Kind -ceq 'literal' -and -not ($cur.PSObject.Properties['IsTemporary'] -and [bool]$cur.IsTemporary)))) {
                return $true
            }
            return $false
        }
        function Get-PhpCompileTimeConstantExprScalarType($expr) {
            if ($null -eq $expr -or -not $expr.PSObject.Properties['Kind']) { return $null }
            switch ($expr.Kind) {
                'literal' {
                    $v = $expr.Value
                    if ($null -eq $v) { return 'null' }
                    if ($v -is [bool]) { return 'bool' }
                    if ($v -is [long]) { return 'int' }
                    if ($v -is [double]) { return 'float' }
                    if (Is-PhpStringValue $v) { return 'string' }
                    return $null
                }
                'double_string' { return 'string' }
                'array' {
                    foreach ($ent in @($expr.Entries)) {
                        if ($null -ne $ent.Key -and $null -eq (Get-PhpCompileTimeConstantExprScalarType $ent.Key)) { return $null }
                        if ($null -ne $ent.Value -and $null -eq (Get-PhpCompileTimeConstantExprScalarType $ent.Value)) { return $null }
                    }
                    return 'array'
                }
                'cast' {
                    if ($null -eq (Get-PhpCompileTimeConstantExprScalarType $expr.Arg)) { return $null }
                    switch ($expr.Type) {
                        { $_ -in @('int','integer') } { return 'int' }
                        { $_ -in @('float','double') } { return 'float' }
                        { $_ -in @('bool','boolean') } { return 'bool' }
                        { $_ -in @('string','binary') } { return 'string' }
                        'array' { return 'array' }
                        default { return $null }
                    }
                }
                'unary' {
                    $at = Get-PhpCompileTimeConstantExprScalarType $expr.Arg
                    if ($null -eq $at) { return $null }
                    if ($expr.Op -ceq '!') { return 'bool' }
                    if ($expr.Op -in @('+','-')) { if ($at -ceq 'float') { return 'float' }; return 'int' }
                    if ($expr.Op -ceq '~') { if ($at -ceq 'string') { return 'string' }; return 'int' }
                    return $null
                }
                'binary' {
                    $lt = Get-PhpCompileTimeConstantExprScalarType $expr.Left
                    $rt = Get-PhpCompileTimeConstantExprScalarType $expr.Right
                    if ($null -eq $lt -or $null -eq $rt) { return $null }
                    if ($expr.Op -ceq '.') { return 'string' }
                    if ($expr.Op -in @('==','===','!=','!==','<>','<','<=','>','>=','&&','||','and','or','xor')) { return 'bool' }
                    if ($expr.Op -ceq '<=>') { return 'int' }
                    if ($expr.Op -in @('&','|','^','<<','>>','%')) { return 'int' }
                    if ($expr.Op -in @('+','-','*','**')) {
                        if ($lt -ceq 'array' -and $rt -ceq 'array' -and $expr.Op -ceq '+') { return 'array' }
                        if ($lt -ceq 'float' -or $rt -ceq 'float') { return 'float' }
                        return 'int'
                    }
                    if ($expr.Op -ceq '/') { return 'float' }
                    return $null
                }
                default { return $null }
            }
        }
        function Read-PhpMemberChainStep($expr, [string]$token, [bool]$allowCalls) {
            if ($token -ceq '[') {
                $idxLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                $key = $null
                if ((Peek-Token) -cne ']') { $key = Read-Expr 1 }
                Expect-Token ']'
                return [pscustomobject]@{ Kind='index'; Base=$expr; Key=$key; Line=$idxLine }
            }
            if ($token -ceq '::') {
                if ($expr.Kind -notin @('class_name','variable','dynamic_variable','property','static_property','class_const','index','call','method','static_method','invoke','new','double_string','literal','binary','unary','cast','ternary','match','array','closure')) {
                    throw 'ALL PHP: Invalid static class reference'
                }
                [void](Next-Token)
                $member = Peek-Token
                $memberLine = [long]$state.TokenLines[$state.Pos]
                if ($isCli -and -not $state.ParsingInternalPrelude -and -not ($state.ContainsKey('InConstExprParseDepth') -and [int]$state['InConstExprParseDepth'] -gt 0)) {
                    if (($expr.Kind -ceq 'literal' -and -not (Is-PhpStringValue $expr.Value)) -or
                        ($expr.Kind -ceq 'unary' -and $expr.Op -in @('+','-') -and $expr.Arg.Kind -ceq 'literal' -and -not (Is-PhpStringValue $expr.Arg.Value)) -or
                        $expr.Kind -ceq 'array') {
                        Throw-PhpStrictCompileError 'Illegal class name' $memberLine
                    }
                    if ($expr.Kind -ceq 'class_name' -and $expr.Name -cin @('self','parent') -and
                        ($state.ContainsKey('ParserFreeFunctionDepth') -and [int]$state['ParserFreeFunctionDepth'] -gt 0) -and
                        (-not $state.ContainsKey('ParserClosureDepth') -or [int]$state['ParserClosureDepth'] -le 0) -and
                        (-not $state.ContainsKey('InAssertArgDepth') -or [int]$state['InAssertArgDepth'] -le 0)) {
                        Throw-PhpStrictCompileError ('Cannot use "' + $expr.Name.ToLowerInvariant() + '" when no class scope is active') $memberLine
                    }
                }
                if ($member -ceq '{') {
                    [void](Next-Token)
                    $mExpr = Read-Expr 1
                    Expect-Token '}'
                    if ($allowCalls -and (Peek-Token) -ceq '(') {
                        if ($isCli -and -not $state.ParsingInternalPrelude -and $null -ne $mExpr -and $mExpr.Kind -ceq 'literal' -and -not (Is-PhpStringValue $mExpr.Value)) {
                            Throw-PhpStrictCompileError 'Method name must be a string' $memberLine
                        }
                        if (Take-PhpFirstClassCallableArgs) {
                            return [pscustomobject]@{ Kind='first_class_static'; Base=$expr; Name=''; NameExpr=$mExpr }
                        }
                        $callArgs = Read-Arguments
                        return [pscustomobject]@{ Kind='static_method'; Base=$expr; Name=''; NameExpr=$mExpr; Args=@($callArgs); Line=$memberLine }
                    }
                    return [pscustomobject]@{ Kind='class_const'; Base=$expr; Name=''; NameExpr=$mExpr; Line=$memberLine }
                }
                if ($member -ceq '$' -and ($state.Pos + 1) -lt $state.Tokens.Count -and $state.Tokens[$state.Pos + 1] -ceq '{') {
                    $mExpr = Read-Primary
                    if ($allowCalls -and (Peek-Token) -ceq '(') {
                        if (Take-PhpFirstClassCallableArgs) {
                            return [pscustomobject]@{ Kind='first_class_static'; Base=$expr; Name=''; NameExpr=$mExpr }
                        }
                        $callArgs = Read-Arguments
                        return [pscustomobject]@{ Kind='static_method'; Base=$expr; Name=''; NameExpr=$mExpr; Args=@($callArgs); Line=$memberLine }
                    }
                    return [pscustomobject]@{ Kind='static_property'; Base=$expr; Name=''; NameExpr=$mExpr.NameExpr }
                }
                if ($member -cmatch '^\${2,}[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                    [void](Next-Token)
                    $dCnt = 0
                    while ($dCnt -lt $member.Length -and $member[$dCnt] -ceq '$') { $dCnt++ }
                    $mExpr = [pscustomobject]@{ Kind='variable'; Name=$member.Substring($dCnt) }
                    for ($di = 2; $di -lt $dCnt; $di++) {
                        $mExpr = [pscustomobject]@{ Kind='dynamic_variable'; NameExpr=$mExpr }
                    }
                    if ($allowCalls -and (Peek-Token) -ceq '(') {
                        if (Take-PhpFirstClassCallableArgs) {
                            return [pscustomobject]@{ Kind='first_class_static'; Base=$expr; Name=''; NameExpr=$mExpr }
                        }
                        $callArgs = Read-Arguments
                        return [pscustomobject]@{ Kind='static_method'; Base=$expr; Name=''; NameExpr=$mExpr; Args=@($callArgs); Line=$memberLine }
                    }
                    return [pscustomobject]@{ Kind='static_property'; Base=$expr; Name=''; NameExpr=$mExpr }
                }
                if ($member -cmatch '^\$[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                    [void](Next-Token)
                    $vName = $member.Substring(1)
                    if ($allowCalls -and (Peek-Token) -ceq '(') {
                        $mExpr = [pscustomobject]@{ Kind='variable'; Name=$vName }
                        if (Take-PhpFirstClassCallableArgs) {
                            return [pscustomobject]@{ Kind='first_class_static'; Base=$expr; Name=''; NameExpr=$mExpr }
                        }
                        $callArgs = Read-Arguments
                        return [pscustomobject]@{ Kind='static_method'; Base=$expr; Name=''; NameExpr=$mExpr; Args=@($callArgs); Line=$memberLine }
                    }
                    return [pscustomobject]@{ Kind='static_property'; Base=$expr; Name=$vName }
                }
                if ($member -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                    [void](Next-Token)
                    if ($allowCalls -and
                        $expr.Kind -ceq 'static_property' -and
                        $expr.Base.Kind -ceq 'class_name' -and
                        $expr.Base.Name -ieq 'parent' -and
                        -not ($expr.PSObject.Properties['Parenthesized'] -and [bool]$expr.Parenthesized) -and
                        (ConvertTo-PhpAsciiLower $member) -in @('get','set') -and
                        (Peek-Token) -ceq '(') {
                        $hLower = ConvertTo-PhpAsciiLower $member
                        $dispP = if (-not [string]::IsNullOrEmpty([string]$expr.Name)) {
                            [string]$expr.Name
                        } elseif ($null -ne $expr.NameExpr -and $expr.NameExpr.Kind -ceq 'literal') {
                            if ($expr.NameExpr.Value -is [AllPhp.ByteValues.PhpBytes]) { Get-PhpHostText $expr.NameExpr.Value } else { [string]$expr.NameExpr.Value }
                        } else { '' }
                        if (Take-PhpFirstClassCallableArgs) {
                            Throw-PhpStrictCompileError 'Cannot create Closure for parent property hook call' $memberLine
                        }
                        $callArgs = Read-Arguments
                        if ([int]$state.InAssertArgDepth -eq 0) {
                            if ([string]::IsNullOrEmpty([string]$state.ParseClassName)) {
                                Throw-PhpStrictCompileError 'Cannot use "parent" when no class scope is active' $memberLine
                            }
                            if ([string]::IsNullOrEmpty([string]$state.ParseHookPropName)) {
                                Throw-PhpStrictCompileError ('Must not use parent::$' + $dispP + '::' + $hLower + '() outside a property hook') $memberLine
                            }
                            if ($dispP -cne [string]$state.ParseHookPropName) {
                                Throw-PhpStrictCompileError ('Must not use parent::$' + $dispP + '::' + $hLower + '() in a different property ($' + $state.ParseHookPropName + ')') $memberLine
                            }
                            if ($hLower -cne [string]$state.ParseHookKind) {
                                Throw-PhpStrictCompileError ('Must not use parent::$' + $dispP + '::' + $hLower + '() in a different property hook (' + $state.ParseHookKind + ')') $memberLine
                            }
                        }
                        return [pscustomobject]@{ Kind='parent_hook_call'; PropName=$dispP; HookName=$hLower; Args=@($callArgs); Line=$memberLine }
                    }
                    if ($allowCalls -and (Peek-Token) -ceq '(') {
                        if (Take-PhpFirstClassCallableArgs) {
                            return [pscustomobject]@{ Kind='first_class_static'; Base=$expr; Name=$member }
                        }
                        $callArgs = Read-Arguments
                        return [pscustomobject]@{ Kind='static_method'; Base=$expr; Name=$member; Args=@($callArgs); Line=$memberLine }
                    }
                    if ((Test-PhpNameEqual $member 'class') -and $expr.Kind -cne 'class_name' -and -not ($state.ContainsKey('InConstExprParseDepth') -and [int]$state['InConstExprParseDepth'] -gt 0)) {
                        if ($expr.Kind -ceq 'literal' -and -not (Is-PhpStringValue $expr.Value)) {
                            Throw-PhpStrictCompileError 'Illegal class name' $memberLine
                        }
                        if ($expr.Kind -in @('binary','unary','cast','ternary','array')) {
                            $ctConstType = Get-PhpCompileTimeConstantExprScalarType $expr
                            if ($null -ne $ctConstType -and $ctConstType -cne 'string') {
                                Throw-PhpStrictCompileError ('Cannot use "::class" on ' + $ctConstType) $memberLine
                            }
                        }
                    }
                    return [pscustomobject]@{ Kind='class_const'; Base=$expr; Name=$member; Line=$memberLine }
                }
                throw 'ALL PHP: Invalid static member name'
            }
            if ($token -ceq '->' -or $token -ceq '?->') {
                [void](Next-Token)
                $nullSafe = ($token -ceq '?->')
                $mTok = Peek-Token
                $memberLine = [long]$state.TokenLines[$state.Pos]
                $mName = ''
                $mExpr = $null
                if ($mTok -ceq '{') {
                    [void](Next-Token)
                    $mExpr = Read-Expr 1
                    Expect-Token '}'
                } elseif ($mTok -ceq '$' -and ($state.Pos + 1) -lt $state.Tokens.Count -and $state.Tokens[$state.Pos + 1] -ceq '{') {
                    $mExpr = Read-Primary
                } elseif ($mTok -cmatch '^\$\$?[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                    $mExpr = Read-Primary
                } elseif ($mTok -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                    $mName = Next-Token
                } else {
                    throw "ALL PHP: Expected member name, got '$mTok'"
                }
                if ($allowCalls -and (Peek-Token) -ceq '(') {
                    if ($isCli -and -not $state.ParsingInternalPrelude -and $null -ne $mExpr -and $mExpr.Kind -ceq 'literal' -and -not (Is-PhpStringValue $mExpr.Value)) {
                        Throw-PhpStrictCompileError 'Method name must be a string' $memberLine
                    }
                    if (Take-PhpFirstClassCallableArgs) {
                        $hasNullSafeChain = $nullSafe
                        $nsWalk = $expr
                        while ($null -ne $nsWalk) {
                            if ($nsWalk.PSObject.Properties['NullSafe'] -and [bool]$nsWalk.NullSafe) {
                                $hasNullSafeChain = $true; break
                            }
                            if ($nsWalk.PSObject.Properties['Base']) { $nsWalk = $nsWalk.Base } else { break }
                        }
                        if ($hasNullSafeChain) {
                            Throw-PhpStrictCompileError 'Cannot combine nullsafe operator with Closure creation' $memberLine 'ALL PHP: Cannot combine nullsafe operator with Closure creation'
                        }
                        return [pscustomobject]@{
                            Kind='first_class_method'; Base=$expr; Name=$mName; NameExpr=$mExpr; NullSafe=$nullSafe
                        }
                    }
                    $callArgs = Read-Arguments
                    return [pscustomobject]@{
                        Kind='method'; Base=$expr; Name=$mName; NameExpr=$mExpr; Args=@($callArgs); NullSafe=$nullSafe; Line=$memberLine
                    }
                }
                if ($isCli -and -not $state.ParsingInternalPrelude -and $null -ne $mExpr -and $mExpr.Kind -ceq 'array') {
                    function Test-PhpConstArrayAst($aNode) {
                        if ($null -eq $aNode) { return $true }
                        if ($aNode.Kind -ceq 'literal') { return $true }
                        if ($aNode.Kind -ceq 'array') {
                            foreach ($ent in $aNode.Entries) {
                                if ($ent.Spread) { return $false }
                                if ($null -ne $ent.Key -and -not (Test-PhpConstArrayAst $ent.Key)) { return $false }
                                if ($null -ne $ent.Value -and -not (Test-PhpConstArrayAst $ent.Value)) { return $false }
                            }
                            return $true
                        }
                        return $false
                    }
                    if (Test-PhpConstArrayAst $mExpr) {
                        $savedParserLine = $state.Line
                        $state.Line = $memberLine
                        try { Write-PhpDiagnostic 2 'Array to string conversion' } finally { $state.Line = $savedParserLine }
                        $mName = 'Array'
                        $mExpr = $null
                    }
                }
                return [pscustomobject]@{ Kind='property'; Base=$expr; Name=$mName; NameExpr=$mExpr; NullSafe=$nullSafe }
            }
            return $null
        }
        function Read-Postfix {
            $expr = Read-Primary
            if ($expr.Kind -ceq 'new' -and
                -not ($expr.PSObject.Properties['AllowPostfix'] -and [bool]$expr.AllowPostfix) -and
                -not ($expr.PSObject.Properties['Parenthesized'] -and [bool]$expr.Parenthesized)) {
                return $expr
            }
            while ($true) {
                $token = Peek-Token
                if ($token -ceq '(') {
                    $invokeLine = [long]$state.TokenLines[$state.Pos]
                    if (Take-PhpFirstClassCallableArgs) {
                        $expr=[pscustomobject]@{
                            Kind='first_class_invoke'; Callee=$expr
                        }
                    } else {
                        $callArgs=Read-Arguments
                        $expr=[pscustomobject]@{
                            Kind='invoke'; Callee=$expr; Args=@($callArgs); Line=$invokeLine
                        }
                    }
                    continue
                }
                if ($token -in @('[','::','->','?->')) {
                    if ($null -ne $expr -and $expr.Kind -ceq 'array') {
                        Assert-PhpValueArrayExpression $expr
                    }
                    $expr = Read-PhpMemberChainStep $expr $token $true
                    continue
                }
                if ($token -in @('++','--')) {
                    $updOpLine = [long]$state.TokenLines[$state.Pos]
                    if (Test-PhpContainsNullsafeChain $expr) {
                        Throw-PhpStrictCompileError "Can't use nullsafe operator in write context" $updOpLine 'ALL PHP: Cannot use nullsafe access as assignment target'
                    }
                    if (Test-PhpIsTemporaryWriteChain $expr) {
                        Throw-PhpStrictCompileError 'Cannot use temporary expression in write context' $updOpLine
                    }
                    if ($expr.Kind -in @('call','invoke')) {
                        Throw-PhpStrictCompileError "Can't use function return value in write context" $updOpLine 'ALL PHP: Invalid postfix update target'
                    }
                    if ($expr.Kind -in @('method','static_method','parent_hook_call')) {
                        Throw-PhpStrictCompileError "Can't use method return value in write context" $updOpLine 'ALL PHP: Invalid postfix update target'
                    }
                    if ($expr.Kind -notin @('variable','dynamic_variable','index','property','static_property')) {
                        throw 'ALL PHP: Invalid postfix update target'
                    }
                    [void](Next-Token)
                    $expr = [pscustomobject]@{
                        Kind='update'; Target=$expr; Op=$token; Prefix=$false
                    }
                    break
                }
                break
            }
            return $expr
        }
        function Read-Unary {
            $token = Peek-Token
            if ((Test-PhpNameEqual $token 'clone')) {
                $isCloneUnary = $false
                if ($state.Pos + 1 -ge $state.Tokens.Count -or $state.Tokens[$state.Pos + 1] -cne '(') {
                    $isCloneUnary = $true
                } else {
                    $scanPos = $state.Pos + 1
                    $parenDepth = 0
                    $hasDisallowed = $false
                    $hasInner = $false
                    while ($scanPos -lt $state.Tokens.Count) {
                        $st = $state.Tokens[$scanPos]
                        if ($st -ceq '(' -or $st -ceq '[' -or $st -ceq '{') { $parenDepth++ }
                        elseif ($st -ceq ')' -or $st -ceq ']' -or $st -ceq '}') {
                            $parenDepth--
                            if ($parenDepth -eq 0) { break }
                        } elseif ($parenDepth -eq 1) {
                            if ($st -ceq ',' -or $st -ceq '...') { $hasDisallowed = $true }
                            elseif ($st -ceq ':' -and $scanPos -eq ($state.Pos + 3) -and $state.Tokens[$state.Pos + 2] -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                                $hasDisallowed = $true
                            }
                            $hasInner = $true
                        }
                        if ($parenDepth -gt 1) { $hasInner = $true }
                        $scanPos++
                    }
                    if ($parenDepth -eq 0 -and $scanPos -lt $state.Tokens.Count -and -not $hasDisallowed -and $hasInner -and ($scanPos + 1) -lt $state.Tokens.Count -and $state.Tokens[$scanPos + 1] -in @('->','?->','::','[','(')) {
                        $isCloneUnary = $true
                    }
                }
                if ($isCloneUnary) {
                    [void](Next-Token)
                    return [pscustomobject]@{ Kind='clone'; Arg=(Read-Unary) }
                }
            }
            if ($token -in @('++','--')) {
                $opLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                $target = Read-Postfix
                if (Test-PhpContainsNullsafeChain $target) {
                    Throw-PhpStrictCompileError "Can't use nullsafe operator in write context" $opLine 'ALL PHP: Cannot use nullsafe access as assignment target'
                }
                if ($target.Kind -in @('call','invoke')) {
                    Throw-PhpStrictCompileError "Can't use function return value in write context" $opLine 'ALL PHP: Invalid prefix update target'
                }
                if ($target.Kind -in @('method','static_method','parent_hook_call') -or (Test-PhpIsTemporaryWriteChain $target)) {
                    Throw-PhpStrictCompileError "Can't use method return value in write context" $opLine 'ALL PHP: Invalid prefix update target'
                }
                if ($target.Kind -notin @('variable','dynamic_variable','index','property','static_property')) {
                    throw 'ALL PHP: Invalid prefix update target'
                }
                return [pscustomobject]@{ Kind='update'; Target=$target; Op=$token; Prefix=$true }
            }
            if ($token -ceq '@') {
                [void](Next-Token)
                return [pscustomobject]@{ Kind='silence'; Arg=(Read-Unary) }
            }
            if ($token -ceq '!') {
                # In PHP, ! binds less tightly than instanceof, but more tightly
                # than multiplication/comparison. Use the instanceof priority.
                [void](Next-Token)
                $arg = Read-Expr 18
                return [pscustomobject]@{ Kind='unary'; Op=$token; Arg=$arg }
            }
            if ($token -ceq '(' -and ($state.Pos + 2) -lt $state.Tokens.Count -and
                $state.Tokens[$state.Pos + 2] -ceq ')') {
                $candCast = ConvertTo-PhpAsciiLower $state.Tokens[$state.Pos + 1]
                $castLine = [long]$state.TokenLines[$state.Pos]
                if ($candCast -ceq 'unset') {
                    Throw-PhpStrictCompileError 'The (unset) cast is no longer supported' $castLine
                }
                if ($candCast -ceq 'real') {
                    Throw-PhpLiteralParseError 'The (real) cast has been removed, use (float) instead' $castLine
                }
                if ($candCast -ceq 'void') {
                    Throw-PhpLiteralParseError 'syntax error, unexpected token "(void)"' $castLine
                }
                if ($candCast -in @('int','integer','float','double','string','binary','bool','boolean','array','object')) {
                    [void](Next-Token)
                    $castType = (ConvertTo-PhpAsciiLower (Next-Token))
                    [void](Next-Token)
                    if (($isCli -or $PhpDiagnostics) -and -not $state.ParsingInternalPrelude) {
                        $depCastMsg = switch ($castType) {
                            'integer' { 'Non-canonical cast (integer) is deprecated, use the (int) cast instead' }
                            'boolean' { 'Non-canonical cast (boolean) is deprecated, use the (bool) cast instead' }
                            'double'  { 'Non-canonical cast (double) is deprecated, use the (float) cast instead' }
                            'binary'  { 'Non-canonical cast (binary) is deprecated, use the (string) cast instead' }
                            default { $null }
                        }
                        if ($null -ne $depCastMsg) {
                            [void]$state.LiteralWarnings.Add([pscustomobject]@{ Level=[long]8192; Message=$depCastMsg; Line=$castLine })
                        }
                    }
                    return [pscustomobject]@{ Kind='cast'; Type=$castType; Arg=(Read-Unary) }
                }
            }
            if (Test-PhpNameEqual $token 'print') {
                [void](Next-Token)
                return [pscustomobject]@{ Kind='print_expr'; Arg=(Read-Expr 4) }
            }
            if ($token -in @('+', '-', '~')) {
                [void](Next-Token)
                $arg = Read-Unary
                return [pscustomobject]@{ Kind='unary'; Op=$token; Arg=$arg }
            }
            return (Read-Power)
        }
        function Test-PhpContainsNullsafeChain($node) {
            $cur = $node
            while ($null -ne $cur -and $cur.PSObject.Properties['Kind']) {
                if ($cur.Kind -in @('property','method','first_class_method') -and
                    $cur.PSObject.Properties['NullSafe'] -and [bool]$cur.NullSafe) {
                    return $true
                }
                if ($cur.Kind -in @('property','method','static_property','static_method','class_const','index','first_class_method','first_class_static')) {
                    $cur = $cur.Base
                    continue
                }
                if ($cur.Kind -in @('invoke','first_class_invoke')) {
                    $cur = $cur.Callee
                    continue
                }
                break
            }
            return $false
        }
        function Test-PhpNodeOrDestructContainsNullsafeChain($node) {
            if ($null -eq $node -or -not $node.PSObject.Properties['Kind']) { return $false }
            if ($node.Kind -ceq 'array') {
                foreach ($item in @($node.Entries)) {
                    if ($item.PSObject.Properties['Skipped'] -and [bool]$item.Skipped) { continue }
                    if (Test-PhpNodeOrDestructContainsNullsafeChain $item.Value) { return $true }
                }
                return $false
            }
            return (Test-PhpContainsNullsafeChain $node)
        }
        function Test-PhpDestructuringHasByRef($node) {
            if ($null -eq $node -or -not $node.PSObject.Properties['Kind'] -or $node.Kind -cne 'array') { return $false }
            foreach ($item in @($node.Entries)) {
                if ($item.PSObject.Properties['Skipped'] -and [bool]$item.Skipped) { continue }
                if ($item.PSObject.Properties['ByReference'] -and [bool]$item.ByReference) { return $true }
                if (Test-PhpDestructuringHasByRef $item.Value) { return $true }
            }
            return $false
        }
        function Assert-PhpValueArrayExpression($node) {
            if ($null -eq $node -or -not $node.PSObject.Properties['Kind'] -or $node.Kind -cne 'array') { return }
            $arrLine = if ($node.PSObject.Properties['Line'] -and [long]$node.Line -gt 0) {
                [long]$node.Line
            } else {
                [long]$state.TokenLines[[Math]::Min($state.Pos, $state.TokenLines.Count - 1)]
            }
            $arrKind = if ($node.PSObject.Properties['ArrayKind']) { [string]$node.ArrayKind } else { 'short' }
            if ($arrKind -ceq 'list') {
                Throw-PhpStrictCompileError 'Cannot use list() as standalone expression' $arrLine
            }
            foreach ($item in @($node.Entries)) {
                if ($item.PSObject.Properties['Skipped'] -and [bool]$item.Skipped) {
                    $skLine = if ($item.PSObject.Properties['Line'] -and [long]$item.Line -gt 0) { [long]$item.Line } else { $arrLine }
                    Throw-PhpStrictCompileError 'Cannot use empty array elements in arrays' $skLine
                }
                if ($null -ne $item.Key -and $item.Key.PSObject.Properties['Kind'] -and $item.Key.Kind -ceq 'array') {
                    Assert-PhpValueArrayExpression $item.Key
                }
                if ($null -ne $item.Value -and $item.Value.PSObject.Properties['Kind'] -and $item.Value.Kind -ceq 'array') {
                    Assert-PhpValueArrayExpression $item.Value
                }
            }
        }
        function Assert-PhpWritableDestructuringNode($targetNode, [long]$errLine, [string]$expectedKind = '') {
            if ($null -eq $targetNode) { return }
            if ($targetNode.Kind -eq 'array') {
                $thisKind = if ($targetNode.PSObject.Properties['ArrayKind']) { [string]$targetNode.ArrayKind } else { 'short' }
                if ($thisKind -ceq 'array') {
                    Throw-PhpStrictCompileError 'Cannot assign to array(), use [] instead' $errLine
                }
                if (-not [string]::IsNullOrEmpty($expectedKind) -and $thisKind -cne $expectedKind) {
                    Throw-PhpStrictCompileError 'Cannot mix [] and list()' $errLine
                }
                $hasSkipped = $false; $hasKeyed = $false; $hasUnkeyed = $false; $hasNonSkipped = $false
                foreach ($item in @($targetNode.Entries)) {
                    if ($item.PSObject.Properties['Skipped'] -and [bool]$item.Skipped) {
                        $hasSkipped = $true
                        continue
                    }
                    $hasNonSkipped = $true
                    if ($null -ne $item.Key) { $hasKeyed = $true } else { $hasUnkeyed = $true }
                }
                if (-not $hasNonSkipped) {
                    Throw-PhpStrictCompileError 'Cannot use empty list' $errLine
                }
                if ($hasKeyed -and $hasUnkeyed) {
                    Throw-PhpStrictCompileError 'Cannot mix keyed and unkeyed array entries in assignments' $errLine
                }
                if ($hasKeyed -and $hasSkipped) {
                    Throw-PhpStrictCompileError 'Cannot use empty array entries in keyed array assignment' $errLine
                }
                foreach ($item in @($targetNode.Entries)) {
                    if ($item.PSObject.Properties['Skipped'] -and [bool]$item.Skipped) { continue }
                    if ($item.PSObject.Properties['Spread'] -and [bool]$item.Spread) {
                        Throw-PhpStrictCompileError 'Spread operator is not supported in assignments' $errLine 'ALL PHP: Cannot unpack into a destructuring target'
                    }
                    if ($null -ne $item.Key -and $item.Key.PSObject.Properties['Kind'] -and $item.Key.Kind -ceq 'array') {
                        Assert-PhpValueArrayExpression $item.Key
                    }
                    if ($null -ne $item.Value -and $item.Value.PSObject.Properties['Kind'] -and $item.Value.Kind -ceq 'variable' -and $item.Value.Name -ceq 'this') {
                        Throw-PhpStrictCompileError 'Cannot re-assign $this' $errLine 'ALL PHP: Cannot re-assign $this'
                    }
                    Assert-PhpWritableDestructuringNode $item.Value $errLine $thisKind
                }
                return
            }
            if (Test-PhpContainsNullsafeChain $targetNode) {
                Throw-PhpStrictCompileError 'Assignments can only happen to writable values' $errLine 'ALL PHP: Cannot use nullsafe access as assignment target'
            }
            if ($targetNode.Kind -in @('method','static_method','parent_hook_call')) {
                Throw-PhpStrictCompileError "Can't use method return value in write context" $errLine 'ALL PHP: Invalid destructuring target'
            }
            if ($targetNode.Kind -in @('call','invoke','clone') -or
                ($targetNode.Kind -eq 'binary' -and $targetNode.Op -ceq '|>')) {
                Throw-PhpStrictCompileError "Can't use function return value in write context" $errLine 'ALL PHP: Invalid destructuring target'
            }
            if ($targetNode.Kind -notin @('variable','dynamic_variable','index','property','static_property')) {
                Throw-PhpStrictCompileError 'Assignments can only happen to writable values' $errLine 'ALL PHP: Invalid destructuring target'
            }
        }
        function Read-PhpAssignmentTail($left) {
            if ($left.Kind -eq 'variable' -and $left.Name -ceq 'this') {
                Throw-PhpStrictCompileError 'Cannot re-assign $this' ([long]$state.TokenLines[$state.Pos]) 'ALL PHP: Cannot re-assign $this'
            }
            $assignOpLine = [long]$state.TokenLines[$state.Pos]
            if (Test-PhpIsTemporaryWriteChain $left) {
                Throw-PhpStrictCompileError 'Cannot use temporary expression in write context' $assignOpLine
            }
            $testBuiltInWriteCall = {
                param($chkNode)
                if ($null -ne $chkNode -and $chkNode.Kind -ceq 'call') {
                    $chkCallName = if ($chkNode.PSObject.Properties['Fallback'] -and -not [string]::IsNullOrEmpty([string]$chkNode.Fallback)) { [string]$chkNode.Fallback } else { [string]$chkNode.Name }
                    if ($chkCallName -cnotmatch '\\' -and (ConvertTo-PhpAsciiLower $chkCallName) -cin @('strlen','is_null','is_bool','is_int','is_integer','is_long','is_float','is_double','is_string','is_array','is_object','is_resource','is_scalar','boolval','intval','floatval','doubleval','strval','defined','ord','count','sizeof','in_array','array_key_exists','get_class','get_called_class','gettype','func_num_args','func_get_args','call_user_func','call_user_func_array','sprintf')) {
                        return $true
                    }
                }
                return $false
            }
            $assignmentOp = Next-Token
            if ($left.Kind -ceq 'index') {
                $idxRoot = $left.Base
                while ($null -ne $idxRoot -and $idxRoot.Kind -ceq 'index') { $idxRoot = $idxRoot.Base }
                if (& $testBuiltInWriteCall $idxRoot) {
                    Throw-PhpStrictCompileError 'Cannot use result of built-in function in write context' $assignOpLine
                }
            }
            if ($assignmentOp -ceq '=' -and (Peek-Token) -ceq '&') {
                if ($left.Kind -notin @('variable','dynamic_variable','index','property','static_property')) {
                    throw 'ALL PHP: Invalid reference assignment target'
                }
                $assignRefLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                $refTarget=Read-Postfix
                if ($refTarget.Kind -notin @('variable','dynamic_variable','index','property','static_property','call','method','static_method','invoke')) {
                    if ($isCli) {
                        Throw-PhpLiteralParseError ('syntax error, unexpected token "' + (Peek-Token) + '"') ([long]$state.TokenLines[$state.Pos])
                    }
                    throw 'ALL PHP: Reference source must be a writable value'
                }
                if ($isCli -and -not $state.ParsingInternalPrelude) {
                    $refRoot = $refTarget
                    while ($null -ne $refRoot -and $refRoot.Kind -ceq 'index') { $refRoot = $refRoot.Base }
                    if (& $testBuiltInWriteCall $refRoot) {
                        Throw-PhpStrictCompileError 'Cannot use result of built-in function in write context' $assignRefLine
                    }
                }
                if (Test-PhpContainsNullsafeChain $left) {
                    Throw-PhpStrictCompileError "Can't use nullsafe operator in write context" $assignRefLine 'ALL PHP: Cannot create reference through nullsafe access'
                }
                if (Test-PhpContainsNullsafeChain $refTarget) {
                    Throw-PhpStrictCompileError 'Cannot take reference of a nullsafe chain' $assignRefLine 'ALL PHP: Cannot create reference through nullsafe access'
                }
                return [pscustomobject]@{
                    Kind='assign_ref'; Target=$left; Source=$refTarget; Line=$assignRefLine
                }
            }
            if (Test-PhpContainsNullsafeChain $left) {
                Throw-PhpStrictCompileError "Can't use nullsafe operator in write context" $assignOpLine 'ALL PHP: Cannot use nullsafe access as assignment target'
            }
            if ($left.Kind -eq 'array') {
                if ($assignmentOp -cne '=') {
                    throw 'ALL PHP: Destructuring supports only plain assignment'
                }
                Assert-PhpWritableDestructuringNode $left $assignOpLine
            }
            $prevRhsArrayDepth = if ($state.ContainsKey('InArrayLiteralDepth')) { [int]$state['InArrayLiteralDepth'] } else { 0 }
            $state['InArrayLiteralDepth'] = 0
            try {
                $right = Read-Expr 4
            } finally {
                $state['InArrayLiteralDepth'] = $prevRhsArrayDepth
            }
            if ($left.Kind -ceq 'array' -and (Test-PhpDestructuringHasByRef $left)) {
                if (Test-PhpContainsNullsafeChain $right) {
                    Throw-PhpStrictCompileError 'Cannot take reference of a nullsafe chain' $assignOpLine
                }
                if ($right.Kind -notin @('variable','dynamic_variable','index','property','static_property','call','method','static_method','invoke','assign_expr','assign_ref')) {
                    Throw-PhpStrictCompileError 'Cannot assign reference to non referenceable value' $assignOpLine
                }
            }
            return [pscustomobject]@{
                Kind='assign_expr'; Target=$left; Op=$assignmentOp; Value=$right
            }
        }
        function Read-Power {
            $left = Read-Postfix
            if ((Peek-Token) -ceq '**') {
                [void](Next-Token)
                $right = Read-Unary
                return [pscustomobject]@{
                    Kind='binary'; Op='**'; Left=$left; Right=$right
                }
            }
            if ($left.Kind -in @('variable','dynamic_variable','index','property','static_property','array') -and
                (Peek-Token) -in @('=','+=','-=','.=','??=','*=','/=','%=','**=','&=','|=','^=','<<=','>>=')) {
                return (Read-PhpAssignmentTail $left)
            }
            if ($null -ne $left -and $left.Kind -ceq 'array') {
                $leftKind = if ($left.PSObject.Properties['ArrayKind']) { [string]$left.ArrayKind } else { 'short' }
                $inArrDepth = if ($state.ContainsKey('InArrayLiteralDepth')) { [int]$state['InArrayLiteralDepth'] } else { 0 }
                if ($leftKind -ceq 'list' -and $inArrDepth -eq 0) {
                    $unexpTok = Peek-Token
                    $unexpLine = [long]$state.TokenLines[[Math]::Min($state.Pos, $state.TokenLines.Count - 1)]
                    Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $unexpTok + '", expecting "="') $unexpLine
                }
                if ($inArrDepth -eq 0) {
                    Assert-PhpValueArrayExpression $left
                }
            }
            return $left
        }
        function Operator-Priority([string]$op) {
            switch (ConvertTo-PhpAsciiLower $op) {
                'or'  { return 1 }
                'xor' { return 2 }
                'and' { return 3 }
                '??' { return 5 }
                '|'  { return 8 }
                '^'  { return 9 }
                '&'  { return 10 }
                '||' { return 6 }
                '&&' { return 7 }
                '==' { return 11 }
                '!=' { return 11 }
                '<>' { return 11 }
                '===' { return 11 }
                '!==' { return 11 }
                '<' { return 12 }
                '<=' { return 12 }
                '>' { return 12 }
                '>=' { return 12 }
                '|>' { return 13 }
                '.' { return 14 }
                '+' { return 16 }
                '-' { return 16 }
                '*' { return 17 }
                '/' { return 17 }
                '%' { return 17 }
                '<<' { return 15 }
                '>>' { return 15 }
                '<=>' { return 11 }
                'instanceof' { return 18 }
                default { return 0 }
            }
        }
        function Read-Expr([int]$minPriority) {
            $left = Read-Unary
            while ($true) {
                $op = Peek-Token
                $priority = Operator-Priority $op
                if ($priority -lt $minPriority) { break }
                $opLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                $normOp = if ($priority -le 3 -or $priority -eq 18) { ConvertTo-PhpAsciiLower $op } else { $op }
                if ($normOp -ceq '??') {
                    $right = Read-Expr $priority
                } else {
                    $right = Read-Expr ($priority + 1)
                }
                if ($normOp -ceq '|>' -and $null -ne $right -and $right.Kind -ceq 'closure' -and [bool]$right.Arrow -and
                    -not ($right.PSObject.Properties['Parenthesized'] -and [bool]$right.Parenthesized)) {
                    $arrowErrLine = if ($right.PSObject.Properties['DefinitionLine'] -and $null -ne $right.DefinitionLine) { [long]$right.DefinitionLine } else { $opLine }
                    Throw-PhpStrictCompileError 'Arrow functions on the right hand side of |> must be parenthesized' $arrowErrLine 'ALL PHP: Arrow functions on the right hand side of |> must be parenthesized'
                }
                $left = [pscustomobject]@{
                    Kind='binary'; Op=$normOp; Left=$left; Right=$right; Line=$opLine
                }
            }
            # PHP 8+ ternary is non-associative. Keep chained forms unsupported
            # unless the author explicitly groups them with parentheses.
            if ($minPriority -le 4 -and (Peek-Token) -ceq '?') {
                $ternQLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                $ifTrue = $null
                if ((Peek-Token) -cne ':') { $ifTrue = Read-Expr 4 }
                Expect-Token ':'
                $ifFalse = Read-Expr 4
                if ($isCli -and -not $state.ParsingInternalPrelude -and $null -ne $ifFalse -and $ifFalse.Kind -ceq 'ternary' -and
                    -not ($ifFalse.PSObject.Properties['Parenthesized'] -and [bool]$ifFalse.Parenthesized)) {
                    $outerElvis = ($null -eq $ifTrue)
                    $innerElvis = ($null -eq $ifFalse.Yes)
                    if (-not ($outerElvis -and $innerElvis)) {
                        $ternMsg = if ($outerElvis) {
                            'Unparenthesized `a ?: b ? c : d` is not supported. Use either `(a ?: b) ? c : d` or `a ?: (b ? c : d)`'
                        } elseif ($innerElvis) {
                            'Unparenthesized `a ? b : c ?: d` is not supported. Use either `(a ? b : c) ?: d` or `a ? b : (c ?: d)`'
                        } else {
                            'Unparenthesized `a ? b : c ? d : e` is not supported. Use either `(a ? b : c) ? d : e` or `a ? b : (c ? d : e)`'
                        }
                        Throw-PhpStrictCompileError $ternMsg $ternQLine
                    }
                }
                $left = [pscustomobject]@{
                    Kind='ternary'; Test=$left; Yes=$ifTrue; No=$ifFalse
                }
            }
            if ($minPriority -le 4 -and
                (Peek-Token) -in @('=','+=','-=','.=','??=','*=','/=','%=','**=','&=','|=','^=','<<=','>>=')) {
                if ($left.Kind -notin @('variable','dynamic_variable','index','property','static_property','array')) {
                    if ($isCli -and ($left.Kind -in @('method','static_method','parent_hook_call'))) {
                        Throw-PhpStrictCompileError "Can't use method return value in write context" ([long]$state.TokenLines[$state.Pos]) 'ALL PHP: Invalid assignment expression target'
                    }
                    if ($isCli -and ($left.Kind -in @('call','invoke','clone') -or ($left.Kind -eq 'binary' -and $left.Op -ceq '|>'))) {
                        Throw-PhpStrictCompileError "Can't use function return value in write context" ([long]$state.TokenLines[$state.Pos]) 'ALL PHP: Invalid assignment expression target'
                    }
                    if ($isCli -and $left.Kind -in @('class_const','class_name','new')) {
                        Throw-PhpLiteralParseError ('syntax error, unexpected token "' + (Peek-Token) + '"') ([long]$state.TokenLines[$state.Pos])
                    }
                    throw 'ALL PHP: Invalid assignment expression target'
                }
                $left = Read-PhpAssignmentTail $left
            }
            return $left
        }
        # A deliberately bounded for-header parser: variable, array, or property
        # assignment; postfix ++ / --; comma-separated mutations.
        function Read-PhpVoidOrExpr {
            $t0 = Peek-Token
            if ($t0 -ceq '(' -and ($state.Pos + 2) -lt $state.Tokens.Count -and
                $state.Tokens[$state.Pos + 2] -ceq ')' -and
                (ConvertTo-PhpAsciiLower $state.Tokens[$state.Pos + 1]) -ceq 'void') {
                [void](Next-Token)
                [void](Next-Token)
                [void](Next-Token)
                return [pscustomobject]@{ Kind='cast'; Type='void'; Arg=(Read-Expr 1) }
            }
            return (Read-Expr 1)
        }
        function Read-ForMutations([string]$endToken) {
            $nodes = [System.Collections.Generic.List[object]]::new()
            while ((Peek-Token) -cne $endToken) {
                $exprNode = Read-PhpVoidOrExpr
                if ($exprNode.Kind -eq 'assign_expr') {
                    [void]$nodes.Add([pscustomobject]@{
                        Kind='assign'; Target=$exprNode.Target; Op=$exprNode.Op; Value=$exprNode.Value
                    })
                } else {
                    [void]$nodes.Add([pscustomobject]@{ Kind='exprstmt'; Expr=$exprNode })
                }
                if ((Peek-Token) -cne ',') { break }
                [void](Next-Token)
            }
            Expect-Token $endToken
            return ,($nodes.ToArray())
        }
        # Every statement node records the source line it starts on.
        function Read-PhpColonBlock([string[]]$stopKeywords) {
            $body = [System.Collections.Generic.List[object]]::new()
            while ($true) {
                $peek = Peek-Token
                if ($peek -ceq '(EOF)') { throw 'ALL PHP: Unexpected end of file in alternative control syntax block' }
                if (Test-PhpNameIn $peek $stopKeywords) { break }
                [void]$body.Add((Read-Statement))
            }
            return [pscustomobject]@{ Kind='block'; Body=$body.ToArray() }
        }
        function Read-PhpColonElseIfTail {
            [void](Next-Token)
            Expect-Token '('
            $cond = Read-Expr 1
            Expect-Token ')'
            Expect-Token ':'
            $yes = Read-PhpColonBlock @('elseif','else','endif')
            $no = $null
            if (Test-PhpNameEqual (Peek-Token) 'elseif') {
                $no = Read-PhpColonElseIfTail
            } elseif (Test-PhpNameEqual (Peek-Token) 'else') {
                [void](Next-Token)
                Expect-Token ':'
                $no = Read-PhpColonBlock @('endif')
                Expect-Token 'endif'
                Expect-Token ';'
            } else {
                Expect-Token 'endif'
                Expect-Token ';'
            }
            return [pscustomobject]@{ Kind='if'; Test=$cond; Yes=$yes; No=$no }
        }
        function Read-Statement {
            $compilerStatementPosition=[long]$state.Pos
            $line = $state.TokenLines[$state.Pos]
            $node = Read-StatementCore
            if ($null -ne $node -and -not $node.PSObject.Properties['Line']) {
                $node | Add-Member -NotePropertyName Line -NotePropertyValue $line
            }
            if($null-ne$node-and-not$node.PSObject.Properties['CompilerPosition']){$node|Add-Member -NotePropertyName CompilerPosition -NotePropertyValue $compilerStatementPosition}
            return $node
        }
        function Read-StatementCore {
            $stmtStartDocPos = [long]$state.Pos
            $stmtDoc = if ($state.ContainsKey('TokenDocs') -and $state.TokenDocs.ContainsKey($stmtStartDocPos)) { [string]$state.TokenDocs[$stmtStartDocPos] } else { '' }
            $stmtAttributes = @()
            if ((Peek-Token) -ceq '#[') {
                $stmtAttributes = Read-PhpAttributes
            }
            $token = Peek-Token
            if(Test-PhpNameEqual $token 'declare'){return (Read-PhpDeclareStatement)}
            if ($isCli -and ($CliContext.Keys -contains 'SourceMode') -and
                $CliContext['SourceMode'] -ceq 'body' -and $state.Pos -eq 0 -and $token -ceq '<') {
                $message = 'syntax error, unexpected token "<", expecting end of file'
                $CliContext['CompileError'] = [pscustomobject]@{
                    Type='ParseError'; TokenKind='<'; TokenContent='<'; Message=$message
                    SourcePath=$state.ScriptName; Line=[long]$state.TokenLines[$state.Pos]
                }
                throw 'ALL PHP: structured code-body parse error'
            }
            if ($state.InlineHtml.ContainsKey($token)) {
                [void](Next-Token)
                return [pscustomobject]@{ Kind='inline_html'; Text=$state.InlineHtml[$token] }
            }
            if ($token -ceq '{') {
                [void](Next-Token)
                $body = [System.Collections.Generic.List[object]]::new()
                while ((Peek-Token) -cne '}') {
                    if ((Peek-Token) -ceq '(EOF)') {
                        throw 'ALL PHP: Missing closing brace'
                    }
                    [void]$body.Add((Read-Statement))
                }
                Expect-Token '}'
                return [pscustomobject]@{ Kind='block'; Body=$body.ToArray() }
            }
            if ($token -ceq ';') {
                [void](Next-Token)
                return [pscustomobject]@{ Kind='block'; Body=@() }
            }
            if ((Test-PhpNameEqual $token 'function') -and
                $state.Pos + 1 -lt $state.Tokens.Count -and
                ($state.Tokens[$state.Pos + 1] -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$' -or
                 ($state.Tokens[$state.Pos + 1] -ceq '&' -and
                  $state.Pos + 2 -lt $state.Tokens.Count -and
                  $state.Tokens[$state.Pos + 2] -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$'))) {
                $fnNode = Read-Function
                $fnNode | Add-Member -NotePropertyName Attributes -NotePropertyValue $stmtAttributes -Force
                if ($stmtDoc.Length -gt 0 -and (-not $fnNode.PSObject.Properties['DocComment'] -or [string]::IsNullOrEmpty([string]$fnNode.DocComment))) {
                    $fnNode | Add-Member -NotePropertyName DocComment -NotePropertyValue $stmtDoc -Force
                }
                Assert-PhpBuiltinAttributeTargets $stmtAttributes 'function'
                Assert-PhpNoDiscardCallable $fnNode $stmtAttributes ''
                return $fnNode
            }
            if ((Test-PhpNameEqual $token 'global')) {
                [void](Next-Token)
                $names = [System.Collections.Generic.List[string]]::new()
                $targets = [System.Collections.Generic.List[object]]::new()
                while ($true) {
                    $gPeek = Peek-Token
                    if (-not $gPeek.StartsWith('$')) {
                        throw 'ALL PHP: Expected variable in global declaration'
                    }
                    $gVarLine = [long]$state.TokenLines[$state.Pos]
                    $gVarNode = Read-Primary
                    if ($gVarNode.Kind -notin @('variable','dynamic_variable')) {
                        throw 'ALL PHP: Expected variable in global declaration'
                    }
                    if ($gVarNode.Kind -ceq 'variable') {
                        if ($gVarNode.Name -ceq 'this') {
                            Throw-PhpStrictCompileError 'Cannot use $this as global variable' $gVarLine 'ALL PHP: Cannot use $this as global variable'
                        }
                        [void]$names.Add([string]$gVarNode.Name)
                    }
                    [void]$targets.Add($gVarNode)
                    if ((Peek-Token) -cne ',') { break }
                    [void](Next-Token)
                }
                if ((Peek-Token) -cne ';') {
                    if ($isCli) {
                        Throw-PhpLiteralParseError ('syntax error, unexpected token "' + (Peek-Token) + '", expecting "," or ";"') ([long]$state.TokenLines[$state.Pos])
                    }
                }
                Expect-Token ';'
                return [pscustomobject]@{ Kind='globaldecl'; Names=$names.ToArray(); Targets=$targets.ToArray() }
            }
            if ((Test-PhpNameEqual $token 'static') -and
                ($state.Pos + 1 -ge $state.Tokens.Count -or
                 ($state.Tokens[$state.Pos + 1] -cne '::' -and
                  -not (Test-PhpNameIn $state.Tokens[$state.Pos + 1] @('function','fn'))))) {
                [void](Next-Token)
                $decls = [System.Collections.Generic.List[object]]::new()
                while ($true) {
                    $declLine = [long]$state.TokenLines[$state.Pos]
                    $name = Next-Token
                    if ($name -cnotmatch '^\$[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                        throw 'ALL PHP: Expected variable in static local declaration'
                    }
                    if ($name -ceq '$this') {
                        Throw-PhpStrictCompileError 'Cannot use $this as static variable' $declLine 'ALL PHP: Cannot use $this as static variable'
                    }
                    $init = $null
                    if ((Peek-Token) -ceq '=') {
                        [void](Next-Token)
                        $init = Read-Expr 1
                    }
                    [void]$decls.Add([pscustomobject]@{ Name=$name.Substring(1); Init=$init; Line=$declLine })
                    if ((Peek-Token) -cne ',') { break }
                    [void](Next-Token)
                }
                Expect-Token ';'
                return [pscustomobject]@{ Kind='staticdecl'; Decls=$decls.ToArray() }
            }
            if ((Test-PhpNameEqual $token 'interface')) {
                $ifDeclLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                $ifNameLine = [long]$state.TokenLines[$state.Pos]
                $name = Next-Token
                if ($name -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                    throw 'ALL PHP: Expected interface name'
                }
                $ifShortName = ($name -split '\\')[-1]
                if ($ifShortName -ceq '_') {
                    [void]$state.LiteralWarnings.Add([pscustomobject]@{
                        Level = [long]8192
                        Message = 'Using "_" as an interface name is deprecated since 8.4'
                        Line = $ifNameLine
                    })
                }
                $ifShortLow = ConvertTo-PhpAsciiLower $ifShortName
                if ($ifShortLow -ceq 'static') {
                    Throw-PhpLiteralParseError 'syntax error, unexpected token "static", expecting identifier' $ifNameLine
                }
                if ($ifShortLow -in @('int','float','bool','string','true','false','null','void','iterable','object','mixed','never','resource','numeric','self','parent')) {
                    Throw-PhpStrictCompileError ('Cannot use "' + $ifShortLow + '" as an interface name as it is reserved') $ifNameLine 'ALL PHP: Reserved interface name'
                }
                $parents = [System.Collections.Generic.List[string]]::new()
                if ((Peek-Token) -eq 'extends') {
                    [void](Next-Token)
                    while ($true) {
                        $parentIfLine = [long]$state.TokenLines[$state.Pos]
                        $parentName = Next-Token
                        if ($parentName -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                            throw 'ALL PHP: Expected parent interface name'
                        }
                        $parentShortLowIf = ConvertTo-PhpAsciiLower ($parentName -split '\\')[-1]
                        if ($parentShortLowIf -in @('self','parent','static')) {
                            Throw-PhpStrictCompileError ('Cannot use "' + $parentShortLowIf + '" as interface name, as it is reserved') $parentIfLine
                        }
                        [void]$parents.Add($parentName)
                        if ((Peek-Token) -cne ',') { break }
                        [void](Next-Token)
                    }
                }
                Expect-Token '{'
                $oldIfParseCls = $state.ParseClassName
                $oldIfParsePar = $state['ParseClassParent']
                $oldIfParseTr = [bool]$state['ParseClassIsTrait']
                $oldIfParseIf = ($state.ContainsKey('ParseClassIsInterface') -and [bool]$state['ParseClassIsInterface'])
                $state.ParseClassName = $name
                $state['ParseClassParent'] = ''
                $state['ParseClassIsTrait'] = $false
                $state['ParseClassIsInterface'] = $true
                $methods = [System.Collections.Generic.List[object]]::new()
                $properties = [System.Collections.Generic.List[object]]::new()
                $constants = [System.Collections.Generic.List[object]]::new()
                try {
                while ((Peek-Token) -cne '}') {
                    if ((Peek-Token) -ceq '(EOF)') { throw 'ALL PHP: Missing interface closing brace' }
                    $ifMemberDoc = if ($state.ContainsKey('TokenDocs') -and $state.TokenDocs.ContainsKey($state.Pos)) { [string]$state.TokenDocs[$state.Pos] } else { '' }
                    $memberAttrs = @()
                    if ((Peek-Token) -ceq '#[') { $memberAttrs = Read-PhpAttributes }
                    if ($ifMemberDoc.Length -eq 0 -and $state.ContainsKey('TokenDocs') -and $state.TokenDocs.ContainsKey($state.Pos)) {
                        $ifMemberDoc = [string]$state.TokenDocs[$state.Pos]
                    }
                    $methodStatic=$false
                    $ifVis='public'
                    $ifFinal=$false
                    $ifAbstract=$false
                    $ifSetVis=''
                    $modifiers=[System.Collections.Generic.HashSet[string]]::new(
                        [System.StringComparer]::Ordinal)
                    while ((Peek-Token) -in @('public','protected','private','static','abstract','final')) {
                        $ifModLine = [long]$state.TokenLines[$state.Pos]
                        $modifier=Next-Token
                        $isIfSetMod=$false
                        if ($modifier -in @('public','protected','private') -and (Peek-Token) -ceq '(' -and $state.Pos + 2 -lt $state.Tokens.Count -and $state.Tokens[$state.Pos + 1] -eq 'set' -and $state.Tokens[$state.Pos + 2] -ceq ')') {
                            [void](Next-Token); [void](Next-Token); [void](Next-Token)
                            $isIfSetMod=$true
                        }
                        $ifModKey = if ($isIfSetMod) { $modifier + '(set)' } else { $modifier }
                        if (-not $modifiers.Add($ifModKey)) {
                            Throw-PhpStrictCompileError ('Multiple ' + $ifModKey + ' modifiers are not allowed') $ifModLine 'ALL PHP: Duplicate interface member modifier'
                        }
                        if ($isIfSetMod) { $ifSetVis = $modifier }
                        elseif ($modifier -in @('public','protected','private')) { $ifVis = $modifier }
                        elseif ($modifier -eq 'static') { $methodStatic=$true }
                        elseif ($modifier -eq 'final') { $ifFinal=$true }
                        elseif ($modifier -eq 'abstract') { $ifAbstract=$true }
                    }
                    if ((Peek-Token) -eq 'function') {
                        $method=Read-Function $true $false $name
                        if ($ifFinal) {
                            Throw-PhpStrictCompileError ('Interface method ' + (Format-PhpClassDisplayName $name) + '::' + $method.Name + '() must not be final') ([long]$method.DefinitionLine) 'ALL PHP: Invalid interface method modifier'
                        }
                        if ($ifAbstract) {
                            Throw-PhpStrictCompileError ('Interface method ' + (Format-PhpClassDisplayName $name) + '::' + $method.Name + '() must not be abstract') ([long]$method.DefinitionLine) 'ALL PHP: Invalid interface method modifier'
                        }
                        if ($ifVis -cne 'public') {
                            Throw-PhpStrictCompileError ('Access type for interface method ' + (Format-PhpClassDisplayName $name) + '::' + $method.Name + '() must be public') ([long]$method.DefinitionLine) 'ALL PHP: Invalid interface method modifier'
                        }
                        $method.Owner=$name
                        $method.Visibility='public'
                        $method.Abstract=$true
                        $method.Static=$methodStatic
                        Assert-PhpMagicMethodSignature $name $method $methodStatic 'public'
                        $method | Add-Member -NotePropertyName Attributes -NotePropertyValue $memberAttrs -Force
                        $method | Add-Member -NotePropertyName DocComment -NotePropertyValue $ifMemberDoc -Force
                        Assert-PhpBuiltinAttributeTargets $memberAttrs 'method'
                        Assert-PhpNoDiscardCallable $method $memberAttrs $name
                        [void]$methods.Add($method)
                    } elseif ((Peek-Token) -eq 'const') {
                        if ($ifMemberDoc.Length -eq 0 -and $state.ContainsKey('TokenDocs') -and $state.TokenDocs.ContainsKey($state.Pos)) {
                            $ifMemberDoc = [string]$state.TokenDocs[$state.Pos]
                        }
                        $ifConstLine = [long]$state.TokenLines[$state.Pos]
                        if ($methodStatic) { Throw-PhpStrictCompileError 'Cannot use the static modifier on a class constant' $ifConstLine 'ALL PHP: Interface constants cannot be static' }
                        if ($ifAbstract) { Throw-PhpStrictCompileError 'Cannot use the abstract modifier on a class constant' $ifConstLine }
                        [void](Next-Token)
                        $ifConstType = ''
                        if ($state.Pos + 1 -lt $state.Tokens.Count -and $state.Tokens[$state.Pos + 1] -cne '=' -and
                            (Test-PhpStartsTypeAnnotation)) {
                            $ifConstType = Read-PhpTypeAnnotation
                        }
                        $constName=Next-Token
                        if ($constName -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                            throw 'ALL PHP: Expected interface constant name'
                        }
                        if (Test-PhpNameEqual $constName 'class') {
                            Throw-PhpStrictCompileError "A class constant must not be called 'class'; it is reserved for class name fetching" $ifConstLine
                        }
                        if (-not [string]::IsNullOrEmpty($ifConstType)) {
                            Assert-PhpClassConstantTypeValid $ifConstType $name $constName $ifConstLine
                        }
                        if ($ifVis -cne 'public') {
                            Throw-PhpStrictCompileError ('Access type for interface constant ' + (Format-PhpClassDisplayName $name) + '::' + $constName + ' must be public') $ifConstLine 'ALL PHP: Invalid interface constant visibility'
                        }
                        Expect-Token '='
                        $expr=Read-PhpConstExpr
                        Assert-PhpConstantExpression $expr $ifConstLine $false
                        Expect-Token ';'
                        Assert-PhpBuiltinAttributeTargets $memberAttrs 'class_constant'
                        [void]$constants.Add([pscustomobject]@{
                            Name=$constName; Value=$expr; Visibility='public'; Final=$ifFinal
                            TypeName=$ifConstType; Attributes=$memberAttrs; Line=$ifConstLine; DocComment=$ifMemberDoc
                        })
                    } elseif ((Peek-Token) -ieq 'use') {
                        $useInIfaceLine = [long]$state.TokenLines[$state.Pos]
                        [void](Next-Token)
                        $usedInIfaceName = Next-Token
                        Throw-PhpStrictCompileError ('Cannot use traits inside of interfaces. ' + $usedInIfaceName + ' is used in ' + (Format-PhpClassDisplayName $name)) $useInIfaceLine
                    } else {
                        $badIfLine = [long]$state.TokenLines[$state.Pos]
                        $ifPropType = ''
                        if (Test-PhpStartsTypeAnnotation) {
                            $ifPropType = Read-PhpTypeAnnotation
                        }
                        if ((Peek-Token) -cmatch '^\$[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                            $ifPropLine = [long]$state.TokenLines[$state.Pos]
                            $ifPropName = (Next-Token).Substring(1)
                            if ($ifVis -cne 'public') {
                                Throw-PhpStrictCompileError 'Property in interface cannot be protected or private' $ifPropLine
                            }
                            if ($ifAbstract) {
                                Throw-PhpStrictCompileError 'Property in interface cannot be explicitly abstract. All interface members are implicitly abstract' $ifPropLine
                            }
                            if ($ifFinal) {
                                Throw-PhpStrictCompileError 'Property in interface cannot be final' $ifPropLine
                            }
                            if ((Peek-Token) -cne '{') {
                                Throw-PhpStrictCompileError 'Interfaces may only include hooked properties' $ifPropLine 'ALL PHP: Interface cannot have properties'
                            }
                            $ifHkRes = Read-PhpPropertyHooksBlock $name $ifPropName $ifPropLine 'public' $methodStatic $false $true $true $false
                            Assert-PhpBuiltinAttributeTargets $memberAttrs 'property'
                            [void]$properties.Add([pscustomobject]@{
                                Name=$ifPropName; Default=$null; DefinitionLine=$ifPropLine
                                Visibility='public'; SetVisibility=$ifSetVis; Static=$false; Owner=$name
                                TypeName=$ifPropType; Readonly=$false; Abstract=$true; Final=$false
                                GetHook=$ifHkRes.GetHook; SetHook=$ifHkRes.SetHook; HookBacked=$false; HasHooks=$true
                                Attributes=$memberAttrs; Promoted=$false
                            })
                        } else {
                            throw "ALL PHP: Unsupported interface member '$(Peek-Token)'"
                        }
                    }
                }
                Expect-Token '}'
                } finally {
                    $state.ParseClassName = $oldIfParseCls
                    $state['ParseClassParent'] = $oldIfParsePar
                    $state['ParseClassIsTrait'] = $oldIfParseTr
                    $state['ParseClassIsInterface'] = $oldIfParseIf
                }
                Assert-PhpBuiltinAttributeTargets $stmtAttributes 'interface' 'interface' $name
                return [pscustomobject]@{
                    Kind='interfacedef'; Name=$name; Parents=$parents.ToArray()
                    Methods=$methods.ToArray(); Properties=$properties.ToArray(); Constants=$constants.ToArray(); Attributes=$stmtAttributes; Line=$ifDeclLine; DocComment=$stmtDoc
                }
            }
            if ((Test-PhpNameEqual $token 'enum') -and ($state.Pos + 2 -lt $state.Tokens.Count) -and
                ($state.Tokens[$state.Pos + 1] -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') -and
                ($state.Tokens[$state.Pos + 2] -in @('{',':','implements'))) {
                $enumLine=[long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                $enumName=Next-Token
                if ($enumName -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                    throw 'ALL PHP: Expected enum name'
                }
                $enumShort = ($enumName -split '\\')[-1]
                if ($enumShort -ceq '_') {
                    [void]$state.LiteralWarnings.Add([pscustomobject]@{
                        Level = [long]8192
                        Message = 'Using "_" as an enum name is deprecated since 8.4'
                        Line = $enumLine
                    })
                }
                $enumShortLow = ConvertTo-PhpAsciiLower $enumShort
                if ($enumShortLow -in @('int','float','bool','string','true','false','null','void','iterable','object','mixed','never','resource','numeric','self','parent','static')) {
                    Throw-PhpStrictCompileError ('Cannot use "' + $enumShortLow + '" as an enum name as it is reserved') $enumLine 'ALL PHP: Reserved enum name'
                }
                $backingType=$null
                if ((Peek-Token) -ceq ':') {
                    [void](Next-Token)
                    $btLine=[long]$state.TokenLines[$state.Pos]
                    $backingType=Read-PhpTypeAnnotation
                    if ($backingType -cnotin @('string','int')) {
                        $dispBt = $backingType
                        if ($backingType.Contains('|')) {
                            $btParts = $backingType.Split('|')
                            $btRanked = for ($bi = 0; $bi -lt $btParts.Count; $bi++) {
                                $bp = $btParts[$bi]
                                $rk = switch (ConvertTo-PhpAsciiLower $bp) {
                                    'array' { 1 } 'string' { 2 } 'int' { 3 } 'float' { 4 }
                                    'bool' { 5 } 'false' { 6 } 'true' { 7 } 'null' { 8 } default { 0 }
                                }
                                [pscustomobject]@{ Part=$bp; Rank=$rk; Idx=$bi }
                            }
                            $dispBt = (($btRanked | Sort-Object Rank, Idx) | ForEach-Object { $_.Part }) -join '|'
                        }
                        Throw-PhpStrictCompileError ('Enum backing type must be int or string, ' + $dispBt + ' given') $btLine 'ALL PHP: Backed enum must be int or string'
                    }
                }
                $enumInterfaces=[System.Collections.Generic.List[string]]::new()
                if ((Peek-Token) -ceq 'implements') {
                    [void](Next-Token)
                    while ($true) {
                        $iface=Next-Token
                        if ($iface -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                            throw 'ALL PHP: Expected enum interface'
                        }
                        [void]$enumInterfaces.Add($iface)
                        if ((Peek-Token) -cne ',') { break }
                        [void](Next-Token)
                    }
                }
                Expect-Token '{'
                $oldEnParseCls = $state.ParseClassName
                $oldEnParsePar = $state['ParseClassParent']
                $oldEnParseTr = [bool]$state['ParseClassIsTrait']
                $oldEnParseIf = ($state.ContainsKey('ParseClassIsInterface') -and [bool]$state['ParseClassIsInterface'])
                $state.ParseClassName = $enumName
                $state['ParseClassParent'] = ''
                $state['ParseClassIsTrait'] = $false
                $state['ParseClassIsInterface'] = $false
                $enumCases=[System.Collections.Generic.List[object]]::new()
                $enumMethods=[System.Collections.Generic.List[object]]::new()
                $enumConstants=[System.Collections.Generic.List[object]]::new()
                $enumTraits=[System.Collections.Generic.List[string]]::new()
                $enumTraitUses=[System.Collections.Generic.List[object]]::new()
                $forbiddenEnumMagic = @('__construct','__destruct','__clone','__debuginfo','__get','__isset','__serialize','__set','__set_state','__sleep','__tostring','__unserialize','__unset','__wakeup')
                try {
                while ((Peek-Token) -cne '}') {
                    if ((Peek-Token) -ceq '(EOF)') { throw 'ALL PHP: Missing enum closing brace' }
                    if ((Peek-Token) -eq 'use') {
                        [void](Next-Token)
                        $usedNames=[System.Collections.Generic.List[string]]::new()
                        $usedNameLines=[System.Collections.Generic.List[long]]::new()
                        $adaptations=[System.Collections.Generic.List[object]]::new()
                        while ($true) {
                            $traitNameLine=[long]$state.TokenLines[$state.Pos]
                            $traitName=Next-Token
                            if ($traitName -ieq 'static') {
                                Throw-PhpStrictCompileError 'Cannot use "static" as trait name, as it is reserved' $traitNameLine
                            }
                            if ($traitName -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                                throw 'ALL PHP: Expected trait name'
                            }
                            [void]$enumTraits.Add($traitName)
                            [void]$usedNames.Add($traitName)
                            [void]$usedNameLines.Add($traitNameLine)
                            if ((Peek-Token) -cne ',') { break }
                            [void](Next-Token)
                        }
                        if ((Peek-Token) -ceq '{') {
                            [void](Next-Token)
                            while ((Peek-Token) -cne '}') {
                                if ((Peek-Token) -ceq '(EOF)') { throw 'ALL PHP: Missing trait adaptation closing brace' }
                                $eAdaptLine=[long]$state.TokenLines[$state.Pos]
                                $sourceTrait=$null
                                $sourceTraitLine=$eAdaptLine
                                $tMember=Next-Token
                                if ((Peek-Token) -ceq '::') {
                                    if ($tMember -ieq 'static') {
                                        Throw-PhpStrictCompileError 'Cannot use "static" as trait name, as it is reserved' $sourceTraitLine
                                    }
                                    $sourceTrait=$tMember; [void](Next-Token); $tMember=Next-Token
                                }
                                $action=Next-Token
                                if ($action -eq 'insteadof') {
                                    $excluded=[System.Collections.Generic.List[string]]::new()
                                    $excludedLines=[System.Collections.Generic.List[long]]::new()
                                    while ($true) {
                                        $elLine=[long]$state.TokenLines[$state.Pos]
                                        $elTok=Next-Token
                                        if ($elTok -ieq 'static') {
                                            Throw-PhpStrictCompileError 'Cannot use "static" as trait name, as it is reserved' $elLine
                                        }
                                        [void]$excluded.Add($elTok)
                                        [void]$excludedLines.Add($elLine)
                                        if ((Peek-Token) -cne ',') { break }
                                        [void](Next-Token)
                                    }
                                    Expect-Token ';'
                                    [void]$adaptations.Add([pscustomobject]@{ Kind='insteadof'; Trait=$sourceTrait; TraitLine=$sourceTraitLine; Method=$tMember; Excluded=$excluded.ToArray(); ExcludedLines=$excludedLines.ToArray(); Line=$eAdaptLine })
                                } elseif ($action -eq 'as') {
                                    $tVis=$null; $tFinal=$false; $tAlias=$null
                                    while ($true) {
                                        $ePeekMod = Peek-Token
                                        $eModLine = [long]$state.TokenLines[$state.Pos]
                                        if ($ePeekMod -eq 'static') { Throw-PhpStrictCompileError 'Cannot use "static" as method modifier in trait alias' $eModLine }
                                        if ($ePeekMod -eq 'abstract') { Throw-PhpStrictCompileError 'Cannot use "abstract" as method modifier in trait alias' $eModLine }
                                        if ($ePeekMod -in @('public','protected','private')) { $tVis=Next-Token; continue }
                                        if ($ePeekMod -eq 'final') { [void](Next-Token); $tFinal=$true; continue }
                                        break
                                    }
                                    if ((Peek-Token) -cne ';') { $tAlias=Next-Token }
                                    Expect-Token ';'
                                    [void]$adaptations.Add([pscustomobject]@{ Kind='alias'; Trait=$sourceTrait; TraitLine=$sourceTraitLine; Method=$tMember; Alias=$tAlias; Visibility=$tVis; Final=$tFinal; Line=$eAdaptLine })
                                } else { throw 'ALL PHP: Expected as or insteadof in trait adaptation' }
                            }
                            Expect-Token '}'
                        } else { Expect-Token ';' }
                        [void]$enumTraitUses.Add([pscustomobject]@{ Names=$usedNames.ToArray(); NameLines=$usedNameLines.ToArray(); Adaptations=$adaptations.ToArray() })
                        continue
                    }
                    $enumMemberAttrs = @()
                    if ((Peek-Token) -ceq '#[') { $enumMemberAttrs = Read-PhpAttributes }
                    if ((Peek-Token) -ceq 'case') {
                        $caseLine=[long]$state.TokenLines[$state.Pos]
                        [void](Next-Token)
                        $caseName=Next-Token
                        if ($caseName -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                            throw 'ALL PHP: Expected enum case name'
                        }
                        $caseExpr=$null
                        if ((Peek-Token) -ceq '=') {
                            [void](Next-Token)
                            $caseExpr=Read-PhpConstExpr
                            Assert-PhpConstantExpression $caseExpr $caseLine $false
                        }
                        if ($null -eq $backingType -and $null -ne $caseExpr) {
                            Throw-PhpStrictCompileError ('Case ' + $caseName + ' of non-backed enum ' + (Format-PhpClassDisplayName $enumName) + ' must not have a value') $caseLine 'ALL PHP: Unit enum cases cannot have values'
                        }
                        if ($null -ne $backingType -and $null -eq $caseExpr) {
                            Throw-PhpStrictCompileError ('Case ' + $caseName + ' of backed enum ' + (Format-PhpClassDisplayName $enumName) + ' must have a value') $caseLine 'ALL PHP: Backed enum cases require values'
                        }
                        Expect-Token ';'
                        Assert-PhpBuiltinAttributeTargets $enumMemberAttrs 'class_constant'
                        [void]$enumCases.Add([pscustomobject]@{
                            Name=$caseName; Value=$caseExpr; Attributes=$enumMemberAttrs; Line=$caseLine
                        })
                        continue
                    }
                    $memberLine=[long]$state.TokenLines[$state.Pos]
                    $visibility='public'
                    $isStatic=$false
                    $isAbstractMethod=$false
                    $isFinalMethod=$false
                    while ((Peek-Token) -in @('public','private','protected','var','static','abstract','final','readonly')) {
                        $modifier=Next-Token
                        if ($modifier -in @('public','private','protected') -and (Peek-Token) -ceq '(' -and
                            $state.Pos + 2 -lt $state.Tokens.Count -and $state.Tokens[$state.Pos + 1] -eq 'set' -and $state.Tokens[$state.Pos + 2] -ceq ')') {
                            [void](Next-Token); [void](Next-Token); [void](Next-Token); continue
                        }
                        if ($modifier -in @('public','private','protected')) { $visibility=$modifier }
                        elseif ($modifier -eq 'static') { $isStatic=$true }
                        elseif ($modifier -eq 'abstract') { $isAbstractMethod=$true }
                        elseif ($modifier -eq 'final') { $isFinalMethod=$true }
                    }
                    if ((Peek-Token) -eq 'const') {
                        $constDeclLine=[long]$state.TokenLines[$state.Pos]
                        if ($isStatic) { Throw-PhpStrictCompileError 'Cannot use the static modifier on a class constant' $constDeclLine }
                        if ($isAbstractMethod) { Throw-PhpStrictCompileError 'Cannot use the abstract modifier on a class constant' $constDeclLine }
                        [void](Next-Token)
                        $constType=''
                        if ($state.Pos + 1 -lt $state.Tokens.Count -and $state.Tokens[$state.Pos + 1] -cne '=' -and (Test-PhpStartsTypeAnnotation)) {
                            $constType = Read-PhpTypeAnnotation
                        }
                        while ($true) {
                            $eachConstLine=[long]$state.TokenLines[$state.Pos]
                            $constName=Next-Token
                            if ($constName -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                                throw 'ALL PHP: Expected enum constant name'
                            }
                            if (Test-PhpNameEqual $constName 'class') {
                                Throw-PhpStrictCompileError "A class constant must not be called 'class'; it is reserved for class name fetching" $eachConstLine
                            }
                            if (-not [string]::IsNullOrEmpty($constType)) {
                                Assert-PhpClassConstantTypeValid $constType $enumName $constName $eachConstLine
                            }
                            Expect-Token '='
                            $constValue=Read-PhpConstExpr
                            Assert-PhpConstantExpression $constValue $eachConstLine $false
                            [void]$enumConstants.Add([pscustomobject]@{
                                Name=$constName; Value=$constValue; Visibility=$visibility; Final=$isFinalMethod
                                TypeName=$constType; Attributes=$enumMemberAttrs; Line=$eachConstLine; DocComment=''
                            })
                            if ((Peek-Token) -cne ',') { break }
                            [void](Next-Token)
                        }
                        Assert-PhpBuiltinAttributeTargets $enumMemberAttrs 'class_constant'
                        Expect-Token ';'
                    } elseif ((Peek-Token) -eq 'function') {
                        $method=Read-Function $isAbstractMethod $true
                        $mLine=[long]$method.DefinitionLine
                        if ($isAbstractMethod) {
                            Throw-PhpStrictCompileError ('Enum method ' + (Format-PhpClassDisplayName $enumName) + '::' + $method.Name + '() must not be abstract') $mLine 'ALL PHP: Enum method must not be abstract'
                        }
                        $mLow=ConvertTo-PhpAsciiLower ([string]$method.Name)
                        if ($mLow -in $forbiddenEnumMagic) {
                            Throw-PhpStrictCompileError ('Enum ' + (Format-PhpClassDisplayName $enumName) + ' cannot include magic method ' + $method.Name) $mLine 'ALL PHP: Enum cannot include forbidden magic method'
                        }
                        if ($mLow -ceq 'cases' -or ($null -ne $backingType -and $mLow -in @('from','tryfrom'))) {
                            Throw-PhpStrictCompileError ('Cannot redeclare ' + (Format-PhpClassDisplayName $enumName) + '::' + $method.Name + '()') $mLine 'ALL PHP: Reserved enum method'
                        }
                        $method.Static=$isStatic
                        $method.Visibility=$visibility
                        $method.Final=$isFinalMethod
                        $method.Abstract=$false
                        $method.Owner=$enumName
                        $method | Add-Member -NotePropertyName Attributes -NotePropertyValue $enumMemberAttrs -Force
                        Assert-PhpBuiltinAttributeTargets $enumMemberAttrs 'method'
                        [void]$enumMethods.Add($method)
                    } else {
                        Throw-PhpStrictCompileError ('Enum ' + (Format-PhpClassDisplayName $enumName) + ' cannot include properties') $memberLine "ALL PHP: Unsupported enum member '$(Peek-Token)'"
                    }
                }
                Expect-Token '}'
                } finally {
                    $state.ParseClassName = $oldEnParseCls
                    $state['ParseClassParent'] = $oldEnParsePar
                    $state['ParseClassIsTrait'] = $oldEnParseTr
                    $state['ParseClassIsInterface'] = $oldEnParseIf
                }
                Assert-PhpBuiltinAttributeTargets $stmtAttributes 'enum' 'enum' $enumName
                return [pscustomobject]@{
                    Kind='enumdef'; Name=$enumName; BackingType=$backingType
                    Cases=$enumCases.ToArray(); Methods=$enumMethods.ToArray()
                    Constants=$enumConstants.ToArray(); Traits=$enumTraits.ToArray(); TraitUses=$enumTraitUses.ToArray()
                    Interfaces=$enumInterfaces.ToArray(); Attributes=$stmtAttributes; Line=$enumLine
                }
            }
            if ((Test-PhpNameIn $token @('abstract','final','class','trait')) -or
                ((Test-PhpNameEqual $token 'readonly') -and ($state.Pos + 1 -lt $state.Tokens.Count) -and
                 $state.Tokens[$state.Pos + 1] -cnotin @('(', '::', '->', '?->', ';', ',', ')', ']', '='))) {
                $clsDeclLine = [long]$state.TokenLines[$state.Pos]
                $isAbstract=$false
                $isFinal=$false
                $isTrait=((Test-PhpNameEqual $token 'trait'))
                $isReadonlyClass=$false
                if ($isTrait) {
                    [void](Next-Token)
                } else {
                    $classMods = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    while (Test-PhpNameIn (Peek-Token) @('abstract','final','readonly')) {
                        $cmodLine = [long]$state.TokenLines[$state.Pos]
                        $cmod = (Next-Token).ToLowerInvariant()
                        if (-not $classMods.Add($cmod)) {
                            Throw-PhpStrictCompileError ('Multiple ' + $cmod + ' modifiers are not allowed') $cmodLine 'ALL PHP: Duplicate class modifier'
                        }
                        if ($cmod -ceq 'abstract') {
                            if ($isFinal) {
                                Throw-PhpStrictCompileError 'Cannot use the final modifier on an abstract class' $cmodLine 'ALL PHP: Class cannot be both abstract and final'
                            }
                            $isAbstract = $true
                        } elseif ($cmod -ceq 'final') {
                            if ($isAbstract) {
                                Throw-PhpStrictCompileError 'Cannot use the final modifier on an abstract class' $cmodLine 'ALL PHP: Class cannot be both abstract and final'
                            }
                            $isFinal = $true
                        } elseif ($cmod -ceq 'readonly') { $isReadonlyClass = $true }
                    }
                    if ($isCli -and -not (Test-PhpNameEqual (Peek-Token) 'class')) {
                        $badDeclTok = Peek-Token
                        Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $badDeclTok + '", expecting "abstract" or "final" or "readonly" or "class"') ([long]$state.TokenLines[$state.Pos])
                    }
                    Expect-Token 'class'
                }
                if ($state.ContainsKey('InClassBodyDepth') -and [int]$state['InClassBodyDepth'] -gt 0) {
                    Throw-PhpStrictCompileError 'Class declarations may not be nested' $clsDeclLine
                }
                $name = Next-Token
                if ($name -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                    throw 'ALL PHP: Expected class name'
                }
                $declTypeLabel = if ($isTrait) { 'trait' } else { 'class' }
                $clsShortName = $name
                $clsSlashIdx = $clsShortName.LastIndexOf('\')
                if ($clsSlashIdx -ge 0) { $clsShortName = $clsShortName.Substring($clsSlashIdx + 1) }
                if ($clsShortName -ceq '_') {
                    [void]$state.LiteralWarnings.Add([pscustomobject]@{
                        Level = [long]8192
                        Message = ('Using "_" as a ' + $declTypeLabel + ' name is deprecated since 8.4')
                        Line = $clsDeclLine
                    })
                }
                $clsShortLow = ConvertTo-PhpAsciiLower $clsShortName
                if ($clsShortLow -ceq 'static') {
                    $cErrLine = if ($state.Pos -gt 0 -and ($state.Pos - 1) -lt $state.TokenLines.Count) { [long]$state.TokenLines[$state.Pos - 1] } else { [long]$state.Line }
                    Throw-PhpLiteralParseError 'syntax error, unexpected token "static", expecting identifier' $cErrLine
                }
                if ($clsShortLow -in @('int','float','bool','string','true','false','null','void','iterable','object','mixed','never','resource','numeric','self','parent')) {
                    $cErrLine = if ($state.Pos -gt 0 -and ($state.Pos - 1) -lt $state.TokenLines.Count) { [long]$state.TokenLines[$state.Pos - 1] } else { [long]$state.Line }
                    Throw-PhpStrictCompileError ('Cannot use "' + $clsShortLow + '" as a ' + $declTypeLabel + ' name as it is reserved') $cErrLine 'ALL PHP: Reserved class name'
                }
                if ($isTrait -and ((Peek-Token) -eq 'extends' -or (Peek-Token) -eq 'implements')) {
                    Throw-PhpLiteralParseError ('syntax error, unexpected token "' + (Peek-Token) + '", expecting "{"') ([long]$state.TokenLines[$state.Pos])
                }
                $parent = $null
                if ((Peek-Token) -eq 'extends') {
                    [void](Next-Token)
                    $extLine = [long]$state.TokenLines[$state.Pos]
                    $parent = Next-Token
                    if ($parent -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                        throw 'ALL PHP: Expected parent class name'
                    }
                    $parentShortLow = ConvertTo-PhpAsciiLower ($parent -split '\\')[-1]
                    if ($parentShortLow -in @('self','parent','static')) {
                        Throw-PhpStrictCompileError ('Cannot use "' + $parentShortLow + '" as class name, as it is reserved') $extLine
                    }
                }
                $interfaces=[System.Collections.Generic.List[string]]::new()
                if ((Peek-Token) -eq 'implements') {
                    [void](Next-Token)
                    while ($true) {
                        $impLine = [long]$state.TokenLines[$state.Pos]
                        $iface = Next-Token
                        if ($iface -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                            throw 'ALL PHP: Expected implemented interface name'
                        }
                        $ifaceShortLow = ConvertTo-PhpAsciiLower ($iface -split '\\')[-1]
                        if ($ifaceShortLow -in @('self','parent','static')) {
                            Throw-PhpStrictCompileError ('Cannot use "' + $ifaceShortLow + '" as interface name, as it is reserved') $impLine
                        }
                        [void]$interfaces.Add($iface)
                        if ((Peek-Token) -cne ',') { break }
                        [void](Next-Token)
                    }
                }
                $body = Read-PhpClassBody $name $isTrait $isAbstract $isReadonlyClass $(if ($null -ne $parent) { [string]$parent } else { '' })
                $clsSubKind = if ($isTrait) { 'trait' } elseif ($isAbstract) { 'abstract class' } elseif ($isReadonlyClass) { 'readonly class' } else { 'class' }
                Assert-PhpBuiltinAttributeTargets $stmtAttributes $(if ($isTrait) { 'trait' } else { 'class' }) $clsSubKind $name
                return [pscustomobject]@{
                    Kind=$(if ($isTrait) { 'traitdef' } else { 'classdef' }); Name=$name; Parent=$parent
                    Methods=$body.Methods; Properties=$body.Properties
                    Constants=$body.Constants; Interfaces=$interfaces.ToArray()
                    Abstract=$isAbstract; Final=$isFinal; Readonly=$isReadonlyClass; Traits=$body.Traits
                    TraitUses=$body.TraitUses; Attributes=$stmtAttributes; Line=$clsDeclLine; EndLine=$body.EndLine; DocComment=$stmtDoc
                }
            }
            if ((Test-PhpNameEqual $token 'switch')) {
                [void](Next-Token)
                Expect-Token '('
                $subject = Read-Expr 1
                Expect-Token ')'
                $useColonSwitch = ((Peek-Token) -ceq ':')
                if ($useColonSwitch) { [void](Next-Token) } else { Expect-Token '{' }
                $endSwitchTok = if ($useColonSwitch) { 'endswitch' } else { '}' }
                $cases = [System.Collections.Generic.List[object]]::new()
                $defaultSeen = $false
                $oldSwLoopDepth = if ($state.ContainsKey('ParserLoopDepth')) { [int]$state['ParserLoopDepth'] } else { 0 }
                $state['ParserLoopDepth'] = $oldSwLoopDepth + 1
                try {
                while (-not (Test-PhpNameEqual (Peek-Token) $endSwitchTok)) {
                    $label = Peek-Token
                    if ($label -ceq '(EOF)') { throw 'ALL PHP: Missing switch closing brace' }
                    if (-not (Test-PhpNameEqual $label 'case') -and -not (Test-PhpNameEqual $label 'default')) {
                        throw "ALL PHP: Expected case or default, got '$label'"
                    }
                    $labelLine = [long]$state.TokenLines[$state.Pos]
                    [void](Next-Token)
                    $isDefault = (Test-PhpNameEqual $label 'default')
                    $test = $null
                    if ($isDefault) {
                        if ($defaultSeen) {
                            Throw-PhpStrictCompileError 'Switch statements may only contain one default clause' $labelLine 'ALL PHP: Duplicate switch default'
                        }
                        $defaultSeen = $true
                    } else {
                        $test = Read-Expr 1
                    }
                    if ((Peek-Token) -ceq ';') {
                        $sepLine = [long]$state.TokenLines[$state.Pos]
                        [void](Next-Token)
                        if ($isCli -or $PhpDiagnostics) {
                            [void]$state.LiteralWarnings.Add([pscustomobject]@{
                                Level=[long]8192
                                Message='Case statements followed by a semicolon (;) are deprecated, use a colon (:) instead'
                                Line=$sepLine
                            })
                        }
                    } else {
                        Expect-Token ':'
                    }
                    $body = [System.Collections.Generic.List[object]]::new()
                    while (-not (Test-PhpNameIn (Peek-Token) @('case','default',$endSwitchTok,'(EOF)'))) {
                        [void]$body.Add((Read-Statement))
                    }
                    [void]$cases.Add([pscustomobject]@{
                        IsDefault=$isDefault; Test=$test; Body=$body.ToArray()
                    })
                }
                } finally {
                    $state['ParserLoopDepth'] = $oldSwLoopDepth
                }
                Expect-Token $endSwitchTok
                if ($useColonSwitch) { Expect-Token ';' }
                return [pscustomobject]@{
                    Kind='switch'; Subject=$subject; Cases=$cases.ToArray()
                }
            }
            if ((Test-PhpNameEqual $token 'return')) {
                $retLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                $expr = $null
                if ((Peek-Token) -cne ';') { $expr = Read-Expr 1 }
                if ($null -ne $expr -and $state.ContainsKey('ParseReturnByRef') -and [bool]$state['ParseReturnByRef'] -and (Test-PhpContainsNullsafeChain $expr)) {
                    Throw-PhpStrictCompileError 'Cannot take reference of a nullsafe chain' $retLine
                }
                Expect-Token ';'
                return [pscustomobject]@{ Kind='return'; Expr=$expr }
            }
            if ((Test-PhpNameEqual $token 'if') -or (Test-PhpNameEqual $token 'elseif')) {
                $isElseIfKw = (Test-PhpNameEqual $token 'elseif')
                [void](Next-Token)
                Expect-Token '('
                $condition = Read-Expr 1
                Expect-Token ')'
                if ((Peek-Token) -ceq ':') {
                    [void](Next-Token)
                    $yes = Read-PhpColonBlock @('elseif','else','endif')
                    $no = $null
                    if (Test-PhpNameEqual (Peek-Token) 'elseif') {
                        $no = Read-PhpColonElseIfTail
                    } elseif (Test-PhpNameEqual (Peek-Token) 'else') {
                        [void](Next-Token)
                        Expect-Token ':'
                        $no = Read-PhpColonBlock @('endif')
                        Expect-Token 'endif'
                        Expect-Token ';'
                    } else {
                        Expect-Token 'endif'
                        Expect-Token ';'
                    }
                    return [pscustomobject]@{
                        Kind='if'; Test=$condition; Yes=$yes; No=$no
                    }
                }
                $yes = Read-Statement
                $no = $null
                if ((Peek-Token) -eq 'elseif') {
                    $no = Read-Statement
                } elseif ((Peek-Token) -eq 'else') {
                    [void](Next-Token)
                    $no = Read-Statement
                }
                return [pscustomobject]@{
                    Kind='if'; Test=$condition; Yes=$yes; No=$no; ElseIfKeyword=$isElseIfKw
                }
            }
            if ((Test-PhpNameEqual $token 'break') -or (Test-PhpNameEqual $token 'continue')) {
                $lcLine = [long]$state.TokenLines[$state.Pos]
                $act = ConvertTo-PhpAsciiLower (Next-Token)
                $levels = [long]1
                if ((Peek-Token) -cne ';') {
                    $lvlExpr = Read-Expr 1
                    if ($lvlExpr.Kind -cne 'literal' -or $lvlExpr.Value -isnot [long]) {
                        Throw-PhpStrictCompileError ("'" + $act + "' operator with non-integer operand is no longer supported") $lcLine "ALL PHP: Invalid $act level"
                    }
                    if ([long]$lvlExpr.Value -le 0) {
                        Throw-PhpStrictCompileError ("'" + $act + "' operator accepts only positive integers") $lcLine "ALL PHP: Invalid $act level"
                    }
                    $levels = [long]$lvlExpr.Value
                }
                Expect-Token ';'
                if (-not $state.ParsingInternalPrelude) {
                    $curLoopD = if ($state.ContainsKey('ParserLoopDepth')) { [int]$state['ParserLoopDepth'] } else { 0 }
                    if ($curLoopD -le 0) {
                        Throw-PhpStrictCompileError ("'" + $act + "' not in the 'loop' or 'switch' context") $lcLine "ALL PHP: $act outside loop or switch"
                    }
                    if ($levels -gt $curLoopD) {
                        Throw-PhpStrictCompileError ("Cannot '" + $act + "' " + $levels + ' levels') $lcLine "ALL PHP: Cannot $act $levels levels"
                    }
                }
                return [pscustomobject]@{ Kind='loopcontrol'; Action=$act; Levels=$levels; Line=$lcLine }
            }
            if ((Test-PhpNameEqual $token 'for')) {
                [void](Next-Token)
                Expect-Token '('
                $init = Read-ForMutations ';'
                $condition = $null
                $condPre = [System.Collections.Generic.List[object]]::new()
                if ((Peek-Token) -cne ';') {
                    while ($true) {
                        $cItem = Read-PhpVoidOrExpr
                        if ((Peek-Token) -ceq ',') {
                            [void](Next-Token)
                            if ($cItem.Kind -eq 'assign_expr') {
                                [void]$condPre.Add([pscustomobject]@{ Kind='assign'; Target=$cItem.Target; Op=$cItem.Op; Value=$cItem.Value })
                            } else {
                                [void]$condPre.Add([pscustomobject]@{ Kind='exprstmt'; Expr=$cItem })
                            }
                            continue
                        }
                        if ($cItem.Kind -ceq 'cast' -and [string]$cItem.Type -ceq 'void') {
                            Throw-PhpLiteralParseError 'syntax error, unexpected token ";", expecting ","' ([long]$state.TokenLines[$state.Pos])
                        }
                        $condition = $cItem
                        break
                    }
                }
                Expect-Token ';'
                $update = Read-ForMutations ')'
                $oldForLoopDepth = if ($state.ContainsKey('ParserLoopDepth')) { [int]$state['ParserLoopDepth'] } else { 0 }
                $state['ParserLoopDepth'] = $oldForLoopDepth + 1
                try {
                if ((Peek-Token) -ceq ':') {
                    [void](Next-Token)
                    $body = Read-PhpColonBlock @('endfor')
                    Expect-Token 'endfor'
                    Expect-Token ';'
                } else {
                    $body = Read-Statement
                }
                } finally {
                    $state['ParserLoopDepth'] = $oldForLoopDepth
                }
                return [pscustomobject]@{
                    Kind='for'; Init=@($init); TestPre=@($condPre.ToArray()); Test=$condition; Update=@($update); Body=$body
                }
            }
            if ((Test-PhpNameEqual $token 'do')) {
                [void](Next-Token)
                $oldDoLoopDepth = if ($state.ContainsKey('ParserLoopDepth')) { [int]$state['ParserLoopDepth'] } else { 0 }
                $state['ParserLoopDepth'] = $oldDoLoopDepth + 1
                try {
                    $body = Read-Statement
                } finally {
                    $state['ParserLoopDepth'] = $oldDoLoopDepth
                }
                Expect-Token 'while'
                Expect-Token '('
                $condition = Read-Expr 1
                Expect-Token ')'
                Expect-Token ';'
                return [pscustomobject]@{ Kind='do'; Test=$condition; Body=$body }
            }
            if ((Test-PhpNameEqual $token 'while')) {
                [void](Next-Token)
                Expect-Token '('
                $condition = Read-Expr 1
                Expect-Token ')'
                $oldWhLoopDepth = if ($state.ContainsKey('ParserLoopDepth')) { [int]$state['ParserLoopDepth'] } else { 0 }
                $state['ParserLoopDepth'] = $oldWhLoopDepth + 1
                try {
                if ((Peek-Token) -ceq ':') {
                    [void](Next-Token)
                    $body = Read-PhpColonBlock @('endwhile')
                    Expect-Token 'endwhile'
                    Expect-Token ';'
                } else {
                    $body = Read-Statement
                }
                } finally {
                    $state['ParserLoopDepth'] = $oldWhLoopDepth
                }
                return [pscustomobject]@{
                    Kind='while'; Test=$condition; Body=$body
                }
            }
            if ((Test-PhpNameEqual $token 'foreach')) {
                $testListHasEmpty = $null
                $testListHasEmpty = {
                    param($dNode)
                    if ($null -eq $dNode -or -not $dNode.PSObject.Properties['Kind'] -or $dNode.Kind -cne 'array') { return $false }
                    $nonSkipCount = 0
                    foreach ($ent in @($dNode.Entries)) {
                        if ($ent.PSObject.Properties['Skipped'] -and [bool]$ent.Skipped) { continue }
                        $nonSkipCount++
                        if ($null -ne $ent.Value -and (& $testListHasEmpty $ent.Value)) { return $true }
                    }
                    return ($nonSkipCount -eq 0)
                }
                [void](Next-Token)
                Expect-Token '('
                $iter = Read-Expr 1
                if ((Peek-Token) -ne 'as') { throw 'ALL PHP: Expected as in foreach' }
                [void](Next-Token)
                $byReference = $false
                $keyName = $null
                $keyTarget = $null
                $valueName = ''
                $valueTarget = $null
                if ((Peek-Token) -ceq '&') {
                    [void](Next-Token)
                    $byReference = $true
                }
                if (((Peek-Token) -ceq '[') -or (Test-PhpNameEqual (Peek-Token) 'list')) {
                    $foreachTargetLine = [long]$state.TokenLines[$state.Pos]
                    if ($byReference) {
                        Throw-PhpStrictCompileError 'Cannot assign reference to non referencable value' $foreachTargetLine 'ALL PHP: Destructuring foreach value cannot be by reference'
                    }
                    $valueTarget = Read-Primary
                    if ((Peek-Token) -ceq '=>') {
                        Throw-PhpStrictCompileError 'Cannot use list as key element' $foreachTargetLine
                    }
                    if (& $testListHasEmpty $valueTarget) {
                        Throw-PhpStrictCompileError 'Cannot use empty list' $foreachTargetLine
                    }
                    Assert-PhpWritableDestructuringNode $valueTarget $foreachTargetLine
                    if (Test-PhpNodeOrDestructContainsNullsafeChain $valueTarget) {
                        Throw-PhpStrictCompileError "Can't use nullsafe operator in write context" $foreachTargetLine
                    }
                } else {
                    $foreachFirstLine = [long]$state.TokenLines[$state.Pos]
                    $firstNode = Read-Postfix
                    if ((Peek-Token) -ceq '=>') {
                        if ($byReference) {
                            Throw-PhpStrictCompileError 'Key element cannot be a reference' ([long]$state.TokenLines[$state.Pos]) 'ALL PHP: Foreach key cannot be a reference'
                        }
                        if (Test-PhpContainsNullsafeChain $firstNode) {
                            Throw-PhpStrictCompileError "Can't use nullsafe operator in write context" $foreachFirstLine
                        }
                        if ($firstNode.Kind -ceq 'variable') {
                            if ($firstNode.Name -ceq 'this') {
                                Throw-PhpStrictCompileError 'Cannot re-assign $this' $foreachFirstLine 'ALL PHP: Cannot re-assign $this'
                            }
                            $keyName = [string]$firstNode.Name
                        } elseif ($firstNode.Kind -in @('dynamic_variable','index','property','static_property')) {
                            $keyTarget = $firstNode
                        } else {
                            throw 'ALL PHP: Expected foreach variable'
                        }
                        [void](Next-Token)
                        if ((Peek-Token) -ceq '&') {
                            [void](Next-Token)
                            $byReference = $true
                        }
                        $foreachSecondLine = [long]$state.TokenLines[$state.Pos]
                        if (((Peek-Token) -ceq '[') -or (Test-PhpNameEqual (Peek-Token) 'list')) {
                            if ($byReference) {
                                Throw-PhpStrictCompileError 'Cannot assign reference to non referencable value' $foreachSecondLine 'ALL PHP: Destructuring foreach value cannot be by reference'
                            }
                            $valueTarget = Read-Primary
                            if (& $testListHasEmpty $valueTarget) {
                                Throw-PhpStrictCompileError 'Cannot use empty list' $foreachSecondLine
                            }
                            Assert-PhpWritableDestructuringNode $valueTarget $foreachSecondLine
                            if (Test-PhpNodeOrDestructContainsNullsafeChain $valueTarget) {
                                Throw-PhpStrictCompileError "Can't use nullsafe operator in write context" $foreachSecondLine
                            }
                        } else {
                            $secondNode = Read-Postfix
                            if (Test-PhpContainsNullsafeChain $secondNode) {
                                Throw-PhpStrictCompileError "Can't use nullsafe operator in write context" $foreachSecondLine
                            }
                            if ($secondNode.Kind -ceq 'variable') {
                                if ($secondNode.Name -ceq 'this') {
                                    Throw-PhpStrictCompileError 'Cannot re-assign $this' $foreachSecondLine 'ALL PHP: Cannot re-assign $this'
                                }
                                $valueName = [string]$secondNode.Name
                            } elseif ($secondNode.Kind -in @('dynamic_variable','index','property','static_property')) { $valueTarget = $secondNode }
                            else { throw 'ALL PHP: Expected foreach value variable' }
                        }
                    } else {
                        if (Test-PhpContainsNullsafeChain $firstNode) {
                            Throw-PhpStrictCompileError "Can't use nullsafe operator in write context" $foreachFirstLine
                        }
                        if ($firstNode.Kind -ceq 'variable') {
                            if ($firstNode.Name -ceq 'this') {
                                Throw-PhpStrictCompileError 'Cannot re-assign $this' $foreachFirstLine 'ALL PHP: Cannot re-assign $this'
                            }
                            $valueName = [string]$firstNode.Name
                        } elseif ($firstNode.Kind -in @('dynamic_variable','index','property','static_property')) { $valueTarget = $firstNode }
                        else { throw 'ALL PHP: Expected foreach variable' }
                    }
                }
                Expect-Token ')'
                $oldFeLoopDepth = if ($state.ContainsKey('ParserLoopDepth')) { [int]$state['ParserLoopDepth'] } else { 0 }
                $state['ParserLoopDepth'] = $oldFeLoopDepth + 1
                try {
                if ((Peek-Token) -ceq ':') {
                    [void](Next-Token)
                    $body = Read-PhpColonBlock @('endforeach')
                    Expect-Token 'endforeach'
                    Expect-Token ';'
                } else {
                    $body = Read-Statement
                }
                } finally {
                    $state['ParserLoopDepth'] = $oldFeLoopDepth
                }
                return [pscustomobject]@{
                    Kind='foreach'; Iter=$iter; KeyName=$keyName; KeyTarget=$keyTarget
                    ValueName=$valueName; ValueTarget=$valueTarget; ByReference=$byReference; Body=$body
                }
            }
            if ((Test-PhpNameEqual $token 'const') -and $state.Pos + 2 -lt $state.Tokens.Count -and
                $state.Tokens[$state.Pos + 1] -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$' -and
                $state.Tokens[$state.Pos + 2] -ceq '=') {
                if ($state.ContainsKey('ParserFunctionDepth') -and [long]$state['ParserFunctionDepth'] -gt 0) {
                    Throw-PhpLiteralParseError 'syntax error, unexpected token "const"' ([long]$state.TokenLines[$state.Pos])
                }
                $constStmtLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                $decls = [System.Collections.Generic.List[object]]::new()
                while ($true) {
                    $constDeclNameLine = [long]$state.TokenLines[$state.Pos]
                    $constName = Next-Token
                    if ($constName -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                        throw "ALL PHP: Expected constant name, got '$constName'"
                    }
                    $constShortLow = ConvertTo-PhpAsciiLower (($constName -split '\\')[-1])
                    if ($isCli -and $constShortLow -in @('abstract','and','array','as','break','callable','case','catch','class','clone','const','continue','declare','default','do','echo','else','elseif','empty','enddeclare','endfor','endforeach','endif','endswitch','endwhile','eval','exit','die','extends','final','finally','fn','for','foreach','function','global','goto','if','implements','include','include_once','instanceof','insteadof','interface','isset','list','match','namespace','new','or','print','private','protected','public','require','require_once','return','static','switch','throw','trait','try','unset','use','var','while','xor','yield')) {
                        $tokDispC = if ($constShortLow -ceq 'die') { 'exit' } else { $constShortLow }
                        Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $tokDispC + '", expecting identifier') $constDeclNameLine
                    }
                    $constValLine = [long]$state.TokenLines[$state.Pos]
                    Expect-Token '='
                    $constValExpr = Read-PhpConstExpr
                    Assert-PhpConstantExpression $constValExpr $constValLine
                    [void]$decls.Add([pscustomobject]@{ Name=$constName; Value=$constValExpr })
                    if ((Peek-Token) -cne ',') { break }
                    [void](Next-Token)
                }
                if ($isCli -and (Peek-Token) -ceq '{') {
                    Throw-PhpLiteralParseError 'syntax error, unexpected token "{", expecting "," or ";"' ([long]$state.TokenLines[$state.Pos])
                }
                Expect-Token ';'
                if ($stmtAttributes.Count -gt 0) {
                    if ($decls.Count -gt 1) {
                        Throw-PhpStrictCompileError 'Cannot apply attributes to multiple constants at once' $constStmtLine
                    }
                    Assert-PhpBuiltinAttributeTargets $stmtAttributes 'constant'
                }
                return [pscustomobject]@{ Kind='constdecl'; Decls=$decls.ToArray(); Attributes=$stmtAttributes }
            }
            if ((Test-PhpNameEqual $token 'try')) {
                $tryLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                if ((Peek-Token) -cne '{') { throw "ALL PHP: Expected '{', got '$(Peek-Token)'" }
                $body = Read-Statement
                $catches = [System.Collections.Generic.List[object]]::new()
                while ((Peek-Token) -eq 'catch') {
                    $catchLine = [long]$state.TokenLines[$state.Pos]
                    [void](Next-Token)
                    Expect-Token '('
                    $types = [System.Collections.Generic.List[string]]::new()
                    while ($true) {
                        $cTypeLine = [long]$state.TokenLines[$state.Pos]
                        $typeName = Next-Token
                        if ($typeName -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                            throw "ALL PHP: Expected class name in catch, got '$typeName'"
                        }
                        if ($typeName -ieq 'static') {
                            Throw-PhpStrictCompileError 'Bad class name in the catch statement' $cTypeLine
                        }
                        [void]$types.Add($typeName)
                        if ((Peek-Token) -cne '|') { break }
                        [void](Next-Token)
                    }
                    $varName = $null
                    if ((Peek-Token) -cmatch '^\$[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                        $catchVarLine = [long]$state.TokenLines[$state.Pos]
                        $varName = (Next-Token).Substring(1)
                        if ($varName -ceq 'this') {
                            Throw-PhpStrictCompileError 'Cannot re-assign $this' $catchVarLine 'ALL PHP: Cannot re-assign $this'
                        }
                    }
                    Expect-Token ')'
                    if ((Peek-Token) -cne '{') { throw "ALL PHP: Expected '{', got '$(Peek-Token)'" }
                    $handler = Read-Statement
                    [void]$catches.Add([pscustomobject]@{
                        Types=$types.ToArray(); Var=$varName; Body=$handler; Line=$catchLine
                    })
                }
                $finallyBody = $null
                if ((Peek-Token) -eq 'finally') {
                    [void](Next-Token)
                    if ((Peek-Token) -cne '{') { throw "ALL PHP: Expected '{', got '$(Peek-Token)'" }
                    $finallyBody = Read-Statement
                }
                if ($catches.Count -eq 0 -and $null -eq $finallyBody) {
                    Throw-PhpStrictCompileError 'Cannot use try without catch or finally' $tryLine 'ALL PHP: Cannot use try without catch or finally'
                }
                return [pscustomobject]@{
                    Kind='try'; Body=$body; Catches=$catches.ToArray(); Finally=$finallyBody
                }
            }
            if ((Test-PhpNameEqual $token 'echo') -or ($token -ceq '<?=')) {
                [void](Next-Token)
                $callArgs = [System.Collections.Generic.List[object]]::new()
                [void]$callArgs.Add((Read-Expr 1))
                while ((Peek-Token) -ceq ',') {
                    [void](Next-Token)
                    [void]$callArgs.Add((Read-Expr 1))
                }
                if ($isCli -and (Peek-Token) -in @('->','?->','[')) {
                    Throw-PhpLiteralParseError ('syntax error, unexpected token "' + (Peek-Token) + '", expecting "," or ";"') ([long]$state.TokenLines[$state.Pos])
                }
                Expect-Token ';'
                return [pscustomobject]@{ Kind='echo'; Args=$callArgs.ToArray() }
            }
            if ((Test-PhpNameEqual $token 'print')) {
                [void](Next-Token)
                $expr = Read-Expr 1
                Expect-Token ';'
                return [pscustomobject]@{ Kind='print'; Expr=$expr }
            }
            if ((Test-PhpNameEqual $token 'goto')) {
                $gtLine = [long]$state.TokenLines[$state.Pos]
                [void](Next-Token)
                $gtTok = Next-Token
                $gtLow = ConvertTo-PhpAsciiLower $gtTok
                if ($gtTok -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$' -or
                    $gtLow -in @('abstract','and','array','as','break','callable','case','catch','class','clone','const','continue','declare','default','die','do','echo','else','elseif','empty','enddeclare','endfor','endforeach','endif','endswitch','endwhile','eval','exit','extends','final','finally','fn','for','foreach','function','global','goto','if','implements','include','include_once','instanceof','insteadof','interface','isset','list','match','namespace','new','or','print','private','protected','public','readonly','require','require_once','return','static','switch','throw','trait','try','unset','use','var','while','xor','yield')) {
                    if ($isCli) {
                        $gtDisp = if ($gtLow -ceq 'die') { 'exit' } else { $gtTok }
                        Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $gtDisp + '", expecting identifier') $gtLine
                    }
                    throw "ALL PHP: Invalid goto label '$gtTok'"
                }
                Expect-Token ';'
                return [pscustomobject]@{ Kind='goto'; Label=$gtTok; Line=$gtLine }
            }
            if ($state.Pos + 1 -lt $state.Tokens.Count -and $state.Tokens[$state.Pos + 1] -ceq ':' -and
                $token -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                $lblLow = ConvertTo-PhpAsciiLower $token
                if ($lblLow -in @('abstract','and','array','as','break','callable','case','catch','class','clone','const','continue','declare','default','die','do','echo','else','elseif','empty','enddeclare','endfor','endforeach','endif','endswitch','endwhile','eval','exit','extends','final','finally','fn','for','foreach','function','global','goto','if','implements','include','include_once','instanceof','insteadof','interface','isset','list','match','namespace','new','or','print','private','protected','public','readonly','require','require_once','return','static','switch','throw','trait','try','unset','use','var','while','xor','yield')) {
                    if ($isCli) {
                        Throw-PhpLiteralParseError 'syntax error, unexpected token ":"' ([long]$state.TokenLines[$state.Pos + 1])
                    }
                    throw "ALL PHP: Reserved keyword '$token' cannot be used as goto label"
                }
                $lblLine = [long]$state.TokenLines[$state.Pos]
                $lblName = Next-Token
                [void](Next-Token)
                return [pscustomobject]@{ Kind='label'; Name=$lblName; Line=$lblLine }
            }
            $expr=Read-PhpVoidOrExpr
            if ($expr.Kind -ceq 'class_name') {
                # Diagnose invalid syntax before the legacy bare-constant guard.
                # The existing structured parser reports the actual next token.
                if ($isCli -and (Peek-Token) -cne ';') { Expect-Token ';' }
                if (-not ($isCli -or $PhpDiagnostics)) {
                    throw 'ALL PHP: Undefined constant in expression statement'
                }
            }
            Expect-Token ';'
            return [pscustomobject]@{ Kind='exprstmt'; Expr=$expr }

        }
        function Throw-PhpTypeDeclarationError([string]$message,[long]$line) {
            $info=[pscustomobject]@{Type='CompileError';Reason='type_declaration';Message=$message;SourcePath=$state.ScriptName;Line=$line}
            if($isCli){$CliContext['CompileError']=$info}
            $signal=[Exception]::new('ALL PHP: '+$message)
            $signal.Data['AllPhpCompileError']=$info
            throw $signal
        }
        function Test-PhpStartsTypeAnnotation {
            $pk = Peek-Token
            if ($pk -ceq '?' -or $pk -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') { return $true }
            if ($pk -ceq '(' -and $state.Pos + 1 -lt $state.Tokens.Count -and
                $state.Tokens[$state.Pos + 1] -cmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                return $true
            }
            return $false
        }
        function Assert-PhpClassConstantTypeValid([string]$constType, [string]$ownerName, [string]$constName, [long]$line) {
            if ([string]::IsNullOrEmpty($constType)) { return }
            foreach ($ctAtom in ($constType -split '[\?\s\|&\(\)]+')) {
                $ctLow = $ctAtom.Trim().ToLowerInvariant()
                if ($ctLow -in @('callable','void','never')) {
                    Throw-PhpStrictCompileError ('Class constant ' + (Format-PhpClassDisplayName $ownerName) + '::' + $constName + ' cannot have type ' + (Get-PhpDeclaredTypeDisplay $constType)) $line
                }
            }
        }
        function Assert-PhpIntersectionMembers([string[]]$interParts, [long]$line, [string]$ownerClass = '', [string]$ownerParent = '', [bool]$isTrait = $false, [bool]$isInterface = $false) {
            $interNames = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $inClassScopeNow = ($ownerClass.Length -gt 0 -and -not $isTrait)
            $hasParentScopeNow = ($ownerParent.Length -gt 0 -and -not $isTrait)
            foreach ($part in $interParts) {
                $lower = ConvertTo-PhpAsciiLower $part
                $builtin = $lower -cin @('int','float','string','bool','true','false','null','array','object','callable','iterable','mixed','void','never','static')
                $disallowedRel = ($lower -ceq 'self' -and -not $inClassScopeNow) -or ($lower -ceq 'parent' -and -not $hasParentScopeNow)
                if ($builtin -or $disallowedRel) {
                    if ($lower -ceq 'parent' -and -not $isTrait -and ($isInterface -or ($ownerClass.Length -gt 0 -and $ownerParent.Length -eq 0))) {
                        Throw-PhpStrictCompileError 'Cannot use "parent" when current class scope has no parent' $line
                    }
                    $display = if ($lower -ceq 'iterable') { 'Traversable|array' } elseif ($builtin) { $lower } else { $part }
                    Throw-PhpTypeDeclarationError ('Type ' + $display + ' cannot be part of an intersection type') $line
                }
                $cmpKey = $lower
                $dispPart = $part
                if (-not $isTrait -and $ownerClass.Length -gt 0) {
                    if ($lower -ceq 'self') {
                        $cmpKey = ConvertTo-PhpAsciiLower $ownerClass
                        $dispPart = Format-PhpClassDisplayName $ownerClass
                    } elseif ($lower -ceq 'parent' -and $ownerParent.Length -gt 0) {
                        $cmpKey = ConvertTo-PhpAsciiLower $ownerParent
                        $dispPart = Format-PhpClassDisplayName $ownerParent
                    }
                }
                if (-not $interNames.Add($cmpKey)) {
                    Throw-PhpTypeDeclarationError ('Duplicate type ' + $dispPart + ' is redundant') $line
                }
            }
            return (($interNames | Sort-Object) -join '&')
        }
        function Assert-PhpTypeDeclaration([string]$text,[long]$line,[string]$ownerClass = '',[string]$ownerParent = '',[bool]$isTrait = $false,[bool]$isInterface = $false) {
            $nullable=$text.StartsWith('?')
            $body=if($nullable){$text.Substring(1)}else{$text}
            $union=$body.Contains('|');$intersection=$body.Contains('&')
            if ($nullable -and ($union -or $intersection -or $body.StartsWith('('))) {
                Throw-PhpLiteralParseError 'syntax error, unexpected token "?"' $line
            }
            if ($intersection -and -not $union) {
                $cleanInter = if ($body.StartsWith('(') -and $body.EndsWith(')')) { $body.Substring(1, $body.Length - 2) } else { $body }
                [void](Assert-PhpIntersectionMembers @($cleanInter -split '&') $line $ownerClass $ownerParent $isTrait $isInterface)
                return
            }
            if (-not $union) {
                $lower = ConvertTo-PhpAsciiLower $body
                if ($lower -ceq 'parent' -and ($isInterface -or ($ownerClass.Length -gt 0 -and -not $isTrait -and $ownerParent.Length -eq 0))) {
                    Throw-PhpStrictCompileError 'Cannot use "parent" when current class scope has no parent' $line
                }
                if ($nullable) {
                    switch -CaseSensitive ($lower) {
                        'mixed' { Throw-PhpTypeDeclarationError 'Type mixed cannot be marked as nullable since mixed already includes null' $line }
                        'null' { Throw-PhpTypeDeclarationError 'null cannot be marked as nullable' $line }
                        'void' { Throw-PhpTypeDeclarationError 'Void can only be used as a standalone type' $line }
                        'never' { Throw-PhpTypeDeclarationError 'never can only be used as a standalone type' $line }
                    }
                }
                return
            }
            $arms = @($body.Split([char]'|'))
            $names=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $interMap=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
            $classConstraintArms=[Collections.Generic.List[object]]::new()
            $bits=[Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
            $hasVoid=$false;$hasNever=$false;$hasIterable=$false
            foreach($arm in $arms){
                if ($arm.StartsWith('(') -and $arm.EndsWith(')')) {
                    $inner = $arm.Substring(1, $arm.Length - 2)
                    $rawInterParts = @($inner -split '&')
                    $iKey = Assert-PhpIntersectionMembers $rawInterParts $line $ownerClass $ownerParent $isTrait $isInterface
                    if ($interMap.ContainsKey($iKey)) {
                        Throw-PhpTypeDeclarationError ('Type ' + $inner + ' is redundant with type ' + $interMap[$iKey]) $line
                    }
                    $interMap[$iKey] = $inner
                    $mSet = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                    foreach ($rp in $rawInterParts) {
                        $rpClean = $rp.Trim().TrimStart('\')
                        $rpLow = ConvertTo-PhpAsciiLower $rpClean
                        if (-not $isTrait -and $ownerClass.Length -gt 0) {
                            if ($rpLow -ceq 'self') { $rpClean = $ownerClass }
                            elseif ($rpLow -ceq 'parent' -and $ownerParent.Length -gt 0) { $rpClean = $ownerParent }
                        }
                        [void]$mSet.Add($rpClean)
                    }
                    [void]$classConstraintArms.Add([pscustomobject]@{ Display = $inner; Members = $mSet })
                    continue
                }
                $part = $arm
                $lower=ConvertTo-PhpAsciiLower $part
                $builtin=$lower-cin@('int','float','string','bool','true','false','null','array','object','callable','iterable','mixed','void','never','static')
                if($lower-ceq'mixed'){Throw-PhpTypeDeclarationError 'Type mixed can only be used as a standalone type' $line}
                if($lower-ceq'void'){$hasVoid=$true}
                if($lower-ceq'never'){$hasNever=$true}
                if ($lower -ceq 'parent' -and ($isInterface -or ($ownerClass.Length -gt 0 -and -not $isTrait -and $ownerParent.Length -eq 0))) {
                    Throw-PhpStrictCompileError 'Cannot use "parent" when current class scope has no parent' $line
                }
                if(-not$builtin){
                    $cmpLower = $lower
                    $dispPart = $part
                    $memberName = $part.Trim().TrimStart('\')
                    if (-not $isTrait -and $ownerClass.Length -gt 0) {
                        if ($lower -ceq 'self') {
                            $cmpLower = ConvertTo-PhpAsciiLower $ownerClass
                            $dispPart = Format-PhpClassDisplayName $ownerClass
                            $memberName = $ownerClass
                        } elseif ($lower -ceq 'parent' -and $ownerParent.Length -gt 0) {
                            $cmpLower = ConvertTo-PhpAsciiLower $ownerParent
                            $dispPart = Format-PhpClassDisplayName $ownerParent
                            $memberName = $ownerParent
                        }
                    }
                    if ($cmpLower -ceq 'traversable' -and $hasIterable) {
                        Throw-PhpTypeDeclarationError 'Duplicate type Traversable is redundant' $line
                    }
                    if(-not$names.Add($cmpLower)){Throw-PhpTypeDeclarationError ('Duplicate type '+$dispPart+' is redundant') $line}
                    $mSet = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
                    [void]$mSet.Add($memberName)
                    [void]$classConstraintArms.Add([pscustomobject]@{ Display = $dispPart; Members = $mSet })
                    continue
                }
                if ($lower -ceq 'iterable') {
                    if ($names.Contains('traversable')) {
                        Throw-PhpTypeDeclarationError 'Duplicate type Traversable is redundant' $line
                    }
                    $hasIterable = $true
                }
                $newBits=if($lower-ceq'bool'){@('true','false')}elseif($lower-ceq'iterable'){@('array')}else{@($lower)}
                $overlap=@($newBits|Where-Object{$bits.Contains($_)})
                if($overlap.Count-gt0){
                    $display=if($overlap.Count-eq2-and$overlap-contains'true'-and$overlap-contains'false'){'bool'}else{$overlap[0]}
                    Throw-PhpTypeDeclarationError ('Duplicate type '+$display+' is redundant') $line
                }
                if(($lower-ceq'true'-and$bits.Contains('false'))-or($lower-ceq'false'-and$bits.Contains('true'))){
                    Throw-PhpTypeDeclarationError 'Type contains both true and false, bool must be used instead' $line
                }
                foreach($bit in $newBits){[void]$bits.Add($bit)}
            }
            if($hasVoid){Throw-PhpTypeDeclarationError 'Void can only be used as a standalone type' $line}
            if($hasNever){Throw-PhpTypeDeclarationError 'never can only be used as a standalone type' $line}
            if ($bits.Contains('object') -and ($names.Count -gt 0 -or $interMap.Count -gt 0 -or $bits.Contains('static'))) {
                Throw-PhpTypeDeclarationError ('Type ' + (Get-PhpDeclaredTypeDisplay $text) + ' contains both object and a class type, which is redundant') $line
            }
            for ($ai = 0; $ai -lt $classConstraintArms.Count; $ai++) {
                for ($aj = $ai + 1; $aj -lt $classConstraintArms.Count; $aj++) {
                    $c1 = $classConstraintArms[$ai]
                    $c2 = $classConstraintArms[$aj]
                    if ($c1.Members.Count -gt $c2.Members.Count -and $c2.Members.IsSubsetOf($c1.Members)) {
                        Throw-PhpTypeDeclarationError ('Type ' + $c1.Display + ' is redundant as it is more restrictive than type ' + $c2.Display) $line
                    }
                    if ($c2.Members.Count -gt $c1.Members.Count -and $c1.Members.IsSubsetOf($c2.Members)) {
                        Throw-PhpTypeDeclarationError ('Type ' + $c2.Display + ' is redundant as it is more restrictive than type ' + $c1.Display) $line
                    }
                }
            }
        }

        function Read-PhpTypeAnnotation([string]$expectedAfter = '') {
            $compilerTypePosition=[long]$state.Pos
            $typeLine=[long]$state.TokenLines[$state.Pos]
            $first = Peek-Token
            $prefix = ''
            if ($first -ceq '?') {
                [void](Next-Token)
                $prefix = '?'
                $first = Peek-Token
            }
            $readInterGroup = {
                Expect-Token '('
                if ($prefix.Length -gt 0) {
                    Throw-PhpLiteralParseError 'syntax error, unexpected token "("' $typeLine
                }
                $gFirst = Next-Token
                if ($gFirst -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                    Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $gFirst + '"') $typeLine
                }
                $gText = $gFirst
                $gCount = 1
                while ((Peek-Token) -ceq '&') {
                    [void](Next-Token)
                    $gPart = Next-Token
                    if ($gPart -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                        Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $gPart + '"') $typeLine
                    }
                    $gText += '&' + $gPart
                    $gCount++
                }
                if ($gCount -lt 2) {
                    $tokCloseErr = Peek-Token
                    $closeExpSuffix = if ($tokCloseErr -ceq ')') { ', expecting token "&"' } else { '' }
                    Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $tokCloseErr + '"' + $closeExpSuffix) $typeLine
                }
                Expect-Token ')'
                return ('(' + $gText + ')')
            }
            $sawParenGroup = $false
            $sawUnionPipe = $false
            $sawPlainAmp = $false
            if ($first -ceq '(') {
                $typeText = (& $readInterGroup)
                $sawParenGroup = $true
            } else {
                if ($first -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                    throw 'ALL PHP: Expected type name'
                }
                $typeText = $prefix + (Next-Token)
            }
            while ((Peek-Token) -in @('|','&')) {
                $separator = Peek-Token
                if ($separator -ceq '&') {
                    $ampLine = [long]$state.TokenLines[$state.Pos]
                    if ($state.Pos + 1 -ge $state.Tokens.Count) { break }
                    $nextAmpTok = $state.Tokens[$state.Pos + 1]
                    if ($nextAmpTok -ceq '#[') {
                        if ($sawUnionPipe -or $sawParenGroup -or $prefix.Length -gt 0) {
                            $expSuffix = if ($expectedAfter.Length -gt 0) { ', expecting ' + $expectedAfter } else { '' }
                            Throw-PhpLiteralParseError ('syntax error, unexpected token "&"' + $expSuffix) $ampLine
                        }
                        Throw-PhpLiteralParseError 'syntax error, unexpected token "#["' ([long]$state.TokenLines[$state.Pos + 1])
                    }
                    if ($nextAmpTok -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                        break
                    }
                    if ($sawUnionPipe -or $sawParenGroup -or $prefix.Length -gt 0) {
                        $expSuffix = if ($expectedAfter.Length -gt 0) { ', expecting ' + $expectedAfter } else { '' }
                        Throw-PhpLiteralParseError ('syntax error, unexpected token "&"' + $expSuffix) $ampLine
                    }
                    $sawPlainAmp = $true
                    [void](Next-Token)
                    $part = Next-Token
                    $typeText += '&' + $part
                } else {
                    if ($sawPlainAmp -or $prefix.Length -gt 0) {
                        $expSuffixP = if ($expectedAfter.Length -gt 0) { ', expecting ' + $expectedAfter } else { '' }
                        Throw-PhpLiteralParseError ('syntax error, unexpected token "|"' + $expSuffixP) ([long]$state.TokenLines[$state.Pos])
                    }
                    $sawUnionPipe = $true
                    [void](Next-Token)
                    if ((Peek-Token) -ceq '(') {
                        $typeText += '|' + (& $readInterGroup)
                        $sawParenGroup = $true
                    } else {
                        $part = Next-Token
                        if ($part -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                            Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $part + '"') ([long]$state.TokenLines[$state.Pos - 1])
                        }
                        $typeText += '|' + $part
                    }
                }
            }
            if ($sawParenGroup -and -not $sawUnionPipe) {
                Throw-PhpLiteralParseError ('syntax error, unexpected token "' + (Peek-Token) + '"') $typeLine
            }
            if (-not $state.ParsingInternalPrelude) {
                Register-PhpParameterTypeCompileEvent $typeText $typeLine $compilerTypePosition
            }
            return $typeText
        }
        function Read-Parameters([bool]$allowPromotion = $false) {
            Expect-Token '('
            $parameters = [System.Collections.Generic.List[object]]::new()
            $seenParamNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            $sawVariadic = $false
            if ((Peek-Token) -cne ')') {
                while ($true) {
                    if ($sawVariadic) { Throw-PhpStrictCompileError 'Only the last parameter can be variadic' ([long]$state.TokenLines[$state.Pos]) 'ALL PHP: Variadic parameter must be last' }
                    $fastPTok = Peek-Token
                    if ($fastPTok.Length -ge 2 -and $fastPTok[0] -ceq [char]'$' -and $fastPTok -cne '$this' -and ($state.Pos + 1) -lt $state.Tokens.Count) {
                        $nextAfterParam = $state.Tokens[$state.Pos + 1]
                        if (($nextAfterParam -ceq ',' -or $nextAfterParam -ceq ')') -and $fastPTok -cmatch '^\$[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                            $pLine = [long]$state.TokenLines[$state.Pos]
                            $pPos = [long]$state.Pos
                            $pRawName = $fastPTok.Substring(1)
                            if (-not $seenParamNames.Add($pRawName)) {
                                Throw-PhpStrictCompileError ('Redefinition of parameter $' + $pRawName) $pLine 'ALL PHP: Duplicate function parameter'
                            }
                            [void]$parameters.Add([pscustomobject]@{
                                Name=$pRawName; Default=$null; Variadic=$false; DefinitionLine=$pLine; CompilerPosition=$pPos
                                ByRef=$false; TypeName=''; Promoted=$false; Visibility=''; SetVisibility=''; Readonly=$false; Final=$false
                                GetHook=$null; SetHook=$null; HookBacked=$false; HasHooks=$false; Attributes=@()
                            })
                            $state.Pos++
                            if ($nextAfterParam -ceq ',') {
                                $state.Pos++
                                if ((Peek-Token) -ceq ')') { break }
                                if ($isCli -and (Peek-Token) -ceq ',') {
                                    Throw-PhpLiteralParseError 'syntax error, unexpected token ",", expecting ")"' ([long]$state.TokenLines[$state.Pos])
                                }
                                continue
                            }
                            break
                        }
                    }
                    $paramAttrs = @()
                    if ((Peek-Token) -ceq '#[') { $paramAttrs = Read-PhpAttributes }
                    $phpStrictParameterLine=[long]$state.TokenLines[$state.Pos]
                    $visibility = ''
                    $setVisibility = ''
                    $promotedReadonly = $false
                    $promotedFinal = $false
                    while ((Peek-Token) -imatch '^(?:public|protected|private)(?:\(set\))?$|^readonly$|^final$|^static$|^abstract$') {
                        $modLine = [long]$state.TokenLines[$state.Pos]
                        $rawMod = Next-Token
                        $modifier = $rawMod.ToLowerInvariant()
                        if ($modifier -eq 'static') {
                            Throw-PhpStrictCompileError 'Cannot use the static modifier on a parameter' $modLine
                        } elseif ($modifier -eq 'abstract') {
                            Throw-PhpStrictCompileError 'Cannot use the abstract modifier on a parameter' $modLine
                        } elseif ($modifier -eq 'readonly') {
                            if ($promotedReadonly) { throw 'ALL PHP: Duplicate readonly parameter modifier' }
                            $promotedReadonly=$true
                        } elseif ($modifier -eq 'final') {
                            if ($promotedFinal) { throw 'ALL PHP: Duplicate final parameter modifier' }
                            $promotedFinal=$true
                        } elseif ($modifier.EndsWith('(set)')) {
                            $baseSetVis = $modifier.Substring(0, $modifier.IndexOf('('))
                            if (-not [string]::IsNullOrEmpty($setVisibility)) {
                                throw 'ALL PHP: Conflicting promoted parameter set visibility'
                            }
                            $setVisibility = $baseSetVis
                        } elseif (-not [string]::IsNullOrEmpty($visibility)) {
                            throw 'ALL PHP: Duplicate promoted parameter visibility'
                        } else { $visibility=$modifier }
                    }
                    if (($promotedReadonly -or $promotedFinal -or -not [string]::IsNullOrEmpty($setVisibility)) -and [string]::IsNullOrEmpty($visibility)) {
                        $visibility='public'
                    }
                    $typeName = ''
                    if (Test-PhpStartsTypeAnnotation) {
                        $typeName=Read-PhpTypeAnnotation 'variable'
                    }
                    $byRef = $false
                    if ((Peek-Token) -ceq '&') {
                        $byRef = $true
                        [void](Next-Token)
                    }
                    $variadic = $false
                    if ((Peek-Token) -ceq '...') {
                        $variadic = $true
                        $sawVariadic = $true
                        [void](Next-Token)
                    }
                    $compilerParameterPosition=[long]$state.Pos
                    $param = Next-Token
                    if ($param -cnotmatch '^\$[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$') {
                        throw "ALL PHP: Expected parameter, got '$param'"
                    }
                    if ($param -ceq '$this') {
                        Throw-PhpStrictCompileError 'Cannot use $this as parameter' $phpStrictParameterLine 'ALL PHP: Cannot use $this as parameter'
                    }
                    if (-not [string]::IsNullOrEmpty($visibility) -and
                        [string]::IsNullOrEmpty($typeName) -and $promotedReadonly -and
                        [string]::IsNullOrEmpty($setVisibility) -and -not $isCli -and -not $PhpDiagnostics) {
                        throw 'ALL PHP: Promoted readonly property must have a type'
                    }
                    if ((-not [string]::IsNullOrEmpty($visibility) -or -not [string]::IsNullOrEmpty($setVisibility)) -and $variadic) {
                        Throw-PhpStrictCompileError 'Cannot declare variadic promoted property' $phpStrictParameterLine 'ALL PHP: Promoted property cannot be variadic'
                    }
                    $default = $null
                    if ((Peek-Token) -ceq '=') {
                        if ($variadic) { Throw-PhpStrictCompileError 'Variadic parameter cannot have a default value' ([long]$state.TokenLines[$state.Pos]) 'ALL PHP: Variadic parameters cannot have defaults' }
                        [void](Next-Token)
                        $defLine = [long]$state.TokenLines[$state.Pos]
                        $default = Read-PhpConstExpr
                        Assert-PhpConstantExpression $default $defLine
                    }
                    $prmGetHook = $null
                    $prmSetHook = $null
                    $prmHookBacked = $false
                    $prmHasHooks = $false
                    if ($allowPromotion -and (Peek-Token) -ceq '{') {
                        if ([string]::IsNullOrEmpty($visibility)) { $visibility = 'public' }
                        $prmOwner = if (-not [string]::IsNullOrEmpty([string]$state.ParseClassName)) { [string]$state.ParseClassName } else { '' }
                        $prmHkRes = Read-PhpPropertyHooksBlock $prmOwner ($param.Substring(1)) $phpStrictParameterLine $visibility $false $false $false $false $false
                        $prmGetHook = $prmHkRes.GetHook
                        $prmSetHook = $prmHkRes.SetHook
                        $prmHookBacked = $prmHkRes.HookBacked
                        $prmHasHooks = $true
                    }
                    $pRawName = $param.Substring(1)
                    if (-not $seenParamNames.Add($pRawName)) {
                        Throw-PhpStrictCompileError ('Redefinition of parameter $' + $pRawName) $phpStrictParameterLine 'ALL PHP: Duplicate function parameter'
                    }
                    $isPromotedParam = (-not [string]::IsNullOrEmpty($visibility) -or -not [string]::IsNullOrEmpty($setVisibility))
                    Assert-PhpBuiltinAttributeTargets $paramAttrs $(if ($isPromotedParam) { 'promoted_parameter' } else { 'parameter' })
                    [void]$parameters.Add([pscustomobject]@{
                        Name=$pRawName; Default=$default; Variadic=$variadic; DefinitionLine=$phpStrictParameterLine; CompilerPosition=$compilerParameterPosition
                        ByRef=$byRef; TypeName=$typeName
                        Promoted=(-not [string]::IsNullOrEmpty($visibility) -or -not [string]::IsNullOrEmpty($setVisibility))
                        Visibility=$visibility; SetVisibility=$setVisibility; Readonly=$promotedReadonly; Final=$promotedFinal
                        GetHook=$prmGetHook; SetHook=$prmSetHook; HookBacked=$prmHookBacked; HasHooks=$prmHasHooks
                        Attributes=$paramAttrs
                    })
                    if ((Peek-Token) -cne ',') { break }
                    [void](Next-Token)
                    if ((Peek-Token) -ceq ')') { break }
                    if ($isCli -and (Peek-Token) -ceq ',') {
                        Throw-PhpLiteralParseError 'syntax error, unexpected token ",", expecting ")"' ([long]$state.TokenLines[$state.Pos])
                    }
                }
            }
            Expect-Token ')'
            return ,($parameters.ToArray())
        }
        function Read-Function([bool]$declarationOnly = $false, [bool]$allowPromotion = $false, [string]$interfaceOwner = '', [string]$classOwner = '', [string]$methodVisibility = '') {
            $oldFnParseHookProp = $state.ParseHookPropName
            $oldFnParseHookKind = $state.ParseHookKind
            $oldFnParseReturnByRef = ($state.ContainsKey('ParseReturnByRef') -and [bool]$state['ParseReturnByRef'])
            $oldFnParseDepth = if ($state.ContainsKey('ParserFunctionDepth')) { [long]$state['ParserFunctionDepth'] } else { [long]0 }
            $oldFnFreeDepth = if ($state.ContainsKey('ParserFreeFunctionDepth')) { [int]$state['ParserFreeFunctionDepth'] } else { 0 }
            $oldFnLoopDepth = if ($state.ContainsKey('ParserLoopDepth')) { [int]$state['ParserLoopDepth'] } else { 0 }
            $oldFnClosureDepth = if ($state.ContainsKey('ParserClosureDepth')) { [int]$state['ParserClosureDepth'] } else { 0 }
            $state['ParserFunctionDepth'] = $oldFnParseDepth + 1
            $state['ParserFreeFunctionDepth'] = if ($classOwner.Length -eq 0 -and $interfaceOwner.Length -eq 0) { $oldFnFreeDepth + 1 } else { 0 }
            $state['ParserLoopDepth'] = 0
            $state['ParserClosureDepth'] = 0
            $state.ParseHookPropName = ''
            $state.ParseHookKind = ''
            try {
            $compilerDefinitionPosition=[long]$state.Pos
            $phpStrictDefinitionLine=[long]$state.TokenLines[$state.Pos]
            Expect-Token 'function'
            $returnByRef=$false
            if ((Peek-Token) -ceq '&') {
                [void](Next-Token)
                $returnByRef=$true
            }
            $state['ParseReturnByRef'] = $returnByRef
            $fnNameLine = [long]$state.TokenLines[$state.Pos]
            $name = Next-Token
            if ($name -cnotmatch '^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*$') {
                throw 'ALL PHP: Expected function name'
            }
            if ($isCli -and $classOwner.Length -eq 0 -and $interfaceOwner.Length -eq 0 -and -not $state.ParsingInternalPrelude) {
                $fnShortLow = ConvertTo-PhpAsciiLower (($name -split '\\')[-1])
                if ($fnShortLow -ceq 'assert') {
                    Throw-PhpStrictCompileError 'Defining a custom assert() function is not allowed, as the function has special semantics' $phpStrictDefinitionLine
                }
                if ($fnShortLow -in @('abstract','and','array','as','break','callable','case','catch','class','clone','const','continue','declare','default','do','echo','else','elseif','empty','enddeclare','endfor','endforeach','endif','endswitch','endwhile','eval','exit','die','extends','final','finally','fn','for','foreach','function','global','goto','if','implements','include','include_once','instanceof','insteadof','interface','isset','list','match','namespace','new','or','print','private','protected','public','require','require_once','return','static','switch','throw','trait','try','unset','use','var','while','xor','yield')) {
                    $tokDispF = if ($fnShortLow -ceq 'die') { 'exit' } else { $fnShortLow }
                    Throw-PhpLiteralParseError ('syntax error, unexpected token "' + $tokDispF + '", expecting "("') $fnNameLine
                }
            }
            $parameters = Read-Parameters $allowPromotion
            foreach ($p in $parameters) {
                if ($p.Promoted) {
                    if ($name -ine '__construct' -or (-not $allowPromotion -and [string]::IsNullOrEmpty($interfaceOwner))) {
                        Throw-PhpStrictCompileError 'Cannot declare promoted property outside a constructor' ([long]$p.DefinitionLine) 'ALL PHP: Only constructor parameters may be promoted'
                    } elseif ($declarationOnly) {
                        Throw-PhpStrictCompileError 'Cannot declare promoted property in an abstract constructor' ([long]$p.DefinitionLine) 'ALL PHP: Promoted properties not allowed in abstract constructors'
                    }
                }
            }
            $returnType=''
            $compilerReturnTypePosition=$null
            if ((Peek-Token) -ceq ':') {
                [void](Next-Token)
                $compilerReturnTypePosition=[long]$state.Pos
                $retExpAfter = if ($declarationOnly) { '";"' } else { '"{"' }
                $returnType=Read-PhpTypeAnnotation $retExpAfter
            }
            if ($isCli -and -not $state.ParsingInternalPrelude -and $returnByRef -and $returnType -ieq 'void') {
                $voidRefDisp = if ($classOwner.Length -gt 0) { (Format-PhpClassDisplayName $classOwner) + '::' + $name } elseif ($interfaceOwner.Length -gt 0) { (Format-PhpClassDisplayName $interfaceOwner) + '::' + $name } else { $name }
                [void]$state.LiteralWarnings.Add([pscustomobject]@{ Level=[long]8192; Message=($voidRefDisp + '(): Returning by reference from a void function is deprecated'); Line=$phpStrictDefinitionLine })
            }
            $body=$null
            $fnEndLine=$phpStrictDefinitionLine
            if ($declarationOnly) {
                if ($classOwner.Length -gt 0 -and $methodVisibility -eq 'private' -and -not [bool]$state['ParseClassIsTrait']) {
                    Throw-PhpStrictCompileError ('Abstract function ' + (Format-PhpClassDisplayName $classOwner) + '::' + $name + '() cannot be declared private') $phpStrictDefinitionLine 'ALL PHP: Abstract methods cannot be private'
                }
                if ((Peek-Token) -ceq '{' -and $interfaceOwner.Length -gt 0) {
                    Throw-PhpStrictCompileError ('Interface function ' + (Format-PhpClassDisplayName $interfaceOwner) + '::' + $name + '() cannot contain body') $phpStrictDefinitionLine 'ALL PHP: Interface method cannot have body'
                }
                if ((Peek-Token) -ceq '{' -and $classOwner.Length -gt 0) {
                    Throw-PhpStrictCompileError ('Abstract function ' + (Format-PhpClassDisplayName $classOwner) + '::' + $name + '() cannot contain body') $phpStrictDefinitionLine 'ALL PHP: Abstract methods cannot contain body'
                }
                Expect-Token ';'
                $fnEndLine = if ($state.Pos - 1 -ge 0 -and $state.Pos - 1 -lt $state.TokenLines.Count) { [long]$state.TokenLines[$state.Pos - 1] } else { $phpStrictDefinitionLine }
            } else {
                if ((Peek-Token) -ceq ';' -and $classOwner.Length -gt 0) {
                    Throw-PhpStrictCompileError ('Non-abstract method ' + (Format-PhpClassDisplayName $classOwner) + '::' + $name + '() must contain body') $phpStrictDefinitionLine
                }
                if ((Peek-Token) -cne '{') { throw 'ALL PHP: Function body must be a block' }
                $body = Read-Statement
                $fnEndLine = if ($state.Pos - 1 -ge 0 -and $state.Pos - 1 -lt $state.TokenLines.Count) { [long]$state.TokenLines[$state.Pos - 1] } else { $phpStrictDefinitionLine }
            }
            $fnDoc = if ($state.ContainsKey('TokenDocs') -and $state.TokenDocs.ContainsKey($compilerDefinitionPosition)) { [string]$state.TokenDocs[$compilerDefinitionPosition] } else { '' }
            return [pscustomobject]@{
                Kind='functiondef'; Name=$name; Params=@($parameters); Body=$body
                Visibility='public'; Static=$false; Owner=$null
                Abstract=$declarationOnly; Final=$false
                ReturnByRef=$returnByRef; ReturnType=$returnType; DefinitionLine=$phpStrictDefinitionLine; EndLine=$fnEndLine; SourcePath=([string]$state.ScriptName); CompilerPosition=$compilerDefinitionPosition; CompilerEndPosition=([long]$state.Pos-1); ReturnTypePosition=$compilerReturnTypePosition
                Attributes=@(); IsGenerator=(Test-PhpContainsYield $body)
                DocComment=$fnDoc
                InAssertArg=($state.ContainsKey('InAssertArgDepth') -and [long]$state['InAssertArgDepth'] -gt 0)
            }
            } finally {
                $state['ParserFunctionDepth'] = $oldFnParseDepth
                $state['ParserFreeFunctionDepth'] = $oldFnFreeDepth
                $state['ParserLoopDepth'] = $oldFnLoopDepth
                $state['ParserClosureDepth'] = $oldFnClosureDepth
                $state.ParseHookPropName = $oldFnParseHookProp
                $state.ParseHookKind = $oldFnParseHookKind
                $state['ParseReturnByRef'] = $oldFnParseReturnByRef
            }
        }

        # Isolated compiler-state transaction primitive. NOT wired into any interpreter.
        # CompileAction must invoke the existing ALL parser in compile-only mode and
        # return a compiled-unit descriptor. It must not run a fresh adapter/engine.
        function Invoke-PhpSourceCompileTransaction {
            param(
                [Parameter(Mandatory=$true)][Collections.IDictionary]$State,
                [Parameter(Mandatory=$true)][AllowEmptyString()][string]$SourceText,
                [Parameter(Mandatory=$true)][string]$DisplayPath,
                [Parameter(Mandatory=$true)][bool]$StartInPhpCode,
                [Parameter(Mandatory=$true)][scriptblock]$CompileAction,
                [Collections.IDictionary]$CliContext=$null
            )
            # Runtime variables, global symbols, refs, arrays, handlers and counters are
            # deliberately absent: this primitive never creates or replaces those tables.
            $fieldNames=@(
                'Tokens','TokenLines','Pos','NamespaceFallbacks','NamespaceLeadingSlash','TokenDocs','InlineHtml','DocStrings',
                'LiteralWarnings','ParsingInternalPrelude','StrictDirectivePrefix',
                'CompiledStrictTypes','ActiveSourceUnit','BuiltinCallPolicy',
                'ScriptName','Line','SourceCompileDescriptor','SourceCompileDiagnostic','ParameterTypeCompileEvents',
                'SourceIsRawBytes','SourceInternalEncoding'
            )
            $saved=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
            foreach($name in $fieldNames) {
                $exists=$State.Contains($name)
                $savedValue=$null
                if($exists){$savedValue=$State[$name]}
                $saved.Add($name,[pscustomobject]@{Exists=$exists;Value=$savedValue})
            }
            $hadCompileError=($null-ne$CliContext-and$CliContext.Contains('CompileError'))
            $oldCompileError=$null
            if($hadCompileError){$oldCompileError=$CliContext['CompileError']}
            try {
                $State['Tokens']=[Collections.Generic.List[string]]::new()
                $State['TokenLines']=[Collections.Generic.List[int]]::new()
                $State['Pos']=0
                $State['NamespaceFallbacks']=[Collections.Generic.Dictionary[int,string]]::new()
                $State['NamespaceLeadingSlash']=[Collections.Generic.HashSet[int]]::new()
                $State['TokenDocs']=[Collections.Generic.Dictionary[int,string]]::new()
                $State['InlineHtml']=[Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
                $State['DocStrings']=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
                $State['LiteralWarnings']=[Collections.Generic.List[object]]::new()
                $State['ParsingInternalPrelude']=$false
                $State['StrictDirectivePrefix']=$null
                $State['CompiledStrictTypes']=$false
                $State['SourceCompileDiagnostic']=$null
                $State['ParameterTypeCompileEvents']=[Collections.Generic.List[object]]::new()
                $State['ActiveSourceUnit']=$null
                $State['BuiltinCallPolicy']=$null
                $State['ScriptName']=$DisplayPath
                $State['Line']=[long]0
                $State['SourceCompileDescriptor']=[pscustomobject]@{
                    DisplayPath=$DisplayPath;StartInPhpCode=$StartInPhpCode
                }
                if (-not $State.Contains('SourceIsRawBytes')) { $State['SourceIsRawBytes'] = $false }
                if (-not $State.Contains('SourceInternalEncoding')) { $State['SourceInternalEncoding'] = $null }
                if($null-ne$CliContext){$CliContext.Remove('CompileError')}
                # The action receives text already decoded by an explicit source-byte
                # boundary. Raw SourceBytes/path operands belong in its returned unit.
                & $CompileAction $SourceText $StartInPhpCode
            } catch {
                if($null-ne$State-and$State.Contains('LiteralWarnings')-and$null-ne$State['LiteralWarnings']-and$State['LiteralWarnings'].Count-gt0) {
                    $_.Exception.Data['PhpCompileLiteralWarnings']=@($State['LiteralWarnings'].ToArray())
                }
                if($null-ne$CliContext-and$CliContext.Contains('CompileError')) {
                    $_.Exception.Data['PhpNestedCompileError']=$CliContext['CompileError']
                }
                throw
            } finally {
                foreach($name in $fieldNames) {
                    if($saved[$name].Exists){$State[$name]=$saved[$name].Value}
                    else{$State.Remove($name)}
                }
                if($null-ne$CliContext) {
                    if($hadCompileError){$CliContext['CompileError']=$oldCompileError}
                    else{$CliContext.Remove('CompileError')}
                }
            }
        }

# Existing evaluator only. No recursive adapter.Run, external PHP, or alternate runtime.
        function Throw-PhpSourceUnsupported([string]$capability) {
            $error=[Exception]::new('ALL PHP: Source loader capability not implemented: '+$capability)
            $error.Data['AllPhpSourceUnsupported']=$capability
            throw $error
        }
        function Get-PhpSourceIncludePath {
            if($state.Ini.ContainsKey('include_path')){return (Get-PhpHostText (To-PhpBytes $state.Ini['include_path']))}
            if([IO.Path]::PathSeparator-ceq';'){return '.;C:\php\pear'}
            return '.:/usr/local/lib/php'
        }
        function Add-PhpIncludedSource([string]$identity) {
            if($state.SourceFilesSet.Add($identity)){[void]$state.SourceFilesList.Add($identity)}
        }
        function Get-PhpSourceDirectory([string]$displayPath) {
            $directory=[IO.Path]::GetDirectoryName($displayPath)
            if([string]::IsNullOrEmpty($directory)){return $null}
            return $directory
        }
        function Resolve-PhpLocalSourcePath([string]$operand) {
            if($operand.IndexOf([char]0)-ge0){Throw-PhpSourceUnsupported 'NUL filename diagnostic and native path contract'}
            if($operand-match'^[A-Za-z][A-Za-z0-9+.-]*://'){Throw-PhpSourceUnsupported 'stream/wrapper source resolution'}
            if($operand.Length-eq0){Throw-PhpSourceUnsupported 'empty filename error contract'}
            $candidates=[Collections.Generic.List[string]]::new()
            $explicit=([IO.Path]::IsPathRooted($operand)-or$operand.StartsWith('./')-or$operand.StartsWith('../')-or$operand.StartsWith('.\')-or$operand.StartsWith('..\'))
            if($explicit){[void]$candidates.Add($operand)}
            else {
                $incRaw = Get-PhpSourceIncludePath
                $rawEntries = $incRaw.Split([IO.Path]::PathSeparator)
                $expandedEntries = [Collections.Generic.List[string]]::new()
                foreach ($re in $rawEntries) {
                    if ($re -cmatch '^[A-Za-z][A-Za-z0-9+.-]*://.*:[A-Za-z][A-Za-z0-9+.-]*://') {
                        foreach ($sp in ([regex]::Split($re, ':(?=[A-Za-z][A-Za-z0-9+.-]*://)'))) {
                            [void]$expandedEntries.Add($sp)
                        }
                    } else {
                        [void]$expandedEntries.Add($re)
                    }
                }
                foreach ($entry in $expandedEntries) {
                    if ($entry -cmatch '^([A-Za-z][A-Za-z0-9+.-]*)://') {
                        $entryScheme = $Matches[1]
                        if ($state.ContainsKey('StreamWrappers') -and $state['StreamWrappers'].ContainsKey($entryScheme)) {
                            $swCls = [string]$state['StreamWrappers'][$entryScheme]
                            $probeUrl = $entry.TrimEnd('/') + '/' + $operand.TrimStart('/')
                            if ($null -ne (Find-OptionalPhpMethod $swCls 'url_stat')) {
                                $wObj = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name=$swCls; Args=@() })
                                $statRes = Invoke-PhpMethod $wObj 'url_stat' @((To-PhpBytes $probeUrl), [long]2)
                                if ($null -ne $statRes -and (-not ($statRes -is [bool] -and -not $statRes))) {
                                    return $probeUrl
                                }
                            }
                            continue
                        }
                        Throw-PhpSourceUnsupported 'stream/wrapper include_path entry'
                    }
                    $basePath=if($entry.Length-eq0){[Environment]::CurrentDirectory}else{$entry}
                    [void]$candidates.Add([IO.Path]::Combine($basePath,$operand))
                }
                $executingDirectory=Get-PhpSourceDirectory $state.ScriptName
                if(-not[string]::IsNullOrEmpty($executingDirectory)){[void]$candidates.Add([IO.Path]::Combine($executingDirectory,$operand))}
            }
            foreach($candidate in $candidates) {
                $path=[IO.Path]::GetFullPath($candidate)
                if([IO.Directory]::Exists($path)){Throw-PhpSourceUnsupported 'directory source stream contract'}
                if([IO.File]::Exists($path)) {
                    $attributes=[IO.File]::GetAttributes($path)
                    if(($attributes-band[IO.FileAttributes]::ReparsePoint)-ne0){Throw-PhpSourceUnsupported 'symlink/reparse opened-path identity'}
                    # Dot segments are normalized. Native realpath case, junction,
                    # hardlink and wrapper identities remain separate requirements.
                    return $path
                }
            }
            return $null
        }
        function Convert-PhpSourceBytesForMultibyte([byte[]]$rawBytes) {
            if ($null -eq $rawBytes -or $rawBytes.Length -eq 0) {
                return [pscustomobject]@{ Text = ''; IsRaw = $false; InternalEnc = $null }
            }
            $mbOnRaw = if ($state.Ini.ContainsKey('zend.multibyte')) { ([string]$state.Ini['zend.multibyte']).Trim().ToLowerInvariant() } else { '0' }
            $mbOn = ($mbOnRaw -notin @('0','false','off','no',''))
            $intEnc = $null
            if ($mbOn -and ('AllPhp.MbstringCore.MbOps' -as [type])) {
                foreach ($ik in @('internal_encoding','mbstring.internal_encoding')) {
                    if ($state.Ini.ContainsKey($ik) -and -not [string]::IsNullOrWhiteSpace([string]$state.Ini[$ik])) {
                        $candI = [AllPhp.MbstringCore.MbOps]::ResolveCanonicalEncoding([string]$state.Ini[$ik])
                        if ($null -ne $candI) { $intEnc = $candI; break }
                    }
                }
                $scrEnc = $null
                $asciiHead = [System.Text.Encoding]::ASCII.GetString($rawBytes, 0, [Math]::Min(512, $rawBytes.Length))
                if ($asciiHead -imatch 'declare\s*\(\s*encoding\s*=\s*["'']([A-Za-z0-9_.:-]+)["'']\s*\)') {
                    $declCand = [AllPhp.MbstringCore.MbOps]::ResolveCanonicalEncoding($Matches[1])
                    if ($null -ne $declCand) { $scrEnc = $declCand }
                }
                if ($null -eq $scrEnc) {
                    foreach ($sk in @('zend.script_encoding','mbstring.script_encoding')) {
                        if ($state.Ini.ContainsKey($sk) -and -not [string]::IsNullOrWhiteSpace([string]$state.Ini[$sk])) {
                            $candS = [AllPhp.MbstringCore.MbOps]::ResolveCanonicalEncoding([string]$state.Ini[$sk])
                            if ($null -ne $candS) { $scrEnc = $candS; break }
                        }
                    }
                }
                if ($null -ne $scrEnc -and $scrEnc -cne 'UTF-8') {
                    $conv = [AllPhp.MbstringCore.MbOps]::ConvertEncoding($rawBytes, 'UTF-8', $scrEnc, 3, 0x3F)
                    if ($null -ne $conv -and $null -ne $conv.Bytes) {
                        return [pscustomobject]@{ Text = [System.Text.Encoding]::UTF8.GetString($conv.Bytes); IsRaw = $false; InternalEnc = $(if ($null -ne $intEnc) { $intEnc } else { $scrEnc }) }
                    }
                }
            }
            $tmpBytes = [AllPhp.ByteValues.PhpBytes]::FromBytes($rawBytes)
            $u8Text = $null
            if ($tmpBytes.TryDecodeUtf8([ref]$u8Text)) {
                return [pscustomobject]@{ Text = $u8Text; IsRaw = $false; InternalEnc = $intEnc }
            }
            $rawText = [System.Text.Encoding]::GetEncoding(28591).GetString($rawBytes)
            return [pscustomobject]@{ Text = $rawText; IsRaw = $true; InternalEnc = $null }
        }
        function Read-PhpLoadedSource([string]$path) {
            try {$raw=[IO.File]::ReadAllBytes($path)}
            catch [UnauthorizedAccessException] {Throw-PhpSourceUnsupported 'permission/open error diagnostic contract'}
            catch [IO.IOException] {Throw-PhpSourceUnsupported 'filesystem read error diagnostic contract'}
            $bytes=[AllPhp.ByteValues.PhpBytes]::FromBytes($raw)
            $dec = Convert-PhpSourceBytesForMultibyte $raw
            return [pscustomobject]@{Bytes=$bytes;Text=$dec.Text;PhysicalPath=$path;IsRawByteSource=[bool]$dec.IsRaw;SourceInternalEncoding=$dec.InternalEnc}
        }
        function Enter-PhpSourceUnitContext($unit) {
            $saved=[pscustomobject]@{
                ScriptName=$state.ScriptName;Line=$state.Line;ActiveSourceUnit=$state.ActiveSourceUnit
                BuiltinCallPolicy=$state.BuiltinCallPolicy;LoadedUnitBody=$state.LoadedUnitBody
                CompilerFields=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
            }
            foreach($name in @('Tokens','TokenLines','Pos','NamespaceFallbacks','NamespaceLeadingSlash','TokenDocs','InlineHtml','DocStrings','LiteralWarnings','StrictDirectivePrefix','CompiledStrictTypes','ParsingInternalPrelude','SourceIsRawBytes','SourceInternalEncoding')) {
                $saved.CompilerFields.Add($name,$state[$name])
            }
            if(-not[object]::ReferenceEquals($unit,$state.InternalSourceUnit)) {
                $state.ScriptName=[string]$unit.SourcePath
                if($state.SourceUnitArtifacts.ContainsKey($unit)) {
                    $artifacts=$state.SourceUnitArtifacts[$unit]
                    foreach($name in @('Tokens','TokenLines','NamespaceFallbacks','TokenDocs','InlineHtml','DocStrings','LiteralWarnings','StrictDirectivePrefix','CompiledStrictTypes','ParsingInternalPrelude')){$state[$name]=$artifacts.$name}
                    if($artifacts.PSObject.Properties['NamespaceLeadingSlash'] -and $null -ne $artifacts.NamespaceLeadingSlash){
                        $state['NamespaceLeadingSlash']=$artifacts.NamespaceLeadingSlash
                    } else {
                        $state['NamespaceLeadingSlash']=[System.Collections.Generic.HashSet[int]]::new()
                    }
                    $state['SourceIsRawBytes']=if($artifacts.PSObject.Properties['SourceIsRawBytes']){[bool]$artifacts.SourceIsRawBytes}else{$false}
                    if($artifacts.PSObject.Properties['SourceInternalEncoding'] -and $null -ne $artifacts.SourceInternalEncoding){$state['SourceInternalEncoding']=$artifacts.SourceInternalEncoding}
                    $state.Pos=$artifacts.Position
                }
            }
            $state.ActiveSourceUnit=$unit;$state.BuiltinCallPolicy=$null;$state.LoadedUnitBody=$false
            return $saved
        }
        function Exit-PhpSourceUnitContext($saved) {
            foreach($name in $saved.CompilerFields.Keys){$state[$name]=$saved.CompilerFields[$name]}
            $state.ScriptName=$saved.ScriptName;$state.Line=$saved.Line
            $state.ActiveSourceUnit=$saved.ActiveSourceUnit;$state.BuiltinCallPolicy=$saved.BuiltinCallPolicy
            $state.LoadedUnitBody=$saved.LoadedUnitBody
        }
        function Get-PhpBracketSyntaxDiagnostic($tokens, $tokenLines) {
            if ($null -eq $tokens -or $tokens.Count -eq 0) { return $null }
            $stack = [Collections.Generic.Stack[object]]::new()
            $pairMap = @{ '('=')'; '['=']'; '{'='}' }
            for ($ti = 0; $ti -lt $tokens.Count; $ti++) {
                $tok = [string]$tokens[$ti]
                $tLine = if ($null -ne $tokenLines -and $ti -lt $tokenLines.Count) { [long]$tokenLines[$ti] } else { [long]1 }
                if ($tok -ceq '(EOF)') {
                    if ($stack.Count -gt 0) {
                        $top = $stack.Peek()
                        $msg = if ($tLine -ne $top.Line) { "Unclosed '$($top.Char)' on line $($top.Line)" } else { "Unclosed '$($top.Char)'" }
                        return [pscustomobject]@{ Message=$msg; Line=$tLine }
                    }
                    break
                }
                if ($tok -ceq '#[') {
                    $stack.Push([pscustomobject]@{ Char='['; Line=$tLine })
                } elseif ($tok -cin @('(','[','{')) {
                    $stack.Push([pscustomobject]@{ Char=$tok; Line=$tLine })
                } elseif ($tok -cin @(')',']','}')) {
                    if ($stack.Count -eq 0) {
                        return [pscustomobject]@{ Message=("Unmatched '" + $tok + "'"); Line=$tLine }
                    }
                    $top = $stack.Peek()
                    if ($pairMap[$top.Char] -cne $tok) {
                        $msg = if ($tLine -ne $top.Line) {
                            "Unclosed '$($top.Char)' on line $($top.Line) does not match '$tok'"
                        } else {
                            "Unclosed '$($top.Char)' does not match '$tok'"
                        }
                        return [pscustomobject]@{ Message=$msg; Line=$tLine }
                    }
                    [void]$stack.Pop()
                }
            }
            return $null
        }
        function Get-PhpNestedParseMessage($compilation) {
            if($null-ne$compilation.CompileError){return [string]$compilation.CompileError.Message}
            $tLines = if ($compilation.PSObject.Properties['FailureTokenLines']) { $compilation.FailureTokenLines } else { $null }
            $bracketDiag = Get-PhpBracketSyntaxDiagnostic $compilation.FailureTokens $tLines
            if ($null -ne $bracketDiag) { return [string]$bracketDiag.Message }
            if($compilation.FailureToken-ceq'(EOF)') {
                return 'syntax error, unexpected end of file'
            }
            return ('syntax error, unexpected token "'+$compilation.FailureToken+'"')
        }
        function Raise-PhpLoadedCompileFailure($compilation) {
            $info=$compilation.CompileError
            $carrier=[string]$compilation.ErrorRecord.Exception.Message
            if($compilation.FailureToken-cne'(EOF)' -and (
               $carrier.StartsWith('ALL PHP: Unsupported',[StringComparison]::Ordinal)-or
               $carrier.Contains(' is not implemented')-or$carrier.Contains(' are not implemented')-or$carrier.Contains('not yet supported'))) {
                # Only treat genuine unimplemented engine capabilities as unsupported; single '>' or delimiter mismatches are syntax errors.
                if (-not ($carrier -ceq "ALL PHP: Unsupported expression starting with '>'" -or
                          $carrier -ceq "ALL PHP: Unsupported expression starting with ')'" -or
                          $carrier -ceq "ALL PHP: Unsupported expression starting with ']'" -or
                          $carrier -ceq "ALL PHP: Unsupported expression starting with '}'")) {
                    Throw-PhpSourceUnsupported ('nested compiler capability: '+$carrier)
                }
            }
            if($null-ne$info-and$info.Type-ceq'CompileError') {
                if ($info.PSObject.Properties['CatchableCompileError'] -and [bool]$info.CatchableCompileError) {
                    Ensure-PhpPrelude
                    $ceObject=Invoke-PhpExpr ([pscustomobject]@{Kind='new';Name='CompileError';Args=@([pscustomobject]@{Kind='literal';Value=(To-PhpBytes ([string]$info.Message))})})
                    $ceObject.Props['file']=To-PhpBytes $info.SourcePath
                    $ceObject.Props['line']=[long]$info.Line
                    Throw-PhpObject $ceObject
                }
                # Official controls: these E_COMPILE_ERROR diagnostics are not
                # catchable merely because a CompileError class exists.
                if($isCli) {
                    $errLineText = 'Fatal error: '+$info.Message+' in '+$info.SourcePath+' on line '+$info.Line+"`n"
                    if ((Test-PhpFatalBacktraceEnabled) -and -not ($info.PSObject.Properties['NoFatalBacktrace'] -and [bool]$info.NoFatalBacktrace)) {
                        $btText = if ($info.PSObject.Properties['StackTrace'] -and -not [string]::IsNullOrEmpty([string]$info.StackTrace)) { [string]$info.StackTrace } else { '#0 {main}' }
                        $errLineText += "Stack trace:`n"+$btText+"`n"
                    }
                    Write-PhpBytes (To-PhpBytes $errLineText) $true
                    $CliContext['ExitCode']=[long]255;$CliContext['Terminated']=$true;$CliContext['TerminationReason']='compile_error'
                    $signal=[Exception]::new('ALL PHP: private CLI loaded compile failure')
                    $signal.Data['AllPhpCliExit']=$cliExitToken;throw $signal
                }
                throw ('ALL PHP: '+$info.Message)
            }
            $tLines = if ($compilation.PSObject.Properties['FailureTokenLines']) { $compilation.FailureTokenLines } else { $null }
            $checkBracketDiag = ($null -eq $info -or ($info.Type -ceq 'ParseError' -and ($info.Message -like 'syntax error, unexpected token *' -or $info.Message -ceq 'syntax error, unexpected end of file')))
            $bracketDiag = if ($checkBracketDiag) { Get-PhpBracketSyntaxDiagnostic $compilation.FailureTokens $tLines } else { $null }
            $message=if ($null -ne $bracketDiag) { [string]$bracketDiag.Message } else { Get-PhpNestedParseMessage $compilation }
            $line=if ($null -ne $bracketDiag) { [long]$bracketDiag.Line } else { [long]$compilation.FailureLine }
            if($null-ne$info){$line=[long]$info.Line}
            Ensure-PhpPrelude
            $object=Invoke-PhpExpr ([pscustomobject]@{Kind='new';Name='ParseError';Args=@([pscustomobject]@{Kind='literal';Value=(To-PhpBytes $message)})})
            $object.Props['file']=To-PhpBytes $compilation.SourcePath
            $object.Props['line']=$line
            Throw-PhpObject $object
        }
        function Invoke-PhpLoadedUnit($compiled,[bool]$isEval,[string]$construct,$sourceArgument) {
            $oldFlow=$state.Flow;$oldReturnByRef=$state.ReturnByRef
            $context=Enter-PhpSourceUnitContext $compiled.SourceUnit
            $state.Flow=@{Returned=$false;ReturnedWithExpr=$false;Value=$null;RefCell=$null;LoopControl=$null;LoopDepth=0}
            $state.ReturnByRef=$false;$state.LoadedUnitBody=$true
            $unitTraceArgs = if (-not $isEval -and $null -ne $compiled.SourceUnit -and -not [string]::IsNullOrEmpty([string]$compiled.SourceUnit.SourcePath)) {
                @((To-PhpBytes ([string]$compiled.SourceUnit.SourcePath)))
            } else { @() }
            [void]$state.CallStack.Add([pscustomobject]@{Name=$construct;Line=$context.Line;SourcePath=$context.ScriptName;Args=$unitTraceArgs})
            try {
                foreach($warning in $compiled.CompileArtifacts.LiteralWarnings) {
                    $state.Line=$warning.Line;Write-PhpDiagnostic $warning.Level $warning.Message
                }
                if (-not $state.PreludeLoaded) {
                    foreach($token in $compiled.CompileArtifacts.Tokens){if($phpPreludeTriggers.Contains($token)){Ensure-PhpPrelude;break}}
                }
                $loadedHoistTypes = [System.Collections.Generic.List[object]]::new()
                foreach($declaration in $compiled.Statements) {
                    if ($declaration.Kind -ceq 'functiondef') {
                        if (Test-PhpRegisteredPublicFunction $declaration.Name) {
                            Throw-PhpRegisteredFunctionRedeclaration $declaration
                        }
                        if ($state.Functions.ContainsKey($declaration.Name)) {
                            Throw-PhpUserFunctionRedeclaration $declaration
                        }
                        $state.Functions[$declaration.Name] = $declaration
                        $declaration | Add-Member -NotePropertyName Hoisted -NotePropertyValue $true -Force
                    } elseif ($declaration.Kind -in @('interfacedef','traitdef','enumdef','classdef')) {
                        [void]$loadedHoistTypes.Add($declaration)
                    }
                }
                if ($loadedHoistTypes.Count -gt 0) {
                    $oldLoadedHoistLine = $state.Line
                    $prevInHoist = ($state.ContainsKey('InTypeHoist') -and [bool]$state['InTypeHoist'])
                    $state['InTypeHoist'] = $true
                    try {
                        $hProg = $true
                        while ($hProg) {
                            $hProg = $false
                            for ($hi = 0; $hi -lt $loadedHoistTypes.Count; $hi++) {
                                $decl = $loadedHoistTypes[$hi]
                                if ($decl.PSObject.Properties['Hoisted'] -and [bool]$decl.Hoisted) { continue }
                                if ($state.Classes.ContainsKey($decl.Name) -or $state.Interfaces.ContainsKey($decl.Name) -or $state.Traits.ContainsKey($decl.Name)) { continue }
                                $depsOk = $true
                                if ($decl.Kind -ceq 'interfacedef') {
                                    foreach ($p in @($decl.Parents)) { if (-not $state.Interfaces.ContainsKey($p)) { $depsOk = $false; break } }
                                } elseif ($decl.Kind -ceq 'traitdef') {
                                    foreach ($t in @($decl.Traits)) {
                                        if (-not $state.Traits.ContainsKey($t) -or (Test-PhpHasAttrName $state.Traits[$t].Attributes 'Deprecated')) { $depsOk = $false; break }
                                    }
                                } elseif ($decl.Kind -ceq 'enumdef') {
                                    foreach ($i in @($decl.Interfaces)) { if (-not $state.Interfaces.ContainsKey($i)) { $depsOk = $false; break } }
                                    if ($depsOk) {
                                        foreach ($t in @($decl.Traits)) {
                                            if (-not $state.Traits.ContainsKey($t) -or (Test-PhpHasAttrName $state.Traits[$t].Attributes 'Deprecated')) { $depsOk = $false; break }
                                        }
                                    }
                                } elseif ($decl.Kind -ceq 'classdef') {
                                    if ($null -ne $decl.Parent -and -not $state.Classes.ContainsKey($decl.Parent)) { $depsOk = $false }
                                    if ($depsOk) { foreach ($i in @($decl.Interfaces)) { if (-not $state.Interfaces.ContainsKey($i)) { $depsOk = $false; break } } }
                                    if ($depsOk) {
                                        foreach ($t in @($decl.Traits)) {
                                            if (-not $state.Traits.ContainsKey($t) -or (Test-PhpHasAttrName $state.Traits[$t].Attributes 'Deprecated')) { $depsOk = $false; break }
                                        }
                                    }
                                    if ($depsOk -and -not [bool]$decl.Abstract) {
                                        foreach ($hoistIfaceName in @($decl.Interfaces)) {
                                            if ($state.Interfaces.ContainsKey($hoistIfaceName)) {
                                                foreach ($ifcH in (Get-PhpInterfaceChain $hoistIfaceName)) {
                                                    if ($ifcH.Name -ieq 'Serializable') { $depsOk = $false; break }
                                                }
                                            }
                                            if (-not $depsOk) { break }
                                        }
                                    }
                                    if ($depsOk -and $null -ne $decl.Parent -and $state.Classes.ContainsKey($decl.Parent)) {
                                        $pHoistMeta = $state.Classes[$decl.Parent]
                                        if ($pHoistMeta.PSObject.Properties['IsInternalPrelude'] -and [bool]$pHoistMeta.IsInternalPrelude) { $depsOk = $false }
                                    }
                                }
                                if (-not $depsOk) { continue }
                                if ($decl.PSObject.Properties['Line'] -and $null -ne $decl.Line -and [long]$decl.Line -gt 0) { $state.Line = [long]$decl.Line }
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
                                    $hProg = $true
                                } catch {
                                    if ($state.ContainsKey('PendingHoistWarnings') -and $null -ne $state['PendingHoistWarnings']) { $state['PendingHoistWarnings'].Clear() }
                                    if ($decl.Kind -in @('classdef','enumdef') -and $state.Classes.ContainsKey($decl.Name)) { [void]$state.Classes.Remove($decl.Name) }
                                    if ($decl.Kind -ceq 'interfacedef' -and $state.Interfaces.ContainsKey($decl.Name)) { [void]$state.Interfaces.Remove($decl.Name) }
                                    if ($decl.Kind -ceq 'traitdef' -and $state.Traits.ContainsKey($decl.Name)) { [void]$state.Traits.Remove($decl.Name) }
                                    if ($null -ne $state.SourceCompileDiagnostic) {
                                        $hasTraitChainLoaded = ($decl.Traits.Count -gt 0)
                                        if (-not $hasTraitChainLoaded -and $decl.Kind -ceq 'classdef' -and $null -ne $decl.Parent -and $state.Classes.ContainsKey($decl.Parent)) {
                                            foreach ($pChL in (Get-PhpClassChain $decl.Parent)) {
                                                if ($pChL.PSObject.Properties['Traits'] -and $null -ne $pChL.Traits -and $pChL.Traits.Count -gt 0) { $hasTraitChainLoaded = $true; break }
                                            }
                                        }
                                        if ($decl.Kind -ceq 'classdef' -and $decl.Interfaces.Count -eq 0 -and -not $hasTraitChainLoaded) { throw }
                                        $state.SourceCompileDiagnostic = $null
                                        if ($isCli -and $CliContext.Contains('CompileError')) { [void]$CliContext.Remove('CompileError') }
                                    }
                                }
                            }
                        }
                    } finally {
                        $state['InTypeHoist'] = $prevInHoist
                        $state.Line = $oldLoadedHoistLine
                    }
                    Resolve-PhpDelayedVarianceObligations $false $null
                }
                Invoke-PhpStatementList $compiled.Statements
                if($state.Flow.Returned){return (Copy-PhpValue $state.Flow.Value)}
                if($isEval){return $null}
                return [long]1
            } finally {
                if($state.CallStack.Count){$state.CallStack.RemoveAt($state.CallStack.Count-1)}
                $state.Flow=$oldFlow;$state.ReturnByRef=$oldReturnByRef
                Exit-PhpSourceUnitContext $context
            }
        }
        function Invoke-PhpSourceConstruct($node) {
            $oldLine=$state.Line
            try {
                $state.Line=[long]$node.Line
                $operand=To-PhpBytes (Invoke-PhpExpr $node.Operand)
                $isEval=($node.Construct-ceq'eval')
                if($isEval) {
                    $decEval = Convert-PhpSourceBytesForMultibyte ($operand.ToArray())
                    $display=$state.ScriptName+'('+$node.Line+") : eval()'d code"
                    $compiled=Compile-PhpNestedSourceUnit $decEval.Text $display $true ([bool]$decEval.IsRaw) $decEval.InternalEnc
                    if(-not$compiled.Succeeded){Raise-PhpLoadedCompileFailure $compiled}
                    $compiled|Add-Member -NotePropertyName RawSourceBytes -NotePropertyValue $operand
                    return (Invoke-PhpLoadedUnit $compiled $true 'eval' $operand)
                }
                $pathText=$null
                if(-not$operand.TryDecodeUtf8([ref]$pathText)){Throw-PhpSourceUnsupported 'raw OS byte filename boundary'}
                $physical = $null
                $streamUrlToOpen = $null
                $streamScheme = $null
                if ($pathText -cmatch '^data:([^,]*),(.*)$') {
                    $allowUrlInc = if ($state.Ini.ContainsKey('allow_url_include')) { [string]$state.Ini['allow_url_include'] } else { '0' }
                    if ($allowUrlInc -iin @('1','on','true','yes')) {
                        $dataMeta = $Matches[1]
                        $dataPayload = $Matches[2]
                        $rawBytes = if ($dataMeta -imatch '(?:^|;)base64(?:;|$)') {
                            [Convert]::FromBase64String($dataPayload)
                        } else {
                            [System.Text.Encoding]::UTF8.GetBytes([System.Uri]::UnescapeDataString($dataPayload))
                        }
                        $dataBytes = [AllPhp.ByteValues.PhpBytes]::FromBytes($rawBytes)
                        $decData = Convert-PhpSourceBytesForMultibyte $rawBytes
                        $compiled = Compile-PhpNestedSourceUnit $decData.Text $pathText $false ([bool]$decData.IsRaw) $decData.InternalEnc
                        if (-not $compiled.Succeeded) { Raise-PhpLoadedCompileFailure $compiled }
                        $compiled | Add-Member -NotePropertyName RawSourceBytes -NotePropertyValue $dataBytes -Force
                        return (Invoke-PhpLoadedUnit $compiled $false $node.Construct $operand)
                    }
                }
                if ($pathText -cmatch '(?i)^php://filter/(.+?)/resource=(.+)$') {
                    $fltSpec = $Matches[1]
                    $fltResPath = $Matches[2]
                    $readFilters = [System.Collections.Generic.List[string]]::new()
                    foreach ($seg in ($fltSpec -split '/')) {
                        if ($seg -cmatch '(?i)^read=(.+)$') {
                            foreach ($fn in ($Matches[1] -split '\|')) {
                                if ($fn.Length -gt 0) { [void]$readFilters.Add($fn) }
                            }
                        } elseif ($seg -cnotmatch '(?i)^write=' -and $seg.Length -gt 0) {
                            foreach ($fn in ($seg -split '\|')) {
                                if ($fn.Length -gt 0) { [void]$readFilters.Add($fn) }
                            }
                        }
                    }
                    $targetPhysical = Resolve-PhpLocalSourcePath $fltResPath
                    if ($null -ne $targetPhysical -and [IO.File]::Exists($targetPhysical)) {
                        $curBytes = [IO.File]::ReadAllBytes($targetPhysical)
                        $pathSetting = Get-PhpSourceIncludePath
                        $incFrame = [pscustomobject]@{Name=$node.Construct;Line=$state.Line;SourcePath=$state.ScriptName;Args=@()}
                        $fltStream = [pscustomobject]@{
                            PhpType='object'; Id=[long]0; ResourceId=(New-PhpResourceId); Class='stream'
                            Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                            IsPhpResource=$true; StreamPath=$targetPhysical; StreamPos=[long]$curBytes.Length; StreamDataBytes=$curBytes
                        }
                        $filterFailed = $false
                        foreach ($fName in $readFilters) {
                            if ($state.ContainsKey('StreamFilters') -and $null -ne $state['StreamFilters'] -and $state['StreamFilters'].ContainsKey($fName)) {
                                $fltCls = [string]$state['StreamFilters'][$fName]
                                $fltObj = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name=$fltCls; Args=@() })
                                $fltObj.Props['filtername'] = To-PhpBytes $fName
                                $fltObj.Props['params'] = $null
                                $fltObj.Props['stream'] = $fltStream
                                $createdOk = $true
                                if ($null -ne (Find-OptionalPhpMethod $fltCls 'onCreate')) {
                                    $createdOk = Is-Truthy (Invoke-PhpMethod $fltObj 'onCreate' @())
                                }
                                if (-not $createdOk) {
                                    $filterFailed = $true
                                    break
                                }
                                try {
                                    $inB = [pscustomobject]@{ PhpType='object'; Class='stream_bucket_brigade'; IsPhpResource=$true; Buckets=[System.Collections.Generic.Queue[object]]::new() }
                                    if ($curBytes.Length -gt 0) {
                                        $bProps = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
                                        $bProps['bucket'] = $null
                                        $bProps['data'] = [AllPhp.ByteValues.PhpBytes]::FromBytes($curBytes)
                                        $bProps['datalen'] = [long]$curBytes.Length
                                        $inB.Buckets.Enqueue([pscustomobject]@{ PhpType='object'; Id=(New-PhpObjectId); Class='stdClass'; Props=$bProps })
                                    }
                                    $outB = [pscustomobject]@{ PhpType='object'; Class='stream_bucket_brigade'; IsPhpResource=$true; Buckets=[System.Collections.Generic.Queue[object]]::new() }
                                    $consumedArg = [pscustomobject]@{ PhpType='refargument'; Cell=[pscustomobject]@{ PhpType='refcell'; Value=[long]0 } }
                                    $fltRes = Invoke-PhpMethod $fltObj 'filter' @($inB, $outB, $consumedArg, $false)
                                    $fltCode = To-PhpInt $fltRes
                                    if ($fltCode -eq 0) {
                                        if ($inB.Buckets.Count -gt 0) {
                                            [void]$state.CallStack.Add($incFrame)
                                            try {
                                                Write-PhpDiagnostic 2 ($node.Construct + '(): Unprocessed filter buckets remaining on input brigade')
                                            } finally {
                                                if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                                            }
                                        }
                                        $filterFailed = $true
                                        break
                                    }
                                    $ms = [System.IO.MemoryStream]::new()
                                    try {
                                        while ($outB.Buckets.Count -gt 0) {
                                            $ob = $outB.Buckets.Dequeue()
                                            if ($null -ne $ob -and (Is-PhpObject $ob) -and $ob.Props.ContainsKey('data')) {
                                                $obBytes = (To-PhpBytes $ob.Props['data']).ToArray()
                                                if ($obBytes.Length -gt 0) { $ms.Write($obBytes, 0, $obBytes.Length) }
                                            }
                                        }
                                        if ($fltCode -eq 1) {
                                            $inB2 = [pscustomobject]@{ PhpType='object'; Class='stream_bucket_brigade'; IsPhpResource=$true; Buckets=[System.Collections.Generic.Queue[object]]::new() }
                                            $outB2 = [pscustomobject]@{ PhpType='object'; Class='stream_bucket_brigade'; IsPhpResource=$true; Buckets=[System.Collections.Generic.Queue[object]]::new() }
                                            $consumedArg2 = [pscustomobject]@{ PhpType='refargument'; Cell=[pscustomobject]@{ PhpType='refcell'; Value=[long]0 } }
                                            $fltRes2 = Invoke-PhpMethod $fltObj 'filter' @($inB2, $outB2, $consumedArg2, $true)
                                            $fltCode2 = To-PhpInt $fltRes2
                                            if ($fltCode2 -eq 0) {
                                                if ($inB2.Buckets.Count -gt 0) {
                                                    [void]$state.CallStack.Add($incFrame)
                                                    try {
                                                        Write-PhpDiagnostic 2 ($node.Construct + '(): Unprocessed filter buckets remaining on input brigade')
                                                    } finally {
                                                        if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                                                    }
                                                }
                                                $filterFailed = $true
                                                break
                                            }
                                            while ($outB2.Buckets.Count -gt 0) {
                                                $ob2 = $outB2.Buckets.Dequeue()
                                                if ($null -ne $ob2 -and (Is-PhpObject $ob2) -and $ob2.Props.ContainsKey('data')) {
                                                    $obBytes2 = (To-PhpBytes $ob2.Props['data']).ToArray()
                                                    if ($obBytes2.Length -gt 0) { $ms.Write($obBytes2, 0, $obBytes2.Length) }
                                                }
                                            }
                                        }
                                        $curBytes = $ms.ToArray()
                                    } finally {
                                        $ms.Dispose()
                                    }
                                } finally {
                                    if ($null -ne (Find-OptionalPhpMethod $fltCls 'onClose')) {
                                        try { [void](Invoke-PhpMethod $fltObj 'onClose' @()) } catch {}
                                    }
                                }
                            }
                        }
                        if ($filterFailed) {
                            if ($node.Construct -cin @('require','require_once')) {
                                Throw-PhpError 'Error' ("Failed opening required '" + $pathText + "' (include_path='" + $pathSetting + "')")
                            }
                            [void]$state.CallStack.Add($incFrame)
                            try {
                                Write-PhpDiagnostic 2 ($node.Construct + "(): Failed opening '" + $pathText + "' for inclusion (include_path='" + $pathSetting + "')")
                            } finally {
                                if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                            }
                            return $false
                        }
                        $fltPhpBytes = [AllPhp.ByteValues.PhpBytes]::FromBytes($curBytes)
                        $decFlt = Convert-PhpSourceBytesForMultibyte $curBytes
                        $once = ($node.Construct -cin @('include_once','require_once'))
                        $compiled = Compile-PhpNestedSourceUnit $decFlt.Text $pathText $false ([bool]$decFlt.IsRaw) $decFlt.InternalEnc
                        if (-not $compiled.Succeeded) { Raise-PhpLoadedCompileFailure $compiled }
                        $compiled | Add-Member -NotePropertyName RawSourceBytes -NotePropertyValue $fltPhpBytes -Force
                        return (Invoke-PhpLoadedUnit $compiled $false $node.Construct $operand)
                    }
                }
                if ($pathText -cmatch '^([A-Za-z][A-Za-z0-9+.-]*)://' -and $state.ContainsKey('StreamWrappers') -and $state['StreamWrappers'].ContainsKey($Matches[1])) {
                    $streamUrlToOpen = $pathText
                    $streamScheme = $Matches[1]
                } else {
                    $physical = Resolve-PhpLocalSourcePath $pathText
                    if ($null -ne $physical -and $physical -cmatch '^([A-Za-z][A-Za-z0-9+.-]*)://' -and $state.ContainsKey('StreamWrappers') -and $state['StreamWrappers'].ContainsKey($Matches[1])) {
                        $streamUrlToOpen = $physical
                        $streamScheme = $Matches[1]
                    }
                }
                if ($null -ne $streamUrlToOpen) {
                    $swClass = [string]$state['StreamWrappers'][$streamScheme]
                    $pathSetting = Get-PhpSourceIncludePath
                    $incFrame = [pscustomobject]@{Name=$node.Construct;Line=$state.Line;SourcePath=$state.ScriptName;Args=@()}
                    $wObj = Invoke-PhpExpr ([pscustomobject]@{ Kind='new'; Name=$swClass; Args=@() })
                    $openedPathRef = [pscustomobject]@{ PhpType='refargument'; Cell=[pscustomobject]@{ PhpType='refcell'; Value=$null } }
                    $openRes = Invoke-PhpMethod $wObj 'stream_open' @((To-PhpBytes $streamUrlToOpen), (To-PhpBytes 'rb'), [long]0, $openedPathRef)
                    if (-not (Is-Truthy $openRes)) {
                        [void]$state.CallStack.Add($incFrame)
                        try {
                            Write-PhpDiagnostic 2 ($node.Construct + '(' + $streamUrlToOpen + '): Failed to open stream: "' + $swClass + '::stream_open" call failed')
                        } finally {
                            if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                        }
                        if ($node.Construct -cin @('require','require_once')) {
                            Throw-PhpError 'Error' ("Failed opening required '" + $streamUrlToOpen + "' (include_path='" + $pathSetting + "')")
                        }
                        [void]$state.CallStack.Add($incFrame)
                        try {
                            Write-PhpDiagnostic 2 ($node.Construct + "(): Failed opening '" + $streamUrlToOpen + "' for inclusion (include_path='" + $pathSetting + "')")
                        } finally {
                            if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                        }
                        return $false
                    }
                    if ($null -ne (Find-OptionalPhpMethod $wObj.Class 'stream_set_option') -or $null -ne (Find-OptionalPhpMethod $wObj.Class '__call')) {
                        [void](Invoke-PhpMethod $wObj 'stream_set_option' @([long]3, [long]0, [long]0))
                    }
                    if ($null -ne (Find-OptionalPhpMethod $wObj.Class 'stream_stat') -or $null -ne (Find-OptionalPhpMethod $wObj.Class '__call')) {
                        [void](Invoke-PhpMethod $wObj 'stream_stat' @())
                    }
                    $readRes = Invoke-PhpMethod $wObj 'stream_read' @([long]1048576)
                    $readText = To-PhpText $readRes
                    $once = ($node.Construct -cin @('include_once','require_once'))
                    $compiled = Compile-PhpNestedSourceUnit $readText $streamUrlToOpen $false
                    if (-not $compiled.Succeeded) { Raise-PhpLoadedCompileFailure $compiled }
                    $compiled | Add-Member -NotePropertyName RawSourceBytes -NotePropertyValue (To-PhpBytes $readText)
                    return (Invoke-PhpLoadedUnit $compiled $false $node.Construct $operand)
                }
                if($null-eq$physical) {
                    $pathSetting=Get-PhpSourceIncludePath
                    $incFrame=[pscustomobject]@{Name=$node.Construct;Line=$state.Line;SourcePath=$state.ScriptName;Args=@()}
                    [void]$state.CallStack.Add($incFrame)
                    try {
                        Write-PhpDiagnostic 2 ($node.Construct+'('+$pathText+'): Failed to open stream: No such file or directory')
                    } finally {
                        if($state.CallStack.Count -gt 0){$state.CallStack.RemoveAt($state.CallStack.Count - 1)}
                    }
                    if($node.Construct-cin@('require','require_once')) {Throw-PhpError 'Error' ("Failed opening required '"+$pathText+"' (include_path='"+$pathSetting+"')")}
                    [void]$state.CallStack.Add($incFrame)
                    try {
                        Write-PhpDiagnostic 2 ($node.Construct+"(): Failed opening '"+$pathText+"' for inclusion (include_path='"+$pathSetting+"')")
                    } finally {
                        if($state.CallStack.Count -gt 0){$state.CallStack.RemoveAt($state.CallStack.Count - 1)}
                    }
                    return $false
                }
                $once=($node.Construct-cin@('include_once','require_once'))
                if($once-and$state.SourceFilesSet.Contains($physical)){return $true}
                if($physical.EndsWith('.all',[StringComparison]::OrdinalIgnoreCase)) {
                    Add-PhpIncludedSource $physical
                    $allText=[IO.File]::ReadAllText($physical,[Text.UTF8Encoding]::new($false,$true))
                    $allText=$allText.TrimStart([char]0xFEFF)
                    return (Invoke-PhpPolyglotAllCode $allText $physical)
                }
                $input=Read-PhpLoadedSource $physical
                # Once registration precedes compilation, including ParseError.
                Add-PhpIncludedSource $physical
                if (-not $state.ContainsKey('CompiledIncludeCache')) {
                    $state['CompiledIncludeCache'] = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::OrdinalIgnoreCase)
                }
                $compiled = $null
                $incCache = $state['CompiledIncludeCache']
                if ($incCache.ContainsKey($physical)) {
                    $cachedInc = $incCache[$physical]
                    if ([string]::Equals($cachedInc.Text, $input.Text, [StringComparison]::Ordinal)) {
                        $compiled = $cachedInc.Compiled
                    }
                }
                if ($null -eq $compiled) {
                    $compiled=Compile-PhpNestedSourceUnit $input.Text $physical $false ([bool]$input.IsRawByteSource) $input.SourceInternalEncoding
                    if(-not$compiled.Succeeded){Raise-PhpLoadedCompileFailure $compiled}
                    $compiled|Add-Member -NotePropertyName RawSourceBytes -NotePropertyValue $input.Bytes
                    if ($null -eq $compiled.CompileArtifacts.CompilerHaltOffset) {
                        $hasTypeOrFnDecl = $false
                        foreach ($stItem in $compiled.Statements) {
                            if ($stItem.Kind -in @('functiondef','interfacedef','traitdef','enumdef','classdef')) {
                                $hasTypeOrFnDecl = $true
                                break
                            }
                        }
                        if (-not $hasTypeOrFnDecl) {
                            $incCache[$physical] = [pscustomobject]@{ Text = $input.Text; Compiled = $compiled }
                        }
                    }
                }
                return (Invoke-PhpLoadedUnit $compiled $false $node.Construct $operand)
            } finally {$state.Line=$oldLine}
        }

        function New-PhpSourceCompileFailure([string]$phase, $errorRecord) {
            $compileError=$null
            if($isCli-and($CliContext.Keys-contains'CompileError')){$compileError=$CliContext['CompileError']}
            if($null-ne$state.SourceCompileDiagnostic){$compileError=$state.SourceCompileDiagnostic}
            $failurePosition=[Math]::Min([int]$state.Pos,[Math]::Max(0,$state.Tokens.Count-1))
            $failureToken=if($state.Tokens.Count){$state.Tokens[$failurePosition]}else{'(EOF)'}
            $failureLine=if($state.TokenLines.Count){[long]$state.TokenLines[$failurePosition]}else{[long]1}
            return [pscustomobject]@{
                Succeeded=$false;Phase=$phase;ErrorRecord=$errorRecord;CompileError=$compileError
                SourcePath=$state.ScriptName;RootRendered=$false
                FailureToken=$failureToken;FailureLine=$failureLine;FailureTokens=$state.Tokens;FailureTokenLines=$state.TokenLines
            }
        }
        function Compile-PhpSourceUnit([string]$sourceText,[string]$sourceMode='legacy') {
            # Compile only. Root and nested callers choose their own failure boundary.
            $state.SourceCompileDiagnostic=$null
            $state['LastCompiledHaltOffset'] = $null
            $state['ParserFunctionDepth'] = [long]0
            $state['ParserLoopDepth'] = 0
            try {
                if($sourceMode-in@('body','file','stdin')) {
                    ConvertTo-PhpTokens $sourceText $state.Tokens $state.TokenLines $true ($sourceMode-ceq'body')
                } else {ConvertTo-PhpTokens $sourceText $state.Tokens $state.TokenLines}
            } catch {return (New-PhpSourceCompileFailure 'tokenize' $_)}
            try {
        # Only programs that actually use namespaces, imports or qualified names take this pass.
        $needsNameResolution = $false
        $fastLeadingSlashIndices = [System.Collections.Generic.List[int]]::new()
        $tokCountScan = $state.Tokens.Count
        for ($scan = 0; $scan -lt $tokCountScan; $scan++) {
            $candidate = $state.Tokens[$scan]
            if ($candidate.Length -eq 0) { continue }
            $firstChar = $candidate[0]
            if ($firstChar -eq [char]'"' -or $firstChar -eq [char]"'" -or $firstChar -eq [char]'$' -or $firstChar -eq [char]29 -or $firstChar -eq [char]30) { continue }
            if ($candidate.Contains('\')) {
                if ($candidate.Length -ge 2 -and $firstChar -ceq '\' -and $candidate.IndexOf('\', 1) -lt 0) {
                    $prevTokScan = if ($scan -gt 0) { $state.Tokens[$scan - 1] } else { '' }
                    if ($prevTokScan -notin @('class','interface','trait','enum','function','const','namespace','use')) {
                        $fastSub = $candidate.Substring(1)
                        if ($fastSub -iin @('int','float','bool','string','iterable','object','mixed','void','never','null','false','true','static','self','parent')) {
                            $needsNameResolution = $true; break
                        }
                        [void]$fastLeadingSlashIndices.Add($scan)
                        continue
                    }
                }
                $needsNameResolution = $true; break
            }
            if ($candidate -ieq 'namespace' -or $candidate -ieq '__NAMESPACE__') {
                $needsNameResolution = $true; break
            }
            if ($candidate -ieq 'use' -and $scan + 1 -lt $tokCountScan -and
                $state.Tokens[$scan + 1] -cne '(') { $needsNameResolution = $true; break }
        }
        $state.StrictDirectivePrefix=Get-PhpDirectivePrefix $state.Tokens
            } catch {return (New-PhpSourceCompileFailure 'prefix-scan' $_)}
            if (-not $needsNameResolution) {
                $state['NamespaceLeadingSlash'] = [System.Collections.Generic.HashSet[int]]::new()
                if ($fastLeadingSlashIndices.Count -gt 0) {
                    $lsSet = $state['NamespaceLeadingSlash']
                    foreach ($lsIdx in $fastLeadingSlashIndices) {
                        $state.Tokens[$lsIdx] = $state.Tokens[$lsIdx].Substring(1)
                        [void]$lsSet.Add($lsIdx)
                    }
                }
            }
            if ($needsNameResolution) {
                try {$resolvedNames=Resolve-PhpNamespaceTokens $state.Tokens $state.TokenLines}
                catch {return (New-PhpSourceCompileFailure 'namespace' $_)}
                $state.Tokens=$resolvedNames.Tokens
                $state.NamespaceFallbacks=$resolvedNames.Fallbacks
                $state['NamespaceLeadingSlash']=$resolvedNames.LeadingSlash
                $state['NamespaceSourceNames']=$resolvedNames.SourceNames
                $state.TokenDocs=$resolvedNames.Docs
                $state.TokenLines=$resolvedNames.Lines
            }
            try {
        for($strictPrefixIndex=0;$strictPrefixIndex-lt$state.StrictDirectivePrefix.Length;$strictPrefixIndex++) {
            if(-not[StringComparer]::Ordinal.Equals($state.Tokens[$strictPrefixIndex],$state.StrictDirectivePrefix.Tokens[$strictPrefixIndex])){throw 'ALL PHP: strict directive prefix changed during namespace resolution'}
        }
            } catch {return (New-PhpSourceCompileFailure 'prefix-guard' $_)}
            $state.ParameterTypeCompileEvents=[Collections.Generic.List[object]]::new()
            $statements=[Collections.Generic.List[object]]::new()
            try {
                while((Peek-Token)-cne'(EOF)'){[void]$statements.Add((Read-Statement))}
                Complete-PhpSourceUnit ($statements.ToArray())
            } catch {return (New-PhpSourceCompileFailure 'parse' $_)}
            $artifacts=[pscustomobject]@{
                Tokens=$state.Tokens;TokenLines=$state.TokenLines;Position=$state.Pos
                NamespaceFallbacks=$state.NamespaceFallbacks;NamespaceLeadingSlash=$state['NamespaceLeadingSlash'];TokenDocs=$state.TokenDocs;InlineHtml=$state.InlineHtml
                DocStrings=$state.DocStrings;LiteralWarnings=$state.LiteralWarnings
                StrictDirectivePrefix=$state.StrictDirectivePrefix
                CompiledStrictTypes=$state.CompiledStrictTypes
                ParsingInternalPrelude=$state.ParsingInternalPrelude
                CompilerHaltOffset=$state['LastCompiledHaltOffset']
                SourceIsRawBytes=$(if ($state.ContainsKey('SourceIsRawBytes')) { [bool]$state['SourceIsRawBytes'] } else { $false })
                SourceInternalEncoding=$(if ($state.ContainsKey('SourceInternalEncoding')) { $state['SourceInternalEncoding'] } else { $null })
            }
            $state.SourceUnitArtifacts[$state.ActiveSourceUnit]=$artifacts
            return [pscustomobject]@{
                Succeeded=$true;Phase='complete';Statements=$statements
                SourceUnit=$state.ActiveSourceUnit;SourcePath=$state.ScriptName;SourceMode=$sourceMode
                SourceRepresentation='existing Code string; no decoding added'
                CompileArtifacts=$artifacts
            }
        }
        function Compile-PhpNestedSourceUnit([string]$sourceText,[string]$displayPath,[bool]$startInPhpCode,[bool]$isRawByteSource=$false,[string]$internalEncoding=$null) {
            # No root renderer, process exit, fresh adapter or new global table.
            # This returns structured compile failure. Mapping it to a PHP nested
            # ParseError/CompileError is a later source-loader boundary, not enabled here.
            $compileAction={
                param($nestedText,$nestedStartsInCode)
                $state['SourceIsRawBytes'] = $isRawByteSource
                $state['SourceInternalEncoding'] = $internalEncoding
                $mode=if($nestedStartsInCode){'body'}else{'file'}
                Compile-PhpSourceUnit $nestedText $mode
            }
            return (Invoke-PhpSourceCompileTransaction $state $sourceText $displayPath $startInPhpCode $compileAction $CliContext)
        }
        function Test-PhpHtmlErrorsEnabled {
            if ($state.Ini.ContainsKey('html_errors')) {
                $v = ([string]$state.Ini['html_errors']).Trim().ToLowerInvariant()
                return ($v -in @('1','on','true','yes'))
            }
            return $false
        }
        function Encode-PhpHtmlCompat([string]$s) {
            if ([string]::IsNullOrEmpty($s)) { return '' }
            return $s.Replace('&','&amp;').Replace('<','&lt;').Replace('>','&gt;').Replace('"','&quot;')
        }
        function ConvertTo-PhpHtmlEscapedBytes([AllPhp.ByteValues.PhpBytes]$b) {
            if ($null -eq $b -or $b.Length -eq 0) { return [AllPhp.ByteValues.PhpBytes]::Empty }
            $raw = $b.ToArray()
            $out = [System.Collections.Generic.List[byte]]::new($raw.Length + 16)
            foreach ($by in $raw) {
                if ($by -eq 38) { foreach ($c in [byte[]]@(38,97,109,112,59)) { [void]$out.Add($c) } }
                elseif ($by -eq 60) { foreach ($c in [byte[]]@(38,108,116,59)) { [void]$out.Add($c) } }
                elseif ($by -eq 62) { foreach ($c in [byte[]]@(38,103,116,59)) { [void]$out.Add($c) } }
                elseif ($by -eq 34) { foreach ($c in [byte[]]@(38,113,117,111,116,59)) { [void]$out.Add($c) } }
                else { [void]$out.Add($by) }
            }
            return [AllPhp.ByteValues.PhpBytes]::FromBytes($out.ToArray())
        }
        function Format-PhpHtmlDiagnosticMessage([string]$rawMsg) {
            $docrefRoot = if ($state.Ini.ContainsKey('docref_root')) { [string]$state.Ini['docref_root'] } else { '' }
            $docrefExt = if ($state.Ini.ContainsKey('docref_ext') -and ([string]$state.Ini['docref_ext']).Length -gt 0) { [string]$state.Ini['docref_ext'] } else { '.html' }
            if ($docrefRoot.Length -gt 0 -and $rawMsg -cmatch '^(?<fn>[A-Za-z_][A-Za-z0-9_]*)\((?<args>[^)]*)\): (?<rest>[\s\S]*)$') {
                $fnSlug = 'function.' + $Matches['fn'].ToLowerInvariant().Replace('_', '-') + $docrefExt
                $encArgs = Encode-PhpHtmlCompat $Matches['args']
                $encRest = Encode-PhpHtmlCompat $Matches['rest']
                return ($Matches['fn'] + '(' + $encArgs + ") [<a href='" + $docrefRoot + $fnSlug + "'>" + $fnSlug + '</a>]: ' + $encRest)
            }
            return (Encode-PhpHtmlCompat $rawMsg)
        }
        function Write-PhpDiagnostic([long]$level, $message) {
            $messageBytes=To-PhpBytes $message
            if (-not $state.ContainsKey('ActiveErrorHandlerDepths') -or $null -eq $state['ActiveErrorHandlerDepths']) {
                $state['ActiveErrorHandlerDepths'] = [System.Collections.Generic.HashSet[int]]::new()
            }
            $activeErrDepths = $state['ActiveErrorHandlerDepths']
            $curErrDepth = [int]$state.ErrorHandlerStack.Count
            if ($null -ne $state.ErrorHandler -and -not $activeErrDepths.Contains($curErrDepth) -and
                (($state.ErrorHandlerMask -band $level) -ne 0)) {
                $handlerArgs=@($level,$messageBytes,(To-PhpBytes ([string]$state.ScriptName)),[long]$state.Line)
                # PHP supplies four actual arguments independently of the
                # user handler's declared fixed or variadic parameter count.
                [void]$activeErrDepths.Add($curErrDepth)
                $state.InErrorHandler=$true
                $handled=$null
                $savedLine=$state.Line
                $pushedBuiltin=$false
                $savedBuiltin=$state.ActiveBuiltinFrame
                if ($null -ne $savedBuiltin) {
                    [void]$state.CallStack.Add($savedBuiltin)
                    $state.ActiveBuiltinFrame=$null
                    $pushedBuiltin=$true
                }
                $isInternalErrFrame = $pushedBuiltin -or ($state.ContainsKey('ForceInternalErrFrame') -and [bool]$state['ForceInternalErrFrame']) -or ($state.ContainsKey('InExceptionHandler') -and [bool]$state['InExceptionHandler'])
                $savedNextInternalFrame = $state.NextCallbackInternalFrame
                $state.NextCallbackInternalFrame = $isInternalErrFrame
                $errHandlerPolicy = New-PhpInternalCallPolicy $false
                $errHandlerPolicy | Add-Member -NotePropertyName InternalFrame -NotePropertyValue $isInternalErrFrame -Force
                try { $handled=Invoke-PhpValueCallable $state.ErrorHandler $handlerArgs '' $errHandlerPolicy }
                finally {
                    $state.NextCallbackInternalFrame = $savedNextInternalFrame
                    if ($pushedBuiltin -and $state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                    $state.ActiveBuiltinFrame=$savedBuiltin
                    [void]$activeErrDepths.Remove($curErrDepth)
                    $state.InErrorHandler=($activeErrDepths.Count -gt 0)
                    $state.Line=$savedLine
                }
                if (-not ($handled -is [bool] -and -not $handled)) { return }
            }
            $state['LastError'] = @{
                type = $level
                message = $messageBytes
                file = (To-PhpBytes ([string]$state.ScriptName))
                line = [long]$state.Line
            }
            if (-not $PhpDiagnostics -and -not $isCli) { return }
            if (($state.ErrorReporting -band $level) -eq 0) { return }
            $displayDiag = $true
            if ($state.Ini.ContainsKey('display_errors')) {
                $dispVal = ([string]$state.Ini['display_errors']).Trim().ToLowerInvariant()
                if ($dispVal -in @('0','off','false','no','')) { $displayDiag = $false }
            }
            if ($displayDiag -and $state.Ini.ContainsKey('ignore_repeated_errors')) {
                $igRepVal = ([string]$state.Ini['ignore_repeated_errors']).Trim().ToLowerInvariant()
                if ($igRepVal -in @('1','on','true','yes')) {
                    $igSrcOn = $false
                    if ($state.Ini.ContainsKey('ignore_repeated_source')) {
                        $igSrcVal = ([string]$state.Ini['ignore_repeated_source']).Trim().ToLowerInvariant()
                        $igSrcOn = ($igSrcVal -in @('1','on','true','yes'))
                    }
                    $curMsgText = To-PhpText $messageBytes
                    $curFileText = [string]$state.ScriptName
                    $curLineNum = [long]$state.Line
                    $lastRep = if ($state.ContainsKey('LastRepeatedDiag')) { $state['LastRepeatedDiag'] } else { $null }
                    if ($null -ne $lastRep -and $lastRep.Type -eq $level -and $lastRep.Message -ceq $curMsgText -and
                        ($igSrcOn -or ($lastRep.File -ceq $curFileText -and $lastRep.Line -eq $curLineNum))) {
                        $displayDiag = $false
                    } else {
                        $state['LastRepeatedDiag'] = @{ Type=$level; Message=$curMsgText; File=$curFileText; Line=$curLineNum }
                    }
                }
            }
            if ($displayDiag) {
                $label='Warning'
                if ($level -eq 8 -or $level -eq 1024) { $label='Notice' }
                elseif ($level -eq 8192 -or $level -eq 16384) { $label='Deprecated' }
                elseif ($level -eq 256) { $label='Fatal error' }
                $builder=[AllPhp.ByteValues.PhpByteBuilder]::new()
                if (Test-PhpHtmlErrorsEnabled) {
                    $msgText = To-PhpText $messageBytes
                    $htmlBody = Format-PhpHtmlDiagnosticMessage $msgText
                    $encFile = Encode-PhpHtmlCompat ([string]$state.ScriptName)
                    $builder.AppendUtf8("<br />`n<b>" + $label + "</b>:  " + $htmlBody + ' in <b>' + $encFile + '</b> on line <b>' + $state.Line + "</b><br />`n")
                } else {
                    $mergedCliStreams = ($isCli -and ($CliContext.Keys -contains 'OutputByteStream') -and ($CliContext.Keys -contains 'ErrorByteStream') -and $null -ne $CliContext['OutputByteStream'] -and [object]::ReferenceEquals($CliContext['OutputByteStream'], $CliContext['ErrorByteStream']))
                    $isFirstStartupDiag = ($state.ScriptName -ceq 'Unknown' -and [long]$state.Line -eq 0 -and -not ($state.ContainsKey('StartupDiagEmitted') -and [bool]$state['StartupDiagEmitted']))
                    if ($state.ScriptName -ceq 'Unknown' -and [long]$state.Line -eq 0) { $state['StartupDiagEmitted'] = $true }
                    if (-not $isCli -or $level -eq 256 -or ($mergedCliStreams -and -not $isFirstStartupDiag)) { $builder.AppendUtf8("`n") }
                    $builder.AppendUtf8($label+': ');$builder.Append($messageBytes)
                    $builder.AppendUtf8(' in '+$state.ScriptName+' on line '+$state.Line+"`n")
                }
                $diagToStderr = ($isCli -and $state.Ini.ContainsKey('display_errors') -and ([string]$state.Ini['display_errors']).Trim().ToLowerInvariant() -ceq 'stderr')
                Write-PhpBytes ($builder.ToPhpBytes()) $diagToStderr
            }
            if ($level -eq 256 -and $isCli) {
                $CliContext['ExitCode'] = [long]255
                $CliContext['Terminated'] = $true
                $CliContext['TerminationReason'] = 'user_error'
                $signal = [System.Exception]::new('ALL PHP: E_USER_ERROR fatal')
                $signal.Data['AllPhpCliExit'] = $cliExitToken
                throw $signal
            }
        }
        if ($isCli -and ($CliContext.Keys -contains 'InitialIni')) {
            foreach ($setting in $CliContext['InitialIni'].Keys) {
                $state.Ini[[string]$setting] = [string]$CliContext['InitialIni'][$setting]
            }
            if ($state.Ini.ContainsKey('error_reporting')) {
                $state.ErrorReporting = [long]$state.Ini['error_reporting']
            }
            if ($state.Ini.ContainsKey('max_memory_limit')) {
                $maxMemRaw = [string]$state.Ini['max_memory_limit']
                $maxMemBytes = Parse-PhpQuantity $maxMemRaw
                $state['MaxMemoryLimitRaw'] = $maxMemRaw
                $state['MaxMemoryLimitBytes'] = $maxMemBytes
            }
            if ($state.Ini.ContainsKey('memory_limit')) {
                $reqMemBytes = Parse-PhpQuantity ([string]$state.Ini['memory_limit'])
                $state.MemoryLimitBytes = $reqMemBytes
            }
            if ($state.ContainsKey('MaxMemoryLimitBytes') -and [long]$state['MaxMemoryLimitBytes'] -ge 0) {
                $maxCap = [long]$state['MaxMemoryLimitBytes']
                if ($state.MemoryLimitBytes -lt 0 -or $state.MemoryLimitBytes -gt $maxCap) {
                    if ($state.MemoryLimitBytes -gt $maxCap) {
                        $svSn = $state.ScriptName; $svLn = $state.Line
                        $state.ScriptName = 'Unknown'; $state.Line = [long]0
                        try {
                            Write-PhpDiagnostic 2 ('Failed to set memory_limit to ' + $state.MemoryLimitBytes + ' bytes. Setting to max_memory_limit instead (currently: ' + $maxCap + ' bytes)')
                        } finally {
                            $state.ScriptName = $svSn; $state.Line = $svLn
                        }
                    }
                    $state.MemoryLimitBytes = $maxCap
                    $state.Ini['memory_limit'] = [string]$state['MaxMemoryLimitRaw']
                }
            }
            if ($CliContext['InitialIni'].ContainsKey('report_memleaks')) {
                $svSn = $state.ScriptName; $svLn = $state.Line
                $state.ScriptName = 'Unknown'; $state.Line = [long]0
                try {
                    Write-PhpDiagnostic 8192 "PHP Startup: Directive 'report_memleaks' is deprecated"
                } finally {
                    $state.ScriptName = $svSn; $state.Line = $svLn
                }
            }
            if ($CliContext['InitialIni'].ContainsKey('allow_url_include') -and
                ([string]$CliContext['InitialIni']['allow_url_include']).Trim().ToLowerInvariant() -in @('1','on','true','yes')) {
                $svSn = $state.ScriptName; $svLn = $state.Line
                $state.ScriptName = 'Unknown'; $state.Line = [long]0
                try {
                    Write-PhpDiagnostic 8192 "Directive 'allow_url_include' is deprecated"
                } finally {
                    $state.ScriptName = $svSn; $state.Line = $svLn
                }
            }
            if ('AllPhp.MbstringCore.MbOps' -as [type]) {
                $svSnMb = $state.ScriptName; $svLnMb = $state.Line
                $state.ScriptName = 'Unknown'; $state.Line = [long]0
                try {
                    if ($CliContext['InitialIni'].ContainsKey('input_encoding') -and -not [string]::IsNullOrWhiteSpace([string]$CliContext['InitialIni']['input_encoding'])) {
                        $inEncRaw = [string]$CliContext['InitialIni']['input_encoding']
                        if ($inEncRaw.IndexOf([char]0) -ge 0 -or $null -eq [AllPhp.MbstringCore.MbOps]::ResolveCanonicalEncoding($inEncRaw)) {
                            $dispInE = ($inEncRaw -split [char]0, 2)[0]
                            Write-PhpDiagnostic 2 ('PHP Startup: INI setting contains invalid encoding "' + $dispInE + '"')
                            Write-PhpDiagnostic 2 ('PHP Startup: INI setting contains invalid encoding "' + $dispInE + '"')
                        }
                    }
                    if ($CliContext['InitialIni'].ContainsKey('mbstring.detect_order') -and -not [string]::IsNullOrWhiteSpace([string]$CliContext['InitialIni']['mbstring.detect_order'])) {
                        $detIniRaw = [string]$CliContext['InitialIni']['mbstring.detect_order']
                        foreach ($dpIni in $detIniRaw.Split(',')) {
                            $dpt = $dpIni.Trim()
                            if ($dpt -cne '' -and $dpt -ine 'auto' -and ($dpt.IndexOf([char]0) -ge 0 -or $null -eq [AllPhp.MbstringCore.MbOps]::ResolveCanonicalEncoding($dpt))) {
                                Write-PhpDiagnostic 2 ('PHP Startup: INI setting contains invalid encoding "' + ($dpt -split [char]0, 2)[0] + '"')
                            }
                        }
                    }
                    if ($CliContext['InitialIni'].ContainsKey('mbstring.http_input') -and -not [string]::IsNullOrWhiteSpace([string]$CliContext['InitialIni']['mbstring.http_input'])) {
                        Write-PhpDiagnostic 8192 'PHP Startup: Use of mbstring.http_input is deprecated'
                        $hiIniRaw = [string]$CliContext['InitialIni']['mbstring.http_input']
                        foreach ($hpIni in $hiIniRaw.Split(',')) {
                            $hpt = $hpIni.Trim()
                            if ($hpt -cne '' -and $hpt -ine 'auto' -and $hpt -ine 'pass' -and ($hpt.IndexOf([char]0) -ge 0 -or $null -eq [AllPhp.MbstringCore.MbOps]::ResolveCanonicalEncoding($hpt))) {
                                Write-PhpDiagnostic 2 ('PHP Startup: INI setting contains invalid encoding "' + ($hpt -split [char]0, 2)[0] + '"')
                            }
                        }
                    }
                    if ($CliContext['InitialIni'].ContainsKey('mbstring.http_output') -and -not [string]::IsNullOrWhiteSpace([string]$CliContext['InitialIni']['mbstring.http_output'])) {
                        Write-PhpDiagnostic 8192 'PHP Startup: Use of mbstring.http_output is deprecated'
                    }
                    if ($CliContext['InitialIni'].ContainsKey('mbstring.internal_encoding') -and -not [string]::IsNullOrWhiteSpace([string]$CliContext['InitialIni']['mbstring.internal_encoding'])) {
                        Write-PhpDiagnostic 8192 'PHP Startup: Use of mbstring.internal_encoding is deprecated'
                        $ieIniRaw = [string]$CliContext['InitialIni']['mbstring.internal_encoding']
                        if ($ieIniRaw.IndexOf([char]0) -ge 0 -or $null -eq [AllPhp.MbstringCore.MbOps]::ResolveCanonicalEncoding($ieIniRaw)) {
                            Write-PhpDiagnostic 2 ('PHP Startup: Unknown encoding "' + ($ieIniRaw -split [char]0, 2)[0] + '" in ini setting')
                        }
                    }
                } finally {
                    $state.ScriptName = $svSnMb; $state.Line = $svLnMb
                }
            }
            if ($state.Ini.ContainsKey('fiber.stack_size')) {
                $initFs = Parse-PhpQuantity ([string]$state.Ini['fiber.stack_size'])
                if ($initFs -lt 0) { [void]$state.Ini.Remove('fiber.stack_size') }
            }
            if ($state.Ini.ContainsKey('max_execution_time')) {
                [long]$initMaxExec = 0
                if ([long]::TryParse(([string]$state.Ini['max_execution_time']).Trim(), [ref]$initMaxExec)) {
                    $state.MaxExecSeconds = $initMaxExec
                }
            }
            if ($state.Ini.ContainsKey('zend.enable_gc')) {
                $gcRaw = ([string]$state.Ini['zend.enable_gc']).Trim().ToLowerInvariant()
                $gcOn = ($gcRaw -notin @('0','false','off','no',''))
                $state.GcEnabled = $gcOn
                $state.Ini['zend.enable_gc'] = if ($gcOn) { '1' } else { '0' }
            }
            if ($state.Ini.ContainsKey('bcmath.scale')) {
                [long]$bcInitSc = 0
                if (-not [long]::TryParse(([string]$state.Ini['bcmath.scale']).Trim(), [Globalization.NumberStyles]::Integer, [Globalization.CultureInfo]::InvariantCulture, [ref]$bcInitSc) -or $bcInitSc -lt 0) {
                    $state.Ini['bcmath.scale'] = '0'
                } elseif ($bcInitSc -gt 2147483647) {
                    $state.Ini['bcmath.scale'] = '2147483647'
                } else {
                    $state.Ini['bcmath.scale'] = [string]$bcInitSc
                }
            }
        }
        if (-not $state.Ini.ContainsKey('default_charset')) { $state.Ini['default_charset'] = 'UTF-8' }
        if (-not $state.Ini.ContainsKey('input_encoding')) { $state.Ini['input_encoding'] = '' }
        if (-not $state.Ini.ContainsKey('internal_encoding')) { $state.Ini['internal_encoding'] = '' }
        if (-not $state.Ini.ContainsKey('output_encoding')) { $state.Ini['output_encoding'] = '' }
        if (-not $state.Ini.ContainsKey('variables_order')) { $state.Ini['variables_order'] = 'EGPCS' }
        if (-not $state.Ini.ContainsKey('enable_post_data_reading')) { $state.Ini['enable_post_data_reading'] = '1' }
        if ($isCli) {
            $allBinPath = [Environment]::GetEnvironmentVariable('ALL_PHP_BINARY')
            if (-not [string]::IsNullOrEmpty($allBinPath)) {
                $state.Constants['PHP_BINARY'] = To-PhpBytes $allBinPath
            }
        }
        $state['InitialEnvCwd'] = [Environment]::CurrentDirectory
        $initPhpCwd = $null
        try { $initPhpCwd = (Get-Location).ProviderPath } catch {}
        if ([string]::IsNullOrEmpty($initPhpCwd) -or -not [IO.Directory]::Exists($initPhpCwd)) {
            $initPhpCwd = [Environment]::CurrentDirectory
        }
        $state['Cwd'] = $initPhpCwd
        try { [Environment]::CurrentDirectory = $initPhpCwd } catch {}
        if ($isCli -and ($CliContext.Keys -contains 'StdinText') -and $null -ne $CliContext['StdinText']) {
            $state['StdinBytes'] = [System.Text.Encoding]::UTF8.GetBytes([string]$CliContext['StdinText'])
            $state['StdinPos'] = [long]0
        }
        $initSnap = @{}
        foreach ($ik in @($state.Ini.Keys)) { $initSnap[$ik] = $state.Ini[$ik] }
        $state['InitialIniSnapshot'] = $initSnap
        $disabledFnSet = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
        if ($state.Ini.ContainsKey('disable_functions') -and -not [string]::IsNullOrEmpty([string]$state.Ini['disable_functions'])) {
            foreach ($dfPart in ([string]$state.Ini['disable_functions']).Split([char]',')) {
                $dfClean = $dfPart.Trim()
                if ($dfClean.Length -gt 0) {
                    if ($dfClean -ieq 'exit' -or $dfClean -ieq 'die') {
                        if ($isCli -and ($state.ErrorReporting -band 2) -ne 0) {
                            Write-PhpBytes (To-PhpBytes ('Warning: Cannot disable function ' + (ConvertTo-PhpAsciiLower $dfClean) + "() in Unknown on line 0`n")) $true
                        }
                    } else {
                        [void]$disabledFnSet.Add($dfClean)
                    }
                }
            }
        }
        $state['DisabledFunctions'] = $disabledFnSet
        $state | Add-Member -NotePropertyName InitialZendAssertions -NotePropertyValue $(if ($state.Ini.ContainsKey('zend.assertions')) { [string]$state.Ini['zend.assertions'] } else { '1' }) -Force
        if ($isCli) {
            if (-not $state.Constants.ContainsKey('STDIN')) {
                $state.Constants['STDIN'] = [pscustomobject]@{ PhpType='object'; Id=[long]0; ResourceId=[long]1; Class='stream'; Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal); IsPhpResource=$true }
            }
            if (-not $state.Constants.ContainsKey('STDOUT')) {
                $state.Constants['STDOUT'] = [pscustomobject]@{ PhpType='object'; Id=[long]0; ResourceId=[long]2; Class='stream'; Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal); IsPhpResource=$true }
            }
            if (-not $state.Constants.ContainsKey('STDERR')) {
                $state.Constants['STDERR'] = [pscustomobject]@{ PhpType='object'; Id=[long]0; ResourceId=[long]3; Class='stream'; Props=[System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal); IsPhpResource=$true }
            }
        }
        $mbOptRaw = if ($state.Ini.ContainsKey('zend.multibyte')) { ([string]$state.Ini['zend.multibyte']).Trim().ToLowerInvariant() } else { '0' }
        if ($mbOptRaw -in @('1','on','true','yes')) {
            $detectedMbEnc = $null
            if ($source.Length -ge 4) {
                if ((($source[0] -eq [char]0xFFFD -and $source[1] -eq [char]0xFFFD) -or ($source[0] -eq [char]0x00FF -and $source[1] -eq [char]0x00FE)) -and $source[2] -eq [char]0 -and $source[3] -eq [char]0) {
                    $detectedMbEnc = 'UTF-32LE'
                } elseif ($source[0] -eq [char]0 -and $source[1] -eq [char]0 -and (($source[2] -eq [char]0xFFFD -and $source[3] -eq [char]0xFFFD) -or ($source[2] -eq [char]0x00FE -and $source[3] -eq [char]0x00FF))) {
                    $detectedMbEnc = 'UTF-32BE'
                }
            }
            $rootRawBytes = $null
            if ($null -eq $detectedMbEnc -and -not [string]::IsNullOrEmpty([string]$state.ScriptName) -and [System.IO.File]::Exists([string]$state.ScriptName)) {
                try {
                    $rootRawBytes = [System.IO.File]::ReadAllBytes([string]$state.ScriptName)
                    if ($rootRawBytes.Length -ge 4) {
                        if ($rootRawBytes[0] -eq 0xFF -and $rootRawBytes[1] -eq 0xFE -and $rootRawBytes[2] -eq 0x00 -and $rootRawBytes[3] -eq 0x00) {
                            $detectedMbEnc = 'UTF-32LE'
                        } elseif ($rootRawBytes[0] -eq 0x00 -and $rootRawBytes[1] -eq 0x00 -and $rootRawBytes[2] -eq 0xFE -and $rootRawBytes[3] -eq 0xFF) {
                            $detectedMbEnc = 'UTF-32BE'
                        }
                    }
                } catch {}
            }
            if ($null -ne $detectedMbEnc) {
                if ($isCli) {
                    Write-PhpBytes (To-PhpBytes ('Fatal error: Could not convert the script from the detected encoding "' + $detectedMbEnc + '" to a compatible encoding in Unknown on line 0' + "`n")) $true
                    $CliContext['ExitCode'] = [long]255
                    $CliContext['Terminated'] = $true
                    $CliContext['TerminationReason'] = 'compile_error'
                    return
                }
                throw ('ALL PHP: Could not convert script encoding ' + $detectedMbEnc)
            }
            if ($null -ne $rootRawBytes -and ('AllPhp.MbstringCore.MbOps' -as [type])) {
                $mbRootDec = Convert-PhpSourceBytesForMultibyte $rootRawBytes
                $source = $mbRootDec.Text
                $state['SourceIsRawBytes'] = [bool]$mbRootDec.IsRaw
                if ($null -ne $mbRootDec.InternalEnc) { $state['SourceInternalEncoding'] = $mbRootDec.InternalEnc }
            } elseif ('AllPhp.MbstringCore.MbOps' -as [type]) {
                foreach ($ikRoot in @('internal_encoding','mbstring.internal_encoding')) {
                    if ($state.Ini.ContainsKey($ikRoot) -and -not [string]::IsNullOrWhiteSpace([string]$state.Ini[$ikRoot])) {
                        $candIRoot = [AllPhp.MbstringCore.MbOps]::ResolveCanonicalEncoding([string]$state.Ini[$ikRoot])
                        if ($null -ne $candIRoot) { $state['SourceInternalEncoding'] = $candIRoot; break }
                    }
                }
            }
        }
        if ($isCli -and $CliContext.ContainsKey('SourceIsRawBytes') -and [bool]$CliContext['SourceIsRawBytes']) {
            $state['SourceIsRawBytes'] = $true
        }
        # Note: if zend.multibyte is off and root file had non-UTF8 bytes decoded with U+FFFD, preserve raw bytes if needed
        if (-not ($mbOptRaw -in @('1','on','true','yes')) -and -not [string]::IsNullOrEmpty([string]$state.ScriptName) -and [System.IO.File]::Exists([string]$state.ScriptName)) {
            if ($source.IndexOf([char]0xFFFD) -ge 0) {
                try {
                    $rawRootFallback = [System.IO.File]::ReadAllBytes([string]$state.ScriptName)
                    $tmpFb = [AllPhp.ByteValues.PhpBytes]::FromBytes($rawRootFallback)
                    $u8Fb = $null
                    if (-not $tmpFb.TryDecodeUtf8([ref]$u8Fb)) {
                        $source = [System.Text.Encoding]::GetEncoding(28591).GetString($rawRootFallback)
                        $state['SourceIsRawBytes'] = $true
                    }
                } catch {}
            }
        }
        # Root compilation uses the same compile-only entry as future nested units.
        $rootSourceMode='legacy'
        if($isCli-and($CliContext.Keys-contains'SourceMode')-and$CliContext['SourceMode']-in@('body','file','stdin')){$rootSourceMode=[string]$CliContext['SourceMode']}
        $rootCompilation=Compile-PhpSourceUnit $source $rootSourceMode
        if(-not$rootCompilation.Succeeded) {
            if($rootCompilation.Phase-ceq'tokenize') {
                try {throw $rootCompilation.ErrorRecord} catch {
            if (-not $isCli -or -not ($CliContext.Keys -contains 'CompileError')) { throw }
            $literalError=$CliContext['CompileError']
            $litErrPrefix = if ($literalError.PSObject.Properties['Type'] -and $literalError.Type -ceq 'CompileError') { 'Fatal error: ' } else { 'Parse error: ' }
            $litErrText = $litErrPrefix + $literalError.Message + ' in ' + $literalError.SourcePath + ' on line ' + $literalError.Line + "`n"
            if ($literalError.PSObject.Properties['Type'] -and $literalError.Type -ceq 'CompileError' -and
                -not ($literalError.PSObject.Properties['NoFatalBacktrace'] -and [bool]$literalError.NoFatalBacktrace) -and
                (Test-PhpFatalBacktraceEnabled)) {
                $litErrText += "Stack trace:`n#0 {main}`n"
            }
            Write-PhpBytes (To-PhpBytes $litErrText) $true
            $CliContext['ExitCode']=[long]255;$CliContext['Terminated']=$true;$CliContext['TerminationReason']='compile_error'
            return
                }
            } elseif($rootCompilation.Phase-ceq'namespace') {
                try {throw $rootCompilation.ErrorRecord} catch {
                if (-not $isCli -or -not ($CliContext.Keys -contains 'CompileError')) { throw }
                $compileError = $CliContext['CompileError']
                if ($compileError.Type -ceq 'ParseError') {
                    Write-PhpBytes (To-PhpBytes ('Parse error: ' + $compileError.Message + ' in ' +
                        $compileError.SourcePath + ' on line ' + $compileError.Line + "`n")) $true
                } else {
                    $nsErrText = 'Fatal error: ' + $compileError.Message + ' in ' + $compileError.SourcePath + ' on line ' + $compileError.Line + "`n"
                    if (-not ($compileError.PSObject.Properties['NoFatalBacktrace'] -and [bool]$compileError.NoFatalBacktrace) -and (Test-PhpFatalBacktraceEnabled)) {
                        $nsErrText += "Stack trace:`n#0 {main}`n"
                    }
                    Write-PhpBytes (To-PhpBytes $nsErrText) $true
                }
                $CliContext['ExitCode'] = [long]255
                $CliContext['Terminated'] = $true
                $CliContext['TerminationReason'] = 'compile_error'
                return
                }
            } elseif($rootCompilation.Phase-ceq'parse') {
                try {throw $rootCompilation.ErrorRecord} catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
            if (-not $isCli -or -not ($CliContext.Keys -contains 'CompileError')) { throw }
            $compLitWarnings = $null
            if ($_.Exception.Data.Contains('PhpCompileLiteralWarnings')) {
                $compLitWarnings = @($_.Exception.Data['PhpCompileLiteralWarnings'])
            } elseif ($null -ne $state.LiteralWarnings -and $state.LiteralWarnings.Count -gt 0) {
                $compLitWarnings = @($state.LiteralWarnings)
            }
            $emittedCompLitWarn = $false
            if ($null -ne $compLitWarnings) {
                $dispOnComp = $true
                if ($state.Ini.ContainsKey('display_errors')) {
                    $dvComp = ([string]$state.Ini['display_errors']).Trim().ToLowerInvariant()
                    if ($dvComp -in @('0','off','false','no','')) { $dispOnComp = $false }
                }
                $savedCwLine = $state.Line
                try {
                    foreach ($cw in $compLitWarnings) {
                        $state.Line = [long]$cw.Line
                        Write-PhpDiagnostic ([long]$cw.Level) ([string]$cw.Message)
                        if ($dispOnComp -and (($state.ErrorReporting -band [long]$cw.Level) -ne 0)) {
                            $emittedCompLitWarn = $true
                        }
                    }
                    $state.LiteralWarnings.Clear()
                } finally {
                    $state.Line = $savedCwLine
                }
            }
            $compileError = $CliContext['CompileError']
            $compilePrefix=if($compileError.Type-ceq'CompileError'){'Fatal error: '}else{'Parse error: '}
            $leadNlCompile = if ($emittedCompLitWarn) { "`n" } else { '' }
            Write-PhpBytes (To-PhpBytes ($leadNlCompile + $compilePrefix + $compileError.Message + ' in ' +
                $compileError.SourcePath + ' on line ' + $compileError.Line + "`n")) $true
            $CliContext['ExitCode'] = [long]255
            $CliContext['Terminated'] = $true
            $CliContext['TerminationReason'] = 'compile_error'
            return
                }
            } else {throw $rootCompilation.ErrorRecord}
        }
        $statements=$rootCompilation.Statements
        if($isCli-and($CliContext.Keys-contains'SourceMode')-and$CliContext['SourceMode']-ceq'file'){Add-PhpIncludedSource ([IO.Path]::GetFullPath($state.ScriptName))}

        # ---- PHP exceptions --------------------------------------------------------------------
        # Built-in Throwable hierarchy, written in PHP and parsed by this interpreter on first use.
