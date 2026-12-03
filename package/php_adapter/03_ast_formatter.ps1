        function Get-PhpAstExportPriority($node) {
            if ($null -eq $node -or -not $node.PSObject.Properties['Kind']) { return 100 }
            switch ($node.Kind) {
                'assign_expr' { return 4 }
                'assign_ref'  { return 4 }
                'ternary'     { return 4 }
                'binary'      {
                    $p = Operator-Priority ([string]$node.Op)
                    if ($p -gt 0) { return $p }
                    if ($node.Op -ceq '**') { return 20 }
                    return 100
                }
                'unary'       { if ($node.Op -ceq '!') { return 18 }; return 19 }
                'cast'        { return 19 }
                'silence'     { return 19 }
                'closure'     { if ($node.PSObject.Properties['Arrow'] -and [bool]$node.Arrow) { return 3 }; return 100 }
                default       { return 100 }
            }
        }
        function Format-PhpAstSingleQuoted([string]$s) {
            return "'" + $s.Replace('\', '\\').Replace("'", "\'") + "'"
        }
        function Format-PhpAstArgList($argsList) {
            $parts = [System.Collections.Generic.List[string]]::new()
            foreach ($a in @($argsList)) {
                if ($null -eq $a) { continue }
                if ($a.PSObject.Properties['Kind'] -and $a.Kind -ceq 'named_argument') {
                    [void]$parts.Add(([string]$a.Name + ': ' + (Format-PhpAstExpression $a.Expr)))
                } elseif ($a.PSObject.Properties['Kind'] -and $a.Kind -ceq 'spread_argument') {
                    [void]$parts.Add(('...' + (Format-PhpAstExpression $a.Expr)))
                } else {
                    [void]$parts.Add((Format-PhpAstExpression $a))
                }
            }
            return [string]::Join(', ', $parts.ToArray())
        }
        function Format-PhpAstAttributes($attrs) {
            if ($null -eq $attrs -or @($attrs).Count -eq 0) { return '' }
            $grp = [System.Collections.Generic.List[string]]::new()
            $inAttr = ($state.ContainsKey('AstExportInAttribute') -and [bool]$state['AstExportInAttribute'])
            foreach ($at in @($attrs)) {
                if ($null -eq $at) { continue }
                $aName = [string]$at.Name
                $aStr = '#[' + $aName
                $aArgs = @(if ($at.PSObject.Properties['Args'] -and $null -ne $at.Args) { $at.Args })
                if ($aArgs.Count -gt 0) {
                    $state['AstExportInAttribute'] = $true
                    try { $aStr += '(' + (Format-PhpAstArgList $aArgs) + ')' }
                    finally { $state['AstExportInAttribute'] = $inAttr }
                }
                $aStr += ']'
                [void]$grp.Add($aStr)
            }
            return [string]::Join(' ', $grp.ToArray())
        }
        function Format-PhpAstHooksBlock($getHook, $setHook, [string]$baseIndent) {
            $hIndent = $baseIndent + '    '
            $bIndent = $hIndent + '    '
            $hLines = [System.Collections.Generic.List[string]]::new()
            foreach ($hkPair in @(
                [pscustomobject]@{ Key='get'; Hook=$getHook },
                [pscustomobject]@{ Key='set'; Hook=$setHook }
            )) {
                $hk = $hkPair.Hook
                if ($null -eq $hk) { continue }
                $hp = ''
                if ($hk.PSObject.Properties['Attributes'] -and $null -ne $hk.Attributes -and @($hk.Attributes).Count -gt 0) {
                    $hp += (Format-PhpAstAttributes $hk.Attributes) + ' '
                }
                if ($hk.PSObject.Properties['Final'] -and [bool]$hk.Final) { $hp += 'final ' }
                if ($hk.PSObject.Properties['AbstractMod'] -and [bool]$hk.AbstractMod) { $hp += 'abstract ' }
                if ($hk.PSObject.Properties['ReturnByRef'] -and [bool]$hk.ReturnByRef) { $hp += '&' }
                $hp += $hkPair.Key
                if ($hkPair.Key -ceq 'set' -and $hk.PSObject.Properties['Params'] -and $null -ne $hk.Params -and @($hk.Params).Count -gt 0) {
                    $spParts = [System.Collections.Generic.List[string]]::new()
                    foreach ($sp in @($hk.Params)) {
                        $sps = ''
                        if (-not [string]::IsNullOrEmpty([string]$sp.TypeName)) { $sps += [string]$sp.TypeName + ' ' }
                        if ([bool]$sp.ByRef) { $sps += '&' }
                        if ([bool]$sp.Variadic) { $sps += '...' }
                        $sps += '$' + [string]$sp.Name
                        if ($null -ne $sp.Default) { $sps += ' = ' + (Format-PhpAstExpression $sp.Default) }
                        [void]$spParts.Add($sps)
                    }
                    $hp += '(' + [string]::Join(', ', $spParts.ToArray()) + ')'
                }
                if ($hk.PSObject.Properties['Arrow'] -and [bool]$hk.Arrow -and $null -ne $hk.Expr) {
                    [void]$hLines.Add($hIndent + $hp + ' => ' + (Format-PhpAstExpression $hk.Expr) + ';')
                } elseif ($null -ne $hk.Body) {
                    $bodyLines = [System.Collections.Generic.List[string]]::new()
                    if ($hk.Body.PSObject.Properties['Kind'] -and $hk.Body.Kind -ceq 'block') {
                        foreach ($bs in @($hk.Body.Body)) {
                            $rt = Format-PhpAstStatement $bs $bIndent
                            if (-not [string]::IsNullOrEmpty($rt)) { [void]$bodyLines.Add($rt) }
                        }
                    } else {
                        $rt = Format-PhpAstStatement $hk.Body $bIndent
                        if (-not [string]::IsNullOrEmpty($rt)) { [void]$bodyLines.Add($rt) }
                    }
                    [void]$hLines.Add($hIndent + $hp + " {")
                    foreach ($bl in $bodyLines) { [void]$hLines.Add($bl) }
                    [void]$hLines.Add($hIndent + "}")
                } else {
                    [void]$hLines.Add($hIndent + $hp + ';')
                }
            }
            return ("{`n" + [string]::Join("`n", $hLines.ToArray()) + "`n" + $baseIndent + "}")
        }
        function Format-PhpAstStatement($stmt, [string]$indent = '') {
            if ($null -eq $stmt -or -not $stmt.PSObject.Properties['Kind']) { return '' }
            $fmtInlineStmt = {
                param($ist, [string]$ind)
                if ($null -eq $ist -or -not $ist.PSObject.Properties['Kind']) { return '' }
                switch ($ist.Kind) {
                    'exprstmt' { return (Format-PhpAstExpression $ist.Expr $ind) }
                    'assign'   { return ((Format-PhpAstExpression $ist.Target $ind) + ' ' + [string]$ist.Op + ' ' + (Format-PhpAstExpression $ist.Value $ind)) }
                    'assign_ref' { return ((Format-PhpAstExpression $ist.Target $ind) + ' =& ' + (Format-PhpAstExpression $ist.Source $ind)) }
                    default { return (Format-PhpAstStatement $ist '').Trim().TrimEnd(';') }
                }
            }
            $fmtBodyLines = {
                param($bNode, [string]$subInd)
                $resLines = [System.Collections.Generic.List[string]]::new()
                if ($null -eq $bNode) { return ,$resLines.ToArray() }
                if ($bNode -is [array] -or $bNode -is [System.Collections.IList]) {
                    foreach ($bs in @($bNode)) {
                        $rt = Format-PhpAstStatement $bs $subInd
                        if (-not [string]::IsNullOrEmpty($rt)) { [void]$resLines.Add($rt) }
                    }
                } elseif ($bNode.PSObject.Properties['Kind'] -and $bNode.Kind -ceq 'block') {
                    foreach ($bs in @($bNode.Body)) {
                        $rt = Format-PhpAstStatement $bs $subInd
                        if (-not [string]::IsNullOrEmpty($rt)) { [void]$resLines.Add($rt) }
                    }
                } else {
                    $rt = Format-PhpAstStatement $bNode $subInd
                    if (-not [string]::IsNullOrEmpty($rt)) { [void]$resLines.Add($rt) }
                }
                return ,$resLines.ToArray()
            }
            switch ($stmt.Kind) {
                'block' {
                    $bLines = [System.Collections.Generic.List[string]]::new()
                    foreach ($st in @($stmt.Body)) {
                        $rt = Format-PhpAstStatement $st $indent
                        if (-not [string]::IsNullOrEmpty($rt)) { [void]$bLines.Add($rt) }
                    }
                    return [string]::Join("`n", $bLines.ToArray())
                }
                { $_ -in @('class','classdef','interfacedef','traitdef') } {
                    $sb = [System.Text.StringBuilder]::new()
                    $skipTopClsAttrs = ($state.ContainsKey('AstExportSkipClassAttributes') -and [bool]$state['AstExportSkipClassAttributes'])
                    $state['AstExportSkipClassAttributes'] = $false
                    if (-not $skipTopClsAttrs -and $stmt.PSObject.Properties['Attributes'] -and $null -ne $stmt.Attributes -and @($stmt.Attributes).Count -gt 0) {
                        foreach ($aN in @($stmt.Attributes)) {
                            [void]$sb.Append($indent + (Format-PhpAstAttributes @($aN)) + "`n")
                        }
                    }
                    $prefix = ''
                    if ($stmt.Kind -ceq 'interfacedef') {
                        $hdr = $indent + 'interface ' + [string]$stmt.Name
                        if ($stmt.PSObject.Properties['Parents'] -and $null -ne $stmt.Parents -and @($stmt.Parents).Count -gt 0) {
                            $hdr += ' extends ' + [string]::Join(', ', @($stmt.Parents))
                        }
                    } elseif ($stmt.Kind -ceq 'traitdef') {
                        $hdr = $indent + 'trait ' + [string]$stmt.Name
                    } else {
                        if ($stmt.PSObject.Properties['Final'] -and [bool]$stmt.Final) { $prefix += 'final ' }
                        if ($stmt.PSObject.Properties['Abstract'] -and [bool]$stmt.Abstract) { $prefix += 'abstract ' }
                        if ($stmt.PSObject.Properties['Readonly'] -and [bool]$stmt.Readonly) { $prefix += 'readonly ' }
                        $hdr = $indent + $prefix + 'class ' + [string]$stmt.Name
                        if ($stmt.PSObject.Properties['Parent'] -and -not [string]::IsNullOrEmpty([string]$stmt.Parent)) {
                            $hdr += ' extends ' + [string]$stmt.Parent
                        }
                        if ($stmt.PSObject.Properties['Interfaces'] -and $null -ne $stmt.Interfaces -and @($stmt.Interfaces).Count -gt 0) {
                            $hdr += ' implements ' + [string]::Join(', ', @($stmt.Interfaces))
                        }
                    }
                    [void]$sb.Append($hdr + " {`n")
                    $mIndent = $indent + '    '
                    if ($stmt.PSObject.Properties['TraitUses'] -and $null -ne $stmt.TraitUses) {
                        foreach ($tu in @($stmt.TraitUses)) {
                            $tNames = [string]::Join(', ', @($tu.Names))
                            $tAdapts = if ($tu.PSObject.Properties['Adaptations'] -and $null -ne $tu.Adaptations) { @($tu.Adaptations) } else { @() }
                            if ($tAdapts.Count -eq 0) {
                                [void]$sb.Append($mIndent + 'use ' + $tNames + ";`n")
                            } else {
                                $aIndent = $mIndent + '    '
                                [void]$sb.Append($mIndent + 'use ' + $tNames + " {`n")
                                foreach ($ad in $tAdapts) {
                                    if ($ad.Kind -ceq 'insteadof') {
                                        [void]$sb.Append($aIndent + [string]$ad.Trait + '::' + [string]$ad.Method + ' insteadof ' + [string]::Join(', ', @($ad.Excluded)) + ";`n")
                                    } elseif ($ad.Kind -ceq 'alias') {
                                        $alPfx = if (-not [string]::IsNullOrEmpty([string]$ad.Trait)) { [string]$ad.Trait + '::' } else { '' }
                                        $alParts = [System.Collections.Generic.List[string]]::new()
                                        if ($ad.PSObject.Properties['Visibility'] -and -not [string]::IsNullOrEmpty([string]$ad.Visibility)) { [void]$alParts.Add([string]$ad.Visibility) }
                                        if ($ad.PSObject.Properties['Alias'] -and -not [string]::IsNullOrEmpty([string]$ad.Alias)) { [void]$alParts.Add([string]$ad.Alias) }
                                        [void]$sb.Append($aIndent + $alPfx + [string]$ad.Method + ' as ' + [string]::Join(' ', $alParts.ToArray()) + ";`n")
                                    }
                                }
                                [void]$sb.Append($mIndent + "}`n")
                            }
                        }
                    }
                    $constLines = [System.Collections.Generic.List[string]]::new()
                    if ($stmt.PSObject.Properties['Constants'] -and $null -ne $stmt.Constants) {
                        foreach ($cn in @($stmt.Constants)) {
                            if ($cn.PSObject.Properties['ContinueGroup'] -and [bool]$cn.ContinueGroup -and $constLines.Count -gt 0) {
                                $prevC = $constLines[$constLines.Count - 1]
                                if ($prevC.EndsWith(';')) { $prevC = $prevC.Substring(0, $prevC.Length - 1) }
                                $constLines[$constLines.Count - 1] = $prevC + ', ' + [string]$cn.Name + ' = ' + (Format-PhpAstExpression $cn.Value $mIndent) + ';'
                                continue
                            }
                            if ($cn.PSObject.Properties['Attributes'] -and $null -ne $cn.Attributes -and @($cn.Attributes).Count -gt 0) {
                                foreach ($aN in @($cn.Attributes)) {
                                    [void]$constLines.Add($mIndent + (Format-PhpAstAttributes @($aN)))
                                }
                            }
                            $cMods = [System.Collections.Generic.List[string]]::new()
                            $cVis = if ($cn.PSObject.Properties['Visibility'] -and -not [string]::IsNullOrEmpty([string]$cn.Visibility)) { [string]$cn.Visibility } else { 'public' }
                            [void]$cMods.Add($cVis)
                            if ($cn.PSObject.Properties['Final'] -and [bool]$cn.Final) { [void]$cMods.Add('final') }
                            [void]$cMods.Add('const')
                            if ($cn.PSObject.Properties['TypeName'] -and -not [string]::IsNullOrEmpty([string]$cn.TypeName)) {
                                [void]$cMods.Add([string]$cn.TypeName)
                            }
                            [void]$cMods.Add([string]$cn.Name + ' = ' + (Format-PhpAstExpression $cn.Value $mIndent))
                            [void]$constLines.Add($mIndent + [string]::Join(' ', $cMods.ToArray()) + ';')
                        }
                        foreach ($cl in $constLines) { [void]$sb.Append($cl + "`n") }
                    }
                    $propLines = [System.Collections.Generic.List[string]]::new()
                    foreach ($pr in @($stmt.Properties)) {
                        if ($pr.PSObject.Properties['Promoted'] -and [bool]$pr.Promoted) { continue }
                        if ($pr.PSObject.Properties['ContinueGroup'] -and [bool]$pr.ContinueGroup -and $propLines.Count -gt 0) {
                            $prevP = $propLines[$propLines.Count - 1]
                            if ($prevP.EndsWith(';')) { $prevP = $prevP.Substring(0, $prevP.Length - 1) }
                            $nextP = ', $' + [string]$pr.Name
                            if ($pr.PSObject.Properties['Default'] -and $null -ne $pr.Default) {
                                $nextP += ' = ' + (Format-PhpAstExpression $pr.Default $mIndent)
                            }
                            $propLines[$propLines.Count - 1] = $prevP + $nextP + ';'
                            continue
                        }
                        if ($pr.PSObject.Properties['Attributes'] -and $null -ne $pr.Attributes -and @($pr.Attributes).Count -gt 0) {
                            foreach ($aN in @($pr.Attributes)) {
                                [void]$propLines.Add($mIndent + (Format-PhpAstAttributes @($aN)))
                            }
                        }
                        $mods = [System.Collections.Generic.List[string]]::new()
                        $vis = if ($pr.PSObject.Properties['Visibility'] -and -not [string]::IsNullOrEmpty([string]$pr.Visibility)) { [string]$pr.Visibility } else { 'public' }
                        [void]$mods.Add($vis)
                        if ($pr.PSObject.Properties['SetVisibility'] -and -not [string]::IsNullOrEmpty([string]$pr.SetVisibility)) {
                            [void]$mods.Add([string]$pr.SetVisibility + '(set)')
                        }
                        if ($pr.PSObject.Properties['Abstract'] -and [bool]$pr.Abstract) { [void]$mods.Add('abstract') }
                        if ($pr.PSObject.Properties['Final'] -and [bool]$pr.Final) { [void]$mods.Add('final') }
                        if ($pr.PSObject.Properties['Static'] -and [bool]$pr.Static) { [void]$mods.Add('static') }
                        if ($pr.PSObject.Properties['Readonly'] -and [bool]$pr.Readonly) { [void]$mods.Add('readonly') }
                        if ($pr.PSObject.Properties['TypeName'] -and -not [string]::IsNullOrEmpty([string]$pr.TypeName)) {
                            [void]$mods.Add([string]$pr.TypeName)
                        }
                        [void]$mods.Add('$' + [string]$pr.Name)
                        $pLine = $mIndent + [string]::Join(' ', $mods.ToArray())
                        if ($pr.PSObject.Properties['Default'] -and $null -ne $pr.Default) {
                            $pLine += ' = ' + (Format-PhpAstExpression $pr.Default $mIndent)
                        }
                        $hasPrHooks = (($pr.PSObject.Properties['GetHook'] -and $null -ne $pr.GetHook) -or ($pr.PSObject.Properties['SetHook'] -and $null -ne $pr.SetHook))
                        if ($hasPrHooks) {
                            $pLine += ' ' + (Format-PhpAstHooksBlock $pr.GetHook $pr.SetHook $mIndent)
                        } else {
                            $pLine += ';'
                        }
                        [void]$propLines.Add($pLine)
                    }
                    foreach ($pl in $propLines) { [void]$sb.Append($pl + "`n") }
                    foreach ($m in @($stmt.Methods)) {
                        if ($m.PSObject.Properties['Attributes'] -and $null -ne $m.Attributes -and @($m.Attributes).Count -gt 0) {
                            foreach ($aN in @($m.Attributes)) {
                                [void]$sb.Append($mIndent + (Format-PhpAstAttributes @($aN)) + "`n")
                            }
                        }
                        $mMods = [System.Collections.Generic.List[string]]::new()
                        $mVis = if ($m.PSObject.Properties['Visibility'] -and -not [string]::IsNullOrEmpty([string]$m.Visibility)) { [string]$m.Visibility } else { 'public' }
                        [void]$mMods.Add($mVis)
                        if ($m.PSObject.Properties['Abstract'] -and [bool]$m.Abstract) { [void]$mMods.Add('abstract') }
                        if ($m.PSObject.Properties['Final'] -and [bool]$m.Final) { [void]$mMods.Add('final') }
                        if ($m.PSObject.Properties['Static'] -and [bool]$m.Static) { [void]$mMods.Add('static') }
                        $mRef = if ($m.PSObject.Properties['ReturnByRef'] -and [bool]$m.ReturnByRef) { '&' } else { '' }
                        $mpParts = [System.Collections.Generic.List[string]]::new()
                        foreach ($p in @($m.Params)) {
                            $pSegs = [System.Collections.Generic.List[string]]::new()
                            if ($p.PSObject.Properties['Attributes'] -and $null -ne $p.Attributes -and @($p.Attributes).Count -gt 0) {
                                [void]$pSegs.Add((Format-PhpAstAttributes $p.Attributes))
                            }
                            if ($p.PSObject.Properties['Promoted'] -and [bool]$p.Promoted) {
                                $pVis = if ($p.PSObject.Properties['Visibility'] -and -not [string]::IsNullOrEmpty([string]$p.Visibility)) { [string]$p.Visibility } else { 'public' }
                                [void]$pSegs.Add($pVis)
                                if ($p.PSObject.Properties['SetVisibility'] -and -not [string]::IsNullOrEmpty([string]$p.SetVisibility)) {
                                    [void]$pSegs.Add([string]$p.SetVisibility + '(set)')
                                }
                                if ($p.PSObject.Properties['Final'] -and [bool]$p.Final) { [void]$pSegs.Add('final') }
                                if ($p.PSObject.Properties['Readonly'] -and [bool]$p.Readonly) { [void]$pSegs.Add('readonly') }
                            }
                            if (-not [string]::IsNullOrEmpty([string]$p.TypeName)) {
                                [void]$pSegs.Add([string]$p.TypeName)
                            }
                            $pVarTok = ''
                            if ([bool]$p.ByRef) { $pVarTok += '&' }
                            if ([bool]$p.Variadic) { $pVarTok += '...' }
                            $pVarTok += '$' + [string]$p.Name
                            [void]$pSegs.Add($pVarTok)
                            $ps = [string]::Join(' ', $pSegs.ToArray())
                            if ($null -ne $p.Default) { $ps += ' = ' + (Format-PhpAstExpression $p.Default) }
                            $hasPHooks = (($p.PSObject.Properties['GetHook'] -and $null -ne $p.GetHook) -or ($p.PSObject.Properties['SetHook'] -and $null -ne $p.SetHook))
                            if ($hasPHooks) {
                                $ps += ' ' + (Format-PhpAstHooksBlock $p.GetHook $p.SetHook $mIndent)
                            }
                            [void]$mpParts.Add($ps)
                        }
                        $retSuffix = if ($m.PSObject.Properties['ReturnType'] -and -not [string]::IsNullOrEmpty([string]$m.ReturnType)) { ': ' + [string]$m.ReturnType } else { '' }
                        $mSig = $mIndent + [string]::Join(' ', $mMods.ToArray()) + ' function ' + $mRef + [string]$m.Name + '(' + [string]::Join(', ', $mpParts.ToArray()) + ')' + $retSuffix
                        $mBody = if ($m.PSObject.Properties['Body']) { $m.Body } else { $null }
                        if (($m.PSObject.Properties['Abstract'] -and [bool]$m.Abstract) -or $null -eq $mBody) {
                            [void]$sb.Append($mSig + ";`n`n")
                        } else {
                            $mBodyLines = & $fmtBodyLines $mBody ($mIndent + '    ')
                            [void]$sb.Append($mSig + " {`n")
                            if ($mBodyLines.Count -gt 0) {
                                [void]$sb.Append([string]::Join("`n", $mBodyLines) + "`n")
                            }
                            [void]$sb.Append($mIndent + "}`n`n")
                        }
                    }
                    [void]$sb.Append($indent + "}`n")
                    return $sb.ToString()
                }
                'enumdef' {
                    $sb = [System.Text.StringBuilder]::new()
                    if ($stmt.PSObject.Properties['Attributes'] -and $null -ne $stmt.Attributes -and @($stmt.Attributes).Count -gt 0) {
                        $inAttrEx = ($state.ContainsKey('AstExportInAttribute') -and [bool]$state['AstExportInAttribute'])
                        $state['AstExportInAttribute'] = $true
                        try {
                            foreach ($aNode in @($stmt.Attributes)) {
                                [void]$sb.Append($indent + (Format-PhpAstAttributes @($aNode)) + "`n")
                            }
                        } finally { $state['AstExportInAttribute'] = $inAttrEx }
                    }
                    $hdr = $indent + 'enum ' + [string]$stmt.Name
                    if ($stmt.PSObject.Properties['BackingType'] -and -not [string]::IsNullOrEmpty([string]$stmt.BackingType)) {
                        $hdr += ': ' + [string]$stmt.BackingType
                    }
                    if ($stmt.PSObject.Properties['Interfaces'] -and $null -ne $stmt.Interfaces -and @($stmt.Interfaces).Count -gt 0) {
                        $hdr += ' implements ' + [string]::Join(', ', @($stmt.Interfaces))
                    }
                    [void]$sb.Append($hdr + " {`n")
                    $mIndent = $indent + '    '
                    foreach ($cs in @($stmt.Cases)) {
                        if ($cs.PSObject.Properties['Attributes'] -and $null -ne $cs.Attributes -and @($cs.Attributes).Count -gt 0) {
                            $inAttrEx = ($state.ContainsKey('AstExportInAttribute') -and [bool]$state['AstExportInAttribute'])
                            $state['AstExportInAttribute'] = $true
                            try {
                                foreach ($ca in @($cs.Attributes)) {
                                    [void]$sb.Append($mIndent + (Format-PhpAstAttributes @($ca)) + "`n")
                                }
                            } finally { $state['AstExportInAttribute'] = $inAttrEx }
                        }
                        $cLine = $mIndent + 'case ' + [string]$cs.Name
                        if ($cs.PSObject.Properties['Value'] -and $null -ne $cs.Value) {
                            $cLine += ' = ' + (Format-PhpAstExpression $cs.Value)
                        }
                        [void]$sb.Append($cLine + ";`n")
                    }
                    foreach ($m in @($stmt.Methods)) {
                        $mVis = if ($m.PSObject.Properties['Visibility'] -and -not [string]::IsNullOrEmpty([string]$m.Visibility)) { [string]$m.Visibility + ' ' } else { 'public ' }
                        $mSt = if ($m.PSObject.Properties['Static'] -and [bool]$m.Static) { 'static ' } else { '' }
                        $mpParts = [System.Collections.Generic.List[string]]::new()
                        foreach ($p in @($m.Params)) {
                            $ps = ''
                            if (-not [string]::IsNullOrEmpty([string]$p.TypeName)) { $ps += [string]$p.TypeName + ' ' }
                            if ([bool]$p.ByRef) { $ps += '&' }
                            if ([bool]$p.Variadic) { $ps += '...' }
                            $ps += '$' + [string]$p.Name
                            if ($null -ne $p.Default) { $ps += ' = ' + (Format-PhpAstExpression $p.Default) }
                            [void]$mpParts.Add($ps)
                        }
                        $mBody = if ($m.PSObject.Properties['Body']) { $m.Body } else { $null }
                        $mBodyLines = [System.Collections.Generic.List[string]]::new()
                        if ($null -ne $mBody -and $mBody.PSObject.Properties['Body']) {
                            foreach ($bs in @($mBody.Body)) {
                                $rt = Format-PhpAstStatement $bs ($mIndent + '    ')
                                if (-not [string]::IsNullOrEmpty($rt)) { [void]$mBodyLines.Add($rt) }
                            }
                        }
                        [void]$sb.Append($mIndent + $mVis + $mSt + 'function ' + [string]$m.Name + '(' + [string]::Join(', ', $mpParts.ToArray()) + ") {`n")
                        if ($mBodyLines.Count -gt 0) {
                            [void]$sb.Append([string]::Join("`n", $mBodyLines.ToArray()) + "`n")
                        }
                        [void]$sb.Append($mIndent + "}`n`n")
                    }
                    [void]$sb.Append($indent + "}`n")
                    return $sb.ToString()
                }
                'globaldecl' {
                    $gLines = [System.Collections.Generic.List[string]]::new()
                    $gTargets = if ($stmt.PSObject.Properties['Targets'] -and $null -ne $stmt.Targets -and @($stmt.Targets).Count -gt 0) {
                        @($stmt.Targets)
                    } else {
                        @(foreach ($gn in @($stmt.Names)) { [pscustomobject]@{ Kind='variable'; Name=$gn } })
                    }
                    foreach ($gt in $gTargets) {
                        [void]$gLines.Add($indent + 'global ' + (Format-PhpAstExpression $gt $indent) + ';')
                    }
                    return [string]::Join("`n", $gLines.ToArray())
                }
                'staticdecl' {
                    $sLines = [System.Collections.Generic.List[string]]::new()
                    foreach ($sd in @($stmt.Decls)) {
                        $sLine = $indent + 'static $' + [string]$sd.Name
                        if ($null -ne $sd.Init) {
                            $sLine += ' = ' + (Format-PhpAstExpression $sd.Init $indent)
                        }
                        [void]$sLines.Add($sLine + ';')
                    }
                    return [string]::Join("`n", $sLines.ToArray())
                }
                'print' { return ($indent + 'print ' + (Format-PhpAstExpression $stmt.Expr $indent) + ';') }
                'for' {
                    $initParts = @(foreach ($im in @($stmt.Init)) { $t = & $fmtInlineStmt $im $indent; if (-not [string]::IsNullOrEmpty($t)) { $t } })
                    $testTxt = if ($null -ne $stmt.Test) { Format-PhpAstExpression $stmt.Test $indent } else { '' }
                    $updParts = @(foreach ($um in @($stmt.Update)) { $t = & $fmtInlineStmt $um $indent; if (-not [string]::IsNullOrEmpty($t)) { $t } })
                    $hdr = $indent + 'for (' + [string]::Join(', ', $initParts) + '; ' + $testTxt + '; ' + [string]::Join(', ', $updParts) + ') {'
                    $fLines = & $fmtBodyLines $stmt.Body ($indent + '    ')
                    if ($fLines.Count -gt 0) {
                        return ($hdr + "`n" + [string]::Join("`n", $fLines) + "`n" + $indent + '}')
                    }
                    return ($hdr + "`n" + $indent + '}')
                }
                'foreach' {
                    $iterTxt = Format-PhpAstExpression $stmt.Iter $indent
                    $kPart = if ($stmt.PSObject.Properties['KeyTarget'] -and $null -ne $stmt.KeyTarget) {
                        (Format-PhpAstExpression $stmt.KeyTarget $indent) + ' => '
                    } elseif ($stmt.PSObject.Properties['KeyName'] -and -not [string]::IsNullOrEmpty([string]$stmt.KeyName)) {
                        '$' + [string]$stmt.KeyName + ' => '
                    } else { '' }
                    $vBody = if ($stmt.PSObject.Properties['ValueTarget'] -and $null -ne $stmt.ValueTarget) {
                        Format-PhpAstExpression $stmt.ValueTarget $indent
                    } else {
                        '$' + [string]$stmt.ValueName
                    }
                    $vPart = $(if ($stmt.PSObject.Properties['ByReference'] -and [bool]$stmt.ByReference) { '&' } else { '' }) + $vBody
                    $hdr = $indent + 'foreach (' + $iterTxt + ' as ' + $kPart + $vPart + ') {'
                    $feLines = & $fmtBodyLines $stmt.Body ($indent + '    ')
                    if ($feLines.Count -gt 0) {
                        return ($hdr + "`n" + [string]::Join("`n", $feLines) + "`n" + $indent + '}')
                    }
                    return ($hdr + "`n" + $indent + '}')
                }
                'while' {
                    $hdr = $indent + 'while (' + (Format-PhpAstExpression $stmt.Test $indent) + ') {'
                    $wLines = & $fmtBodyLines $stmt.Body ($indent + '    ')
                    if ($wLines.Count -gt 0) {
                        return ($hdr + "`n" + [string]::Join("`n", $wLines) + "`n" + $indent + '}')
                    }
                    return ($hdr + "`n" + $indent + '}')
                }
                'do' {
                    $dLines = & $fmtBodyLines $stmt.Body ($indent + '    ')
                    $hdr = $indent + 'do {'
                    $tail = $indent + '} while (' + (Format-PhpAstExpression $stmt.Test $indent) + ');'
                    if ($dLines.Count -gt 0) {
                        return ($hdr + "`n" + [string]::Join("`n", $dLines) + "`n" + $tail)
                    }
                    return ($hdr + "`n" + $tail)
                }
                'if' {
                    $isb = [System.Text.StringBuilder]::new()
                    [void]$isb.Append($indent + 'if (' + (Format-PhpAstExpression $stmt.Test $indent) + ") {`n")
                    $yLines = & $fmtBodyLines $stmt.Yes ($indent + '    ')
                    if ($yLines.Count -gt 0) {
                        [void]$isb.Append([string]::Join("`n", $yLines) + "`n")
                    }
                    $curNo = $stmt.No
                    while ($null -ne $curNo -and $curNo.PSObject.Properties['Kind'] -and $curNo.Kind -ceq 'if') {
                        $kw = if ($curNo.PSObject.Properties['ElseIfKeyword'] -and [bool]$curNo.ElseIfKeyword) { 'elseif' } else { 'else if' }
                        [void]$isb.Append($indent + '} ' + $kw + ' (' + (Format-PhpAstExpression $curNo.Test $indent) + ") {`n")
                        $cyLines = & $fmtBodyLines $curNo.Yes ($indent + '    ')
                        if ($cyLines.Count -gt 0) {
                            [void]$isb.Append([string]::Join("`n", $cyLines) + "`n")
                        }
                        $curNo = $curNo.No
                    }
                    if ($null -ne $curNo) {
                        [void]$isb.Append($indent + "} else {`n")
                        $eLines = & $fmtBodyLines $curNo ($indent + '    ')
                        if ($eLines.Count -gt 0) {
                            [void]$isb.Append([string]::Join("`n", $eLines) + "`n")
                        }
                    }
                    [void]$isb.Append($indent + '}')
                    return $isb.ToString()
                }
                'switch' {
                    $ssb = [System.Text.StringBuilder]::new()
                    $cIndent = $indent + '    '
                    $cbIndent = $cIndent + '    '
                    [void]$ssb.Append($indent + 'switch (' + (Format-PhpAstExpression $stmt.Subject $indent) + ") {`n")
                    foreach ($cs in @($stmt.Cases)) {
                        if ($cs.IsDefault) {
                            [void]$ssb.Append($cIndent + "default:`n")
                        } else {
                            [void]$ssb.Append($cIndent + 'case ' + (Format-PhpAstExpression $cs.Test $cIndent) + ":`n")
                        }
                        $csLines = & $fmtBodyLines $cs.Body $cbIndent
                        if ($csLines.Count -gt 0) {
                            [void]$ssb.Append([string]::Join("`n", $csLines) + "`n")
                        }
                    }
                    [void]$ssb.Append($indent + '}')
                    return $ssb.ToString()
                }
                'loopcontrol' {
                    $actTxt = [string]$stmt.Action
                    $lvl = if ($stmt.PSObject.Properties['Levels']) { [long]$stmt.Levels } else { [long]1 }
                    if ($lvl -gt 1) { return ($indent + $actTxt + ' ' + $lvl + ';') }
                    return ($indent + $actTxt + ';')
                }
                'label' { return ($indent + [string]$stmt.Name + ':') }
                'goto'  { return ($indent + 'goto ' + [string]$stmt.Label + ';') }
                'try' {
                    $tsb = [System.Text.StringBuilder]::new()
                    [void]$tsb.Append($indent + "try {`n")
                    $tbLines = & $fmtBodyLines $stmt.Body ($indent + '    ')
                    if ($tbLines.Count -gt 0) { [void]$tsb.Append([string]::Join("`n", $tbLines) + "`n") }
                    foreach ($ct in @($stmt.Catches)) {
                        $tStr = [string]::Join('|', @($ct.Types))
                        $vStr = if (-not [string]::IsNullOrEmpty([string]$ct.Var)) { ' $' + [string]$ct.Var } else { '' }
                        [void]$tsb.Append($indent + '} catch (' + $tStr + $vStr + ") {`n")
                        $chLines = & $fmtBodyLines $ct.Body ($indent + '    ')
                        if ($chLines.Count -gt 0) { [void]$tsb.Append([string]::Join("`n", $chLines) + "`n") }
                    }
                    if ($null -ne $stmt.Finally) {
                        [void]$tsb.Append($indent + "} finally {`n")
                        $fnLines = & $fmtBodyLines $stmt.Finally ($indent + '    ')
                        if ($fnLines.Count -gt 0) { [void]$tsb.Append([string]::Join("`n", $fnLines) + "`n") }
                    }
                    [void]$tsb.Append($indent + '}')
                    return $tsb.ToString()
                }
                'strict_declare' {
                    $dEntries = [System.Collections.Generic.List[string]]::new()
                    foreach ($de in @($stmt.Entries)) {
                        $deExpr = if ($de.PSObject.Properties['Expression']) { $de.Expression } else { $de.Value }
                        [void]$dEntries.Add([string]$de.Name + ' = ' + (Format-PhpAstExpression $deExpr $indent))
                    }
                    $hdr = $indent + 'declare(' + [string]::Join(', ', $dEntries.ToArray()) + ')'
                    if ($stmt.PSObject.Properties['BlockMode'] -and [bool]$stmt.BlockMode) {
                        $dbLines = & $fmtBodyLines $stmt.Body ($indent + '    ')
                        if ($dbLines.Count -gt 0) {
                            return ($hdr + " {`n" + [string]::Join("`n", $dbLines) + "`n" + $indent + '}')
                        }
                        return ($hdr + " {`n" + $indent + '}')
                    }
                    return ($hdr + ';')
                }
                'exprstmt' { return ($indent + (Format-PhpAstExpression $stmt.Expr $indent) + ';') }
                'assign' { return ($indent + (Format-PhpAstExpression $stmt.Target $indent) + ' ' + [string]$stmt.Op + ' ' + (Format-PhpAstExpression $stmt.Value $indent) + ';') }
                'return' {
                    if ($null -eq $stmt.Expr) { return ($indent + 'return;') }
                    return ($indent + 'return ' + (Format-PhpAstExpression $stmt.Expr $indent) + ';')
                }
                'echo' {
                    $eParts = [System.Collections.Generic.List[string]]::new()
                    foreach ($ee in @(if ($stmt.PSObject.Properties['Args']) { $stmt.Args } else { $stmt.Exprs })) { [void]$eParts.Add((Format-PhpAstExpression $ee $indent)) }
                    return ($indent + 'echo ' + [string]::Join(', ', $eParts.ToArray()) + ';')
                }
                default { return '' }
            }
        }
        function Format-PhpAstDoubleString([string]$raw) {
            $dsb = [System.Text.StringBuilder]::new($raw.Length)
            $idx = 0
            while ($idx -lt $raw.Length) {
                $ch = $raw[$idx]
                if ($ch -ceq '\' -and ($idx + 1) -lt $raw.Length) {
                    [void]$dsb.Append($raw.Substring($idx, 2))
                    $idx += 2
                    continue
                }
                if ($ch -ceq '{' -and ($idx + 1) -lt $raw.Length -and $raw[$idx + 1] -ceq '$') {
                    $bDepth = 0
                    $endIdx = $idx
                    while ($endIdx -lt $raw.Length) {
                        $bc = $raw[$endIdx]
                        if ($bc -ceq '\' -and ($endIdx + 1) -lt $raw.Length) { $endIdx += 2; continue }
                        if ($bc -ceq '{') { $bDepth++ }
                        elseif ($bc -ceq '}') { $bDepth--; if ($bDepth -eq 0) { break } }
                        $endIdx++
                    }
                    if ($bDepth -eq 0 -and $endIdx -lt $raw.Length) {
                        [void]$dsb.Append($raw.Substring($idx, $endIdx - $idx + 1))
                        $idx = $endIdx + 1
                        continue
                    }
                }
                if ($ch -ceq '$' -and ($idx + 1) -lt $raw.Length -and $raw[$idx + 1] -ceq '{') {
                    $bDepth = 1
                    $j = $idx + 2
                    while ($j -lt $raw.Length -and $bDepth -gt 0) {
                        $bc = $raw[$j]
                        if ($bc -ceq '\' -and ($j + 1) -lt $raw.Length) { $j += 2; continue }
                        if ($bc -ceq '{') { $bDepth++ }
                        elseif ($bc -ceq '}') { $bDepth-- }
                        if ($bDepth -gt 0) { $j++ }
                    }
                    if ($bDepth -eq 0 -and $j -lt $raw.Length) {
                        $inner = $raw.Substring($idx + 2, $j - ($idx + 2))
                        if ($inner.Length -ge 2 -and $inner.StartsWith("'") -and $inner.EndsWith("'") -and $inner.IndexOf("'", 1, $inner.Length - 2) -lt 0) {
                            [void]$dsb.Append('${' + $inner.Substring(1, $inner.Length - 2) + '}')
                        } elseif ($inner.StartsWith('$')) {
                            [void]$dsb.Append('{${' + $inner + '}}')
                        } else {
                            [void]$dsb.Append('{$' + $inner + '}')
                        }
                        $idx = $j + 1
                        continue
                    }
                }
                if ($ch -ceq '$' -and ($idx + 1) -lt $raw.Length -and $raw[$idx + 1] -cmatch '[A-Za-z_\x80-\uffff]') {
                    $vEnd = $idx + 2
                    while ($vEnd -lt $raw.Length -and $raw[$vEnd] -cmatch '[A-Za-z_0-9\x80-\uffff]') { $vEnd++ }
                    if ($vEnd -lt $raw.Length -and $raw[$vEnd] -ceq '[') {
                        $bkEnd = $raw.IndexOf(']', $vEnd + 1)
                        if ($bkEnd -gt ($vEnd + 1)) {
                            [void]$dsb.Append('{' + $raw.Substring($idx, $bkEnd - $idx + 1) + '}')
                            $idx = $bkEnd + 1
                            continue
                        }
                    }
                }
                [void]$dsb.Append($ch)
                $idx++
            }
            return $dsb.ToString()
        }
        function Format-PhpAstExpression($node, [string]$indent = '') {
            if ($null -eq $node) { return 'null' }
            if (-not $node.PSObject.Properties['Kind']) { return '' }
            $inAttrEx = ($state.ContainsKey('AstExportInAttribute') -and [bool]$state['AstExportInAttribute'])
            switch ($node.Kind) {
                'literal' {
                    $v = $node.Value
                    if ($null -eq $v) { return 'null' }
                    if ($v -is [bool]) { if ($v) { return 'true' }; return 'false' }
                    if ($v -is [long]) { return (To-PhpText $v) }
                    if ($v -is [double]) {
                        if ([double]::IsNaN($v)) { return 'NAN' }
                        if ([double]::IsPositiveInfinity($v)) { return 'INF' }
                        if ([double]::IsNegativeInfinity($v)) { return '-INF' }
                        $fTxt = To-PhpText $v
                        if ($fTxt -cmatch '^-?[0-9]+$') { return ($fTxt + '.0') }
                        return $fTxt
                    }
                    if (Is-PhpStringValue $v) { return (Format-PhpAstSingleQuoted (Get-PhpHostText $v)) }
                    return (To-PhpText $v)
                }
                'double_string' {
                    $raw = [string]$node.Raw
                    if ($raw.Length -ge 2 -and $raw.StartsWith('"') -and $raw.EndsWith('"') -and $raw.IndexOf('$') -lt 0 -and $raw.IndexOf('\') -lt 0) {
                        return (Format-PhpAstSingleQuoted $raw.Substring(1, $raw.Length - 2))
                    }
                    return (Format-PhpAstDoubleString $raw)
                }
                'shell_exec' { return [string]$node.Raw }
                'variable' { return ('$' + [string]$node.Name) }
                'dynamic_variable' {
                    if ($node.NameExpr.Kind -ceq 'variable') { return ('$$' + [string]$node.NameExpr.Name) }
                    return ('${' + (Format-PhpAstExpression $node.NameExpr $indent) + '}')
                }
                'class_name' {
                    if (-not $inAttrEx -and $node.PSObject.Properties['SourceName'] -and -not [string]::IsNullOrEmpty([string]$node.SourceName)) {
                        return [string]$node.SourceName
                    }
                    $cDisp = [string]$node.Name
                    if ($inAttrEx -and $cDisp -inotmatch '^(?:self|parent|static)$' -and -not $cDisp.StartsWith('\')) {
                        $cDisp = '\' + $cDisp
                    }
                    return $cDisp
                }
                'clone' { return ('\clone(' + (Format-PhpAstExpression $node.Arg $indent) + ')') }
                'cli_exit' { return '\exit()' }
                'source_construct' {
                    if ($node.Construct -ceq 'eval') { return ('eval(' + (Format-PhpAstExpression $node.Operand $indent) + ')') }
                    return ([string]$node.Construct + ' (' + (Format-PhpAstExpression $node.Operand $indent) + ')')
                }
                'update' {
                    $tStr = Format-PhpAstExpression $node.Target $indent
                    if ($node.PSObject.Properties['Prefix'] -and [bool]$node.Prefix) { return ([string]$node.Op + $tStr) }
                    return ($tStr + [string]$node.Op)
                }
                'yield' {
                    if ($null -ne $node.Key -and $null -ne $node.Value) {
                        return ('yield ' + (Format-PhpAstExpression $node.Key $indent) + ' => ' + (Format-PhpAstExpression $node.Value $indent))
                    }
                    if ($null -ne $node.Value) {
                        return ('yield ' + (Format-PhpAstExpression $node.Value $indent))
                    }
                    return 'yield'
                }
                'yield_from' { return ('yield from ' + (Format-PhpAstExpression $node.Expr $indent)) }
                'print' { return ('print ' + (Format-PhpAstExpression $node.Expr $indent)) }
                'call' {
                    $fnDisp = [string]$node.Name
                    if (-not $inAttrEx -and $node.PSObject.Properties['SourceName'] -and -not [string]::IsNullOrEmpty([string]$node.SourceName)) {
                        $fnDisp = [string]$node.SourceName
                    } elseif (-not $inAttrEx -and $node.PSObject.Properties['Fallback'] -and -not [string]::IsNullOrEmpty([string]$node.Fallback)) {
                        $fnDisp = [string]$node.Fallback
                    } elseif ($inAttrEx -and $node.PSObject.Properties['LeadingSlash'] -and [bool]$node.LeadingSlash -and -not $fnDisp.StartsWith('\')) {
                        $fnDisp = '\' + $fnDisp
                    }
                    if ($fnDisp -ceq 'clone') { $fnDisp = '\clone' }
                    elseif ($fnDisp -ieq 'exit' -or $fnDisp -ieq 'die') { $fnDisp = '\exit' }
                    return ($fnDisp + '(' + (Format-PhpAstArgList $node.Args) + ')')
                }
                'first_class_function' {
                    $fnDisp = [string]$node.Name
                    if (-not $inAttrEx -and $node.PSObject.Properties['SourceName'] -and -not [string]::IsNullOrEmpty([string]$node.SourceName)) {
                        $fnDisp = [string]$node.SourceName
                    } elseif (-not $inAttrEx -and $node.PSObject.Properties['Fallback'] -and -not [string]::IsNullOrEmpty([string]$node.Fallback)) {
                        $fnDisp = [string]$node.Fallback
                    } elseif ($inAttrEx -and $node.PSObject.Properties['LeadingSlash'] -and [bool]$node.LeadingSlash -and -not $fnDisp.StartsWith('\')) {
                        $fnDisp = '\' + $fnDisp
                    }
                    if ($fnDisp -ceq 'clone') { $fnDisp = '\clone' }
                    return ($fnDisp + '(...)')
                }
                'method' {
                    $sep = if ([bool]$node.NullSafe) { '?->' } else { '->' }
                    $mName = if ($node.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$node.Name)) { [string]$node.Name } else { '{' + (Format-PhpAstExpression $node.NameExpr $indent) + '}' }
                    return ((Format-PhpAstExpression $node.Base $indent) + $sep + $mName + '(' + (Format-PhpAstArgList $node.Args) + ')')
                }
                'first_class_method' {
                    $sep = if ([bool]$node.NullSafe) { '?->' } else { '->' }
                    return ((Format-PhpAstExpression $node.Base $indent) + $sep + [string]$node.Name + '(...)')
                }
                'static_method' {
                    $mName = if ($node.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$node.Name)) {
                        [string]$node.Name
                    } elseif ($node.NameExpr.Kind -ceq 'dynamic_variable') {
                        Format-PhpAstExpression $node.NameExpr $indent
                    } elseif ($node.NameExpr.Kind -ceq 'variable') {
                        '$' + [string]$node.NameExpr.Name
                    } else {
                        '{' + (Format-PhpAstExpression $node.NameExpr $indent) + '}'
                    }
                    return ((Format-PhpAstExpression $node.Base $indent) + '::' + $mName + '(' + (Format-PhpAstArgList $node.Args) + ')')
                }
                'first_class_static' {
                    return ((Format-PhpAstExpression $node.Base $indent) + '::' + [string]$node.Name + '(...)')
                }
                'parent_hook_call' {
                    return ('parent::$' + [string]$node.PropName + '::' + [string]$node.HookName + '(' + (Format-PhpAstArgList $node.Args) + ')')
                }
                'invoke' {
                    $cTxt = Format-PhpAstExpression $node.Callee $indent
                    if ($node.Callee.Kind -in @('closure','binary','ternary','assign_expr')) { $cTxt = '(' + $cTxt + ')' }
                    return ($cTxt + '(' + (Format-PhpAstArgList $node.Args) + ')')
                }
                'first_class_invoke' {
                    $cTxt = Format-PhpAstExpression $node.Callee $indent
                    if ($node.Callee.Kind -in @('closure','binary','ternary','assign_expr')) { $cTxt = '(' + $cTxt + ')' }
                    return ($cTxt + '(...)')
                }
                'property' {
                    $sep = if ([bool]$node.NullSafe) { '?->' } else { '->' }
                    $pName = if ($node.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$node.Name)) { [string]$node.Name } else { '{' + (Format-PhpAstExpression $node.NameExpr $indent) + '}' }
                    return ((Format-PhpAstExpression $node.Base $indent) + $sep + $pName)
                }
                'static_property' {
                    $pTxt = if ($node.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$node.Name)) {
                        '$' + [string]$node.Name
                    } elseif ($node.NameExpr.Kind -ceq 'variable') {
                        '$$' + [string]$node.NameExpr.Name
                    } elseif ($node.NameExpr.Kind -ceq 'dynamic_variable') {
                        Format-PhpAstExpression $node.NameExpr $indent
                    } else {
                        '${' + (Format-PhpAstExpression $node.NameExpr $indent) + '}'
                    }
                    return ((Format-PhpAstExpression $node.Base $indent) + '::' + $pTxt)
                }
                'class_const' {
                    $cTxt = if ($node.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$node.Name)) { [string]$node.Name } else { '{' + (Format-PhpAstExpression $node.NameExpr $indent) + '}' }
                    return ((Format-PhpAstExpression $node.Base $indent) + '::' + $cTxt)
                }
                'index' {
                    $kTxt = if ($null -eq $node.Key) { '' } else { Format-PhpAstExpression $node.Key $indent }
                    return ((Format-PhpAstExpression $node.Base $indent) + '[' + $kTxt + ']')
                }
                'array' {
                    $items = [System.Collections.Generic.List[string]]::new()
                    foreach ($e in @($node.Entries)) {
                        if ($e.PSObject.Properties['Skipped'] -and [bool]$e.Skipped) { [void]$items.Add(''); continue }
                        if ($e.PSObject.Properties['Spread'] -and [bool]$e.Spread) {
                            [void]$items.Add(('...' + (Format-PhpAstExpression $e.Value $indent)))
                            continue
                        }
                        $refPfx = if ($e.PSObject.Properties['ByReference'] -and [bool]$e.ByReference) { '&' } else { '' }
                        $valTxt = $refPfx + (Format-PhpAstExpression $e.Value $indent)
                        if ($null -ne $e.Key) {
                            [void]$items.Add(((Format-PhpAstExpression $e.Key $indent) + ' => ' + $valTxt))
                        } else {
                            [void]$items.Add($valTxt)
                        }
                    }
                    return ('[' + [string]::Join(', ', $items.ToArray()) + ']')
                }
                'closure' {
                    if ($state.ContainsKey('AstExportInReflectionAttribute') -and [bool]$state['AstExportInReflectionAttribute']) {
                        $clLn = if ($node.PSObject.Properties['DefinitionLine'] -and $null -ne $node.DefinitionLine) { [long]$node.DefinitionLine } else { [long]0 }
                        $expTgt = if ($state.ContainsKey('AstExportTargetCallable')) { [string]$state['AstExportTargetCallable'] } else { '' }
                        $clScope = if ($expTgt.Length -gt 0 -and $expTgt -cne '{main}') {
                            if ($expTgt.StartsWith('{closure:', [System.StringComparison]::Ordinal) -or $expTgt.EndsWith('()', [System.StringComparison]::Ordinal)) { $expTgt } else { $expTgt + '()' }
                        } elseif ($node.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$node.SourcePath)) {
                            [string]$node.SourcePath
                        } else {
                            [string]$state.ScriptName
                        }
                        return ('Closure({closure:' + $clScope + ':' + $clLn + '})')
                    }
                    $pParts = [System.Collections.Generic.List[string]]::new()
                    foreach ($p in @($node.Params)) {
                        $ps = ''
                        if ($p.PSObject.Properties['Attributes'] -and $null -ne $p.Attributes -and @($p.Attributes).Count -gt 0) {
                            $ps += (Format-PhpAstAttributes $p.Attributes) + ' '
                        }
                        $pTypeTxt = if ($p.PSObject.Properties['SourceTypeName']) { [string]$p.SourceTypeName } else { [string]$p.TypeName }
                        $pDefNode = if ($p.PSObject.Properties['SourceDefault']) { $p.SourceDefault } else { $p.Default }
                        if (-not [string]::IsNullOrEmpty($pTypeTxt)) { $ps += $pTypeTxt + ' ' }
                        if ([bool]$p.ByRef) { $ps += '&' }
                        if ([bool]$p.Variadic) { $ps += '...' }
                        $ps += '$' + [string]$p.Name
                        if ($null -ne $pDefNode) { $ps += ' = ' + (Format-PhpAstExpression $pDefNode $indent) }
                        [void]$pParts.Add($ps)
                    }
                    $attrPfx = if ($node.PSObject.Properties['Attributes'] -and $null -ne $node.Attributes -and @($node.Attributes).Count -gt 0) {
                        (Format-PhpAstAttributes $node.Attributes) + ' '
                    } else { '' }
                    $stPfx = if ($node.PSObject.Properties['Static'] -and [bool]$node.Static) { 'static ' } else { '' }
                    $retByRefPfx = if ($node.PSObject.Properties['ReturnByRef'] -and [bool]$node.ReturnByRef) { '&' } else { '' }
                    $useClause = ''
                    if (-not [bool]$node.Arrow -and $node.PSObject.Properties['Captures'] -and $null -ne $node.Captures -and @($node.Captures).Count -gt 0) {
                        $cParts = [System.Collections.Generic.List[string]]::new()
                        foreach ($cap in @($node.Captures)) {
                            [void]$cParts.Add($(if ([bool]$cap.ByRef) { '&$' } else { '$' }) + [string]$cap.Name)
                        }
                        $useClause = ' use(' + [string]::Join(', ', $cParts.ToArray()) + ')'
                    }
                    $retTypeSfx = if ($node.PSObject.Properties['ReturnType'] -and -not [string]::IsNullOrEmpty([string]$node.ReturnType)) { ': ' + [string]$node.ReturnType } else { '' }
                    if ([bool]$node.Arrow) {
                        return ($attrPfx + $stPfx + 'fn' + $retByRefPfx + '(' + [string]::Join(', ', $pParts.ToArray()) + ')' + $retTypeSfx + ' => ' + (Format-PhpAstExpression $node.Expr $indent))
                    }
                    $bodyNode = if ($node.PSObject.Properties['Body']) { $node.Body } else { $null }
                    if ($null -ne $bodyNode -and $bodyNode.PSObject.Properties['Kind'] -and $bodyNode.Kind -ceq 'block') {
                        $renderedLines = [System.Collections.Generic.List[string]]::new()
                        $bodyIndent = $indent + '    '
                        foreach ($bs in @($bodyNode.Body)) {
                            $rTxt = Format-PhpAstStatement $bs $bodyIndent
                            if (-not [string]::IsNullOrEmpty($rTxt)) { [void]$renderedLines.Add($rTxt) }
                        }
                        if ($renderedLines.Count -gt 0) {
                            return ($attrPfx + $stPfx + 'function ' + $retByRefPfx + '(' + [string]::Join(', ', $pParts.ToArray()) + ')' + $useClause + $retTypeSfx + " {`n" + [string]::Join("`n", $renderedLines.ToArray()) + "`n" + $indent + '}')
                        }
                        return ($attrPfx + $stPfx + 'function ' + $retByRefPfx + '(' + [string]::Join(', ', $pParts.ToArray()) + ')' + $useClause + $retTypeSfx + " {`n" + $indent + '}')
                    }
                    return ($attrPfx + $stPfx + 'function ' + $retByRefPfx + '(' + [string]::Join(', ', $pParts.ToArray()) + ')' + $useClause + $retTypeSfx + ' { ... }')
                }
                'unary' {
                    $argTxt = Format-PhpAstExpression $node.Arg $indent
                    if ((Get-PhpAstExportPriority $node.Arg) -lt (Get-PhpAstExportPriority $node)) { $argTxt = '(' + $argTxt + ')' }
                    return ([string]$node.Op + $argTxt)
                }
                'cast' {
                    $argTxt = Format-PhpAstExpression $node.Arg $indent
                    if ((Get-PhpAstExportPriority $node.Arg) -lt 19) { $argTxt = '(' + $argTxt + ')' }
                    if ([string]$node.Type -ceq 'void') { return ('(void)' + $argTxt) }
                    return ('(' + [string]$node.Type + ') ' + $argTxt)
                }
                'silence' {
                    return ('@' + (Format-PhpAstExpression $node.Arg $indent))
                }
                'assign_expr' {
                    return ((Format-PhpAstExpression $node.Target $indent) + ' ' + [string]$node.Op + ' ' + (Format-PhpAstExpression $node.Value $indent))
                }
                'assign_ref' {
                    return ((Format-PhpAstExpression $node.Target $indent) + ' =& ' + (Format-PhpAstExpression $node.Source $indent))
                }
                'ternary' {
                    $tTxt = Format-PhpAstExpression $node.Test $indent
                    if ($null -eq $node.Yes) { return ($tTxt + ' ?: ' + (Format-PhpAstExpression $node.No $indent)) }
                    return ($tTxt + ' ? ' + (Format-PhpAstExpression $node.Yes $indent) + ' : ' + (Format-PhpAstExpression $node.No $indent))
                }
                'binary' {
                    $myPrio = Get-PhpAstExportPriority $node
                    $lPrio = Get-PhpAstExportPriority $node.Left
                    $rPrio = Get-PhpAstExportPriority $node.Right
                    $lTxt = Format-PhpAstExpression $node.Left $indent
                    $rTxt = Format-PhpAstExpression $node.Right $indent
                    $rightAssoc = ([string]$node.Op -in @('??','**'))
                    $nonAssoc = ($myPrio -in @(11, 12))
                    if ($lPrio -lt $myPrio -or ($lPrio -eq $myPrio -and ($rightAssoc -or $nonAssoc))) {
                        $lTxt = '(' + $lTxt + ')'
                    }
                    if ($rPrio -lt $myPrio -or ($rPrio -eq $myPrio -and (-not $rightAssoc -or $nonAssoc)) -or ([string]$node.Op -ceq '|>' -and $node.Right.Kind -ceq 'closure' -and [bool]$node.Right.Arrow)) {
                        $rTxt = '(' + $rTxt + ')'
                    }
                    return ($lTxt + ' ' + [string]$node.Op + ' ' + $rTxt)
                }
                'new' {
                    if ($node.PSObject.Properties['AnonymousClass'] -and $null -ne $node.AnonymousClass) {
                        $ac = $node.AnonymousClass
                        $acHdr = 'new '
                        if ($ac.PSObject.Properties['Attributes'] -and $null -ne $ac.Attributes -and @($ac.Attributes).Count -gt 0) {
                            $acHdr += (Format-PhpAstAttributes $ac.Attributes) + ' '
                        }
                        if ($ac.PSObject.Properties['Readonly'] -and [bool]$ac.Readonly) { $acHdr += 'readonly ' }
                        $acHdr += 'class'
                        if ($node.PSObject.Properties['Args'] -and $null -ne $node.Args -and @($node.Args).Count -gt 0) {
                            $acHdr += '(' + (Format-PhpAstArgList $node.Args) + ')'
                        }
                        if ($ac.PSObject.Properties['Parent'] -and -not [string]::IsNullOrEmpty([string]$ac.Parent)) {
                            $acHdr += ' extends ' + [string]$ac.Parent
                        }
                        if ($ac.PSObject.Properties['Interfaces'] -and $null -ne $ac.Interfaces -and @($ac.Interfaces).Count -gt 0) {
                            $acHdr += ' implements ' + [string]::Join(', ', @($ac.Interfaces))
                        }
                        $prevSkipAcAttrs = ($state.ContainsKey('AstExportSkipClassAttributes') -and [bool]$state['AstExportSkipClassAttributes'])
                        $state['AstExportSkipClassAttributes'] = $true
                        try { $acBody = Format-PhpAstStatement $ac $indent }
                        finally { $state['AstExportSkipClassAttributes'] = $prevSkipAcAttrs }
                        $braceIdx = $acBody.IndexOf('{')
                        if ($braceIdx -ge 0) {
                            return ($acHdr + ' ' + $acBody.Substring($braceIdx).TrimEnd("`n"))
                        }
                        return ($acHdr + " {`n}")
                    }
                    $cName = if (-not $inAttrEx -and $node.PSObject.Properties['SourceName'] -and -not [string]::IsNullOrEmpty([string]$node.SourceName)) {
                        [string]$node.SourceName
                    } elseif (-not [string]::IsNullOrEmpty([string]$node.Name)) {
                        [string]$node.Name
                    } else {
                        Format-PhpAstExpression $node.ClassExpr $indent
                    }
                    return ('new ' + $cName + '(' + (Format-PhpAstArgList $node.Args) + ')')
                }
                'match' {
                    $armIndent = $indent + '    '
                    $armLines = [System.Collections.Generic.List[string]]::new()
                    foreach ($arm in @($node.Arms)) {
                        if ($arm.IsDefault) {
                            $lhs = 'default'
                        } else {
                            $pTxts = [System.Collections.Generic.List[string]]::new()
                            foreach ($pt in @($arm.Patterns)) { [void]$pTxts.Add((Format-PhpAstExpression $pt $armIndent)) }
                            $lhs = [string]::Join(', ', $pTxts.ToArray())
                        }
                        [void]$armLines.Add($armIndent + $lhs + ' => ' + (Format-PhpAstExpression $arm.Value $armIndent) + ',')
                    }
                    $subjTxt = Format-PhpAstExpression $node.Subject $indent
                    if ($armLines.Count -gt 0) {
                        return ('match (' + $subjTxt + ") {`n" + [string]::Join("`n", $armLines.ToArray()) + "`n" + $indent + '}')
                    }
                    return ('match (' + $subjTxt + ") {`n" + $indent + '}')
                }
                default { return 'false' }
            }
        }
        function Invoke-PhpAssert($condVal, [bool]$hasDesc, $descVal, $defaultDescBytes = $null) {
            if ($state.Ini.ContainsKey('assert.active') -and [string]$state.Ini['assert.active'] -ceq '0') { return $true }
            if (Is-Truthy $condVal) { return $true }
            if ($hasDesc -and $null -ne $descVal -and (Is-PhpObject $descVal) -and $state.PreludeLoaded -and (Test-PhpInstanceOf $descVal.Class 'Throwable')) {
                Throw-PhpObject $descVal
            }
            $msgBytes = if ($hasDesc -and $null -ne $descVal) { To-PhpBytes $descVal } elseif ($null -ne $defaultDescBytes) { $defaultDescBytes } else { [AllPhp.ByteValues.PhpBytes]::Empty }
            if ($state.Ini.ContainsKey('assert.exception') -and [string]$state.Ini['assert.exception'] -ceq '0') {
                $isWarn = (-not $state.Ini.ContainsKey('assert.warning') -or [string]$state.Ini['assert.warning'] -cne '0')
                $isBail = ($state.Ini.ContainsKey('assert.bail') -and [string]$state.Ini['assert.bail'] -ceq '1')
                if ($isWarn) {
                    Write-PhpDiagnostic 2 ('assert(): ' + (To-PhpText $msgBytes) + ' failed')
                }
                $assertCb = $null
                if ($state.ContainsKey('AssertCallback') -and $null -ne $state['AssertCallback']) {
                    $assertCb = $state['AssertCallback']
                } elseif ($state.Ini.ContainsKey('assert.callback') -and -not [string]::IsNullOrEmpty([string]$state.Ini['assert.callback'])) {
                    $assertCb = [string]$state.Ini['assert.callback']
                }
                if ($null -ne $assertCb) {
                    [void]$state.CallStack.Add([pscustomobject]@{ Name='assert'; Line=$state.Line; SourcePath=$state.ScriptName; Args=@($condVal, $msgBytes) })
                    try {
                        $cbDisp = if (Is-PhpStringValue $assertCb) { Get-PhpHostText $assertCb } elseif (Is-PhpArray $assertCb) { 'Array' } else { Get-PhpBuiltinTypeName $assertCb }
                        $boundAssertCb = $null
                        try {
                            $boundAssertCb = Assert-PhpValueCallable $assertCb '__all_assert_cb'
                        } catch {
                            $cbErr = Get-PhpThrown $_
                            if ($null -ne $cbErr) {
                                $rawReason = To-PhpText $cbErr.Props['message']
                                $marker = 'must be a valid callback, '
                                $mIdx = $rawReason.IndexOf($marker)
                                $reasonTail = if ($mIdx -ge 0) { $rawReason.Substring($mIdx + $marker.Length) } else { $rawReason }
                                Throw-PhpError 'Error' ('Invalid callback ' + $cbDisp + ', ' + $reasonTail)
                            }
                            throw
                        }
                        [void](Invoke-PhpValueCallable $boundAssertCb @($state.ScriptName, [long]$state.Line, $null, $msgBytes) '' (Get-PhpDirectCallPolicy) $true)
                    } catch {
                        if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                        $cbThrown = Get-PhpThrown $_
                        if ($isBail -and $null -ne $cbThrown) {
                            if ($PhpDiagnostics -or $isCli) {
                                $bldr = [AllPhp.ByteValues.PhpByteBuilder]::new()
                                if (Test-PhpHtmlErrorsEnabled) {
                                    $thrStr = To-PhpText (Get-PhpThrowableString $cbThrown)
                                    $thrFile = To-PhpText $cbThrown.Props['file']
                                    $thrLine = To-PhpText $cbThrown.Props['line']
                                    $bldr.AppendUtf8("<br />`n<b>Warning</b>:  Uncaught " + (Encode-PhpHtmlCompat $thrStr) + "`n  thrown in <b>" + (Encode-PhpHtmlCompat $thrFile) + '</b> on line <b>' + $thrLine + "</b><br />`n")
                                } else {
                                    $bldr.AppendUtf8("`nWarning: Uncaught ")
                                    $bldr.Append((Get-PhpThrowableString $cbThrown))
                                    $bldr.AppendUtf8("`n  thrown in ")
                                    $bldr.Append((To-PhpBytes $cbThrown.Props['file']))
                                    $bldr.AppendUtf8(' on line ')
                                    $bldr.Append((To-PhpBytes $cbThrown.Props['line']))
                                    $bldr.AppendUtf8("`n")
                                }
                                Write-PhpBytes ($bldr.ToPhpBytes()) (-not (Test-PhpHtmlErrorsEnabled) -and $isCli)
                            }
                            if ($isCli) {
                                $CliContext['ExitCode'] = [long]255
                                $CliContext['Terminated'] = $true
                                $CliContext['TerminationReason'] = 'assert_bail'
                                $signal = [System.Exception]::new('ALL PHP: assert callback bail')
                                $signal.Data['AllPhpCliExit'] = $cliExitToken
                                throw $signal
                            }
                            return $false
                        }
                        throw
                    } finally {
                        if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                    }
                }
                if ($isBail -and $isCli) {
                    $CliContext['ExitCode'] = [long]255
                    $CliContext['Terminated'] = $true
                    $CliContext['TerminationReason'] = 'assert_bail'
                    $signal = [System.Exception]::new('ALL PHP: assert bail')
                    $signal.Data['AllPhpCliExit'] = $cliExitToken
                    throw $signal
                }
                return $false
            }
            [void]$state.CallStack.Add([pscustomobject]@{ Name='assert'; Line=$state.Line; SourcePath=$state.ScriptName; Args=@($condVal, $msgBytes) })
            try { Throw-PhpError 'AssertionError' $msgBytes }
            finally { if ($state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) } }
        }
        function Move-PhpArrayPointer($arr, [string]$op, [string]$funcName) {
            if (Is-PhpObject $arr) {
                Write-PhpDiagnostic 8192 ($funcName + '(): Calling ' + $funcName + '() on an object is deprecated')
                [void](Initialize-PhpLazyObject $arr)
                $realObj = Resolve-PhpRealObject $arr
                $entries = @((Get-PhpObjectDumpEntries $realObj) | Where-Object { $_.Present })
                $oCnt = $entries.Count
                $ptr = if ($realObj.PSObject.Properties['_ObjArrayPtr']) { [int]$realObj._ObjArrayPtr } else { 0 }
                if ($op -ceq 'reset') { $ptr = 0 }
                elseif ($op -ceq 'end') { $ptr = if ($oCnt -gt 0) { $oCnt - 1 } else { 0 } }
                elseif ($op -ceq 'next') { if ($ptr -ge 0 -and $ptr -lt $oCnt) { $ptr++ } }
                elseif ($op -ceq 'prev') { if ($ptr -ge 0 -and $ptr -lt $oCnt) { $ptr-- } }
                if ($realObj.PSObject.Properties['_ObjArrayPtr']) { $realObj._ObjArrayPtr = $ptr }
                else { $realObj | Add-Member -NotePropertyName _ObjArrayPtr -NotePropertyValue $ptr -Force }
                if ($ptr -lt 0 -or $ptr -ge $oCnt) {
                    if ($op -ceq 'key') { return $null }
                    return $false
                }
                $e = $entries[$ptr]
                if ($op -ceq 'key') { return (To-PhpBytes ([string]$e.Name)) }
                $v = $e.Value
                if (Is-PhpRefCell $v) { $v = $v.Value }
                return $v
            }
            if (-not (Is-PhpArray $arr)) {
                Throw-PhpError 'TypeError' ($funcName + '(): Argument #1 ($array) must be of type array, ' + (Get-PhpBuiltinTypeName $arr) + ' given')
            }
            $cnt = $arr.Items.Count
            $ptr = if ($arr.PSObject.Properties['InternalPointer']) { [int]$arr.InternalPointer } else { 0 }
            if ($op -ceq 'reset') { $ptr = 0 }
            elseif ($op -ceq 'end') { $ptr = if ($cnt -gt 0) { $cnt - 1 } else { 0 } }
            elseif ($op -ceq 'next') { if ($ptr -ge 0 -and $ptr -lt $cnt) { $ptr++ } }
            elseif ($op -ceq 'prev') { if ($ptr -ge 0 -and $ptr -lt $cnt) { $ptr-- } }
            if ($arr.PSObject.Properties['InternalPointer']) { $arr.InternalPointer = $ptr }
            else { $arr | Add-Member -NotePropertyName InternalPointer -NotePropertyValue $ptr -Force }
            if ($ptr -lt 0 -or $ptr -ge $cnt) {
                if ($op -ceq 'key') { return $null }
                return $false
            }
            $keys = @($arr.Items.Keys)
            $k = $keys[$ptr]
            if ($op -ceq 'key') { return (Get-PhpKeyValue $k) }
            $v = $arr.Items[$k]
            if (Is-PhpRefCell $v) { $v = $v.Value }
            return $v
        }
        function Invoke-PhpArrayWalk($target, $cb, $userdata, [bool]$hasUserdata, [bool]$recursive, [string]$funcName) {
            $cb = Assert-PhpValueCallable $cb $funcName
            $def = Get-PhpValueCallableDefinition $cb
            $passByRef = ($null -ne $def -and $def.Params.Count -gt 0 -and $def.Params[0].ByRef)
            if (Is-PhpArray $target) {
                if ($passByRef) { Separate-PhpReferenceBacking $target }
                foreach ($k in @($target.Items.Keys)) {
                    $val = $target.Items[$k]
                    if ($recursive -and ((Is-PhpRefCell $val -and (Is-PhpArray $val.Value)) -or (Is-PhpArray $val))) {
                        $sub = if (Is-PhpRefCell $val) { $val.Value } else { $val }
                        Invoke-PhpArrayWalk $sub $cb $userdata $hasUserdata $true $funcName
                        continue
                    }
                    $arg0 = if ($passByRef) {
                        if (Is-PhpRefCell $val) { $val } else {
                            $cell = [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $val) }
                            $target.Items[$k] = $cell
                            $target.ReferenceCellsKnownAbsent = $false
                            Add-PhpTraversalEntry $target $k
                            $cell
                        }
                    } else {
                        if (Is-PhpRefCell $val) { $val.Value } else { $val }
                    }
                    $walkArgs = if ($hasUserdata) { @($arg0, (Get-PhpKeyValue $k), $userdata) } else { @($arg0, (Get-PhpKeyValue $k)) }
                    [void](Invoke-PhpValueCallable $cb $walkArgs $funcName (New-PhpInternalCallPolicy))
                }
                return $true
            }
            if (Is-PhpObject $target) {
                [void](Initialize-PhpLazyObject $target)
                $realTarget = Resolve-PhpRealObject $target
                foreach ($pe in (Get-PhpObjectDumpEntries $realTarget)) {
                    if (-not $pe.Present) { continue }
                    $pVal = $pe.Storage[$pe.StorageKey]
                    $arg0 = if ($passByRef) {
                        if (Is-PhpRefCell $pVal) { $pVal } else {
                            $cell = [pscustomobject]@{ PhpType='refcell'; Value=(Copy-PhpValue $pVal) }
                            if ($realTarget.Class -ne 'stdClass' -and -not [string]::IsNullOrEmpty([string]$pe.Owner)) {
                                $wDecl = Find-PhpProperty $pe.Owner $pe.Name $false
                                if ($null -ne $wDecl -and -not [string]::IsNullOrEmpty([string]$wDecl.TypeName)) {
                                    $wList = [System.Collections.Generic.List[object]]::new()
                                    [void]$wList.Add([pscustomobject]@{ Store=$pe.Storage; Key=[string]$pe.StorageKey; Declared=$wDecl; Initialized=$true })
                                    $cell | Add-Member -NotePropertyName TypedTargets -NotePropertyValue $wList -Force
                                }
                            }
                            $pe.Storage[$pe.StorageKey] = $cell
                            $cell
                        }
                    } else {
                        if (Is-PhpRefCell $pVal) { $pVal.Value } else { $pVal }
                    }
                    $walkKeyStr = if ($pe.Visibility -ceq 'private') {
                        ([string][char]0) + (Format-PhpClassDisplayName ([string]$pe.Owner)) + ([string][char]0) + $pe.Name
                    } elseif ($pe.Visibility -ceq 'protected') {
                        ([string][char]0) + '*' + ([string][char]0) + $pe.Name
                    } else {
                        $pe.Name
                    }
                    $walkArgs = if ($hasUserdata) { @($arg0, (To-PhpBytes $walkKeyStr), $userdata) } else { @($arg0, (To-PhpBytes $walkKeyStr)) }
                    [void](Invoke-PhpValueCallable $cb $walkArgs $funcName (New-PhpInternalCallPolicy))
                }
                return $true
            }
            Throw-PhpError 'TypeError' ($funcName + '(): Argument #1 ($array) must be of type array|object, ' + (Get-PhpBuiltinTypeName $target) + ' given')
        }
        function Resolve-PhpClassConstantBySpec([string]$spec, [bool]$forDefined) {
            $idx = $spec.IndexOf('::')
            $rawCls = $spec.Substring(0, $idx).TrimStart('\')
            $rawConst = $spec.Substring($idx + 2)
            $resolvedCls = $rawCls
            try { $resolvedCls = Resolve-PhpClass $rawCls } catch {
                if ($forDefined) { return $false }
                Throw-PhpError 'Error' ('Class "' + $rawCls + '" not found')
            }
            if (-not $state.Classes.ContainsKey($resolvedCls) -and -not $state.Interfaces.ContainsKey($resolvedCls) -and -not $state.Traits.ContainsKey($resolvedCls)) {
                if ($forDefined) { return $false }
                Throw-PhpError 'Error' ('Class "' + $rawCls + '" not found')
            }
            try {
                $v = Get-PhpClassConstant $resolvedCls $rawConst '' $forDefined
                if ($forDefined) { return $true }
                return $v
            } catch {
                if ($forDefined) { return $false }
                $caughtThrown = Get-PhpThrown $_
                if ($_.Exception.Message -like 'ALL PHP: Undefined class constant*' -or
                    ($null -ne $caughtThrown -and $caughtThrown.Class -ceq 'Error' -and
                     (Get-PhpHostText $caughtThrown.Props['message']) -like 'Undefined constant *')) {
                    Throw-PhpError 'Error' ('Undefined constant ' + $resolvedCls + '::' + $rawConst)
                }
                throw
            }
        }
        function Write-PhpBytes($value, [bool]$ErrorStream=$false) {
            if ($null -ne $state -and $state.ContainsKey('GeneratorReplayMute') -and $state.GeneratorReplayMute -gt 0) { return }
            $bytes=To-PhpBytes $value
            if (-not $ErrorStream -and $null -ne $state -and [bool]$state['InObHandler']) {
                $state['ObHandlerSideOutput'] = $true
                return
            }
            if (-not $ErrorStream -and $null -ne $state -and $state.ContainsKey('OutputBuffers') -and $state.OutputBuffers.Count -gt 0) {
                Add-PhpMemoryAllocation $bytes.Length
                $obIdx = $state.OutputBuffers.Count - 1
                $topOb = $state.OutputBuffers[$obIdx]
                $topOb.Builder.Append($bytes)
                if (-not ($topOb.PSObject.Properties['Disabled'] -and [bool]$topOb.Disabled) -and
                    $topOb.ChunkSize -gt 0 -and $topOb.Builder.ToPhpBytes().Length -ge $topOb.ChunkSize) {
                    $chunk = $topOb.Builder.ToPhpBytes()
                    $topOb.Builder = [AllPhp.ByteValues.PhpByteBuilder]::new()
                    $outBytes = $chunk
                    $hadSideChunk = $false
                    try {
                        $hRes = Invoke-PhpObHandler $topOb $chunk ([long]0) ''
                        if ($hRes -is [AllPhp.ByteValues.PhpBytes]) { $outBytes = $hRes }
                        else { $outBytes = $hRes.Bytes; $hadSideChunk = [bool]$hRes.HadSideOutput }
                    } catch {
                        if ($isCli -and (Test-PhpCliExit $_)) { throw }
                        $topOb | Add-Member -NotePropertyName Disabled -NotePropertyValue $true -Force
                        if ($topOb.PSObject.Properties['Flags']) {
                            $topOb.Flags = ([long]$topOb.Flags -bor [long]8192)
                        }
                        if ($obIdx -gt 0 -and ($obIdx - 1) -lt $state.OutputBuffers.Count) {
                            $state.OutputBuffers[$obIdx - 1].Builder.Append($chunk)
                        } else {
                            Write-PhpBytesDirect $chunk $false
                        }
                        throw
                    }
                    try {
                        Test-PhpObOutputDeprecation $topOb '' $hadSideChunk
                    } finally {
                        if ($obIdx -gt 0 -and ($obIdx - 1) -lt $state.OutputBuffers.Count) { $state.OutputBuffers[$obIdx - 1].Builder.Append($outBytes) }
                        else { Write-PhpBytesDirect $outBytes $false }
                    }
                }
                return
            }
            Write-PhpBytesDirect $bytes $ErrorStream
        }
        function Get-PhpNumericView($value) {
            if ($value -is [string]) { return $value }
            if ($value -isnot [AllPhp.ByteValues.PhpBytes]) { throw 'Not a PHP string numeric view' }
            # This is a grammar-classification view, never a PHP value/output.
            # Non-ASCII bytes map to '?' which cannot match PHP ASCII numeric
            # syntax. The original bytes remain unchanged. Large streaming
            # numeric parsing is a separately tracked migration obligation.
            return [Text.Encoding]::ASCII.GetString($value.ToArray())
        }
        function New-PhpIntegerKey([long]$value) {
            return [AllPhp.ByteValues.PhpKey]::FromInteger($value)
        }
        function Get-PhpKeyValue($key) {
            if ($key -isnot [AllPhp.ByteValues.PhpKey]) { throw 'ALL PHP byte migration: untyped array key' }
            if ($key.IsInteger) { return [long]$key.IntegerValue }
            return $key.BytesValue
        }
        function Get-PhpKeyHostText($key) {
            if ($key.IsInteger) { return $key.IntegerValue.ToString([Globalization.CultureInfo]::InvariantCulture) }
            return (Get-PhpHostText $key.BytesValue)
        }
        function Format-PhpClassDisplayName([string]$clsName) {
            $nulIdx = $clsName.IndexOf([char]0)
            if ($nulIdx -ge 0) { return $clsName.Substring(0, $nulIdx) }
            return $clsName
        }
        function Register-PhpTrackedCallable($obj) {
            if ($null -ne $state -and -not $state.ParsingInternalPrelude -and $null -ne $obj) {
                [void]$state.TrackedObjects.Add($obj)
            }
            return $obj
        }
        function New-PhpBuiltinSigParam([string]$pName, [bool]$optional = $false, [bool]$byRef = $false, [bool]$variadic = $false, [bool]$hasKnownDefault = $true, $defaultValue = $null, [string]$typeName = '', [object[]]$attributes = @()) {
            return [pscustomobject]@{
                Name=$pName; Default=$null; Optional=$optional; ByRef=$byRef; Variadic=$variadic
                TypeName=$typeName; HasKnownDefault=$hasKnownDefault; DefaultValue=$defaultValue; Attributes=$attributes
            }
        }
        function Get-PhpBuiltinSignatureDef([string]$fnName) {
            $low = ConvertTo-PhpAsciiLower $fnName
            $acceptsNamedVariadic = $true
            $sensAttr = @([pscustomobject]@{ Name = 'SensitiveParameter'; Args = @() })
            $ps = switch ($low) {
                'strrev' { @((New-PhpBuiltinSigParam 'string')) }
                'strlen' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string')) }
                'strcmp' { @((New-PhpBuiltinSigParam 'string1'), (New-PhpBuiltinSigParam 'string2')) }
                'strcasecmp' { @((New-PhpBuiltinSigParam 'string1'), (New-PhpBuiltinSigParam 'string2')) }
                'strnatcmp' { @((New-PhpBuiltinSigParam 'string1'), (New-PhpBuiltinSigParam 'string2')) }
                'strnatcasecmp' { @((New-PhpBuiltinSigParam 'string1'), (New-PhpBuiltinSigParam 'string2')) }
                'pdo_drivers' { @() }
                'tmpfile' { @() }
                'clearstatcache' { @((New-PhpBuiltinSigParam 'clear_realpath_cache' $true $false $false $true $false 'bool'), (New-PhpBuiltinSigParam 'filename' $true $false $false $true '' 'string')) }
                'pathinfo' { @((New-PhpBuiltinSigParam 'path' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]15) 'int')) }
                'headers_list' { @() }
                'output_reset_rewrite_vars' { @() }
                'session_name' { @((New-PhpBuiltinSigParam 'name' $true $false $false $true $null '?string')) }
                'session_module_name' { @((New-PhpBuiltinSigParam 'module' $true $false $false $true $null '?string')) }
                'session_save_path' { @((New-PhpBuiltinSigParam 'path' $true $false $false $true $null '?string')) }
                'session_id' { @((New-PhpBuiltinSigParam 'id' $true $false $false $true $null '?string')) }
                'session_create_id' { @((New-PhpBuiltinSigParam 'prefix' $true $false $false $true ([AllPhp.ByteValues.PhpBytes]::Empty) 'string')) }
                'session_regenerate_id' { @((New-PhpBuiltinSigParam 'delete_old_session' $true $false $false $true $false 'bool')) }
                'session_decode' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string')) }
                'session_encode' { @() }
                'session_destroy' { @() }
                'session_unset' { @() }
                'session_gc' { @() }
                'session_get_cookie_params' { @() }
                'session_set_cookie_params' { @((New-PhpBuiltinSigParam 'lifetime_or_options' $false $false $false $true $null 'array|int'), (New-PhpBuiltinSigParam 'path' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'domain' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'secure' $true $false $false $true $null '?bool'), (New-PhpBuiltinSigParam 'httponly' $true $false $false $true $null '?bool')) }
                'session_write_close' { @() }
                'session_commit' { @() }
                'session_abort' { @() }
                'session_reset' { @() }
                'session_status' { @() }
                'session_register_shutdown' { @() }
                'session_set_save_handler' { @((New-PhpBuiltinSigParam 'open' $false $false $false $true $null), (New-PhpBuiltinSigParam 'close' $true $false $false $true $null), (New-PhpBuiltinSigParam 'read' $true $false $false $true $null), (New-PhpBuiltinSigParam 'write' $true $false $false $true $null), (New-PhpBuiltinSigParam 'destroy' $true $false $false $true $null), (New-PhpBuiltinSigParam 'gc' $true $false $false $true $null), (New-PhpBuiltinSigParam 'create_sid' $true $false $false $true $null '?callable'), (New-PhpBuiltinSigParam 'validate_sid' $true $false $false $true $null '?callable'), (New-PhpBuiltinSigParam 'update_timestamp' $true $false $false $true $null '?callable')) }
                'session_cache_limiter' { @((New-PhpBuiltinSigParam 'value' $true $false $false $true $null '?string')) }
                'session_cache_expire' { @((New-PhpBuiltinSigParam 'value' $true $false $false $true $null '?int')) }
                'session_start' { @((New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array')) }
                'readline' { @((New-PhpBuiltinSigParam 'prompt' $true $false $false $true $null '?string')) }
                'readline_info' { @((New-PhpBuiltinSigParam 'var_name' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'value' $true $false $false $true $null 'int|string|bool|null')) }
                'readline_add_history' { @((New-PhpBuiltinSigParam 'prompt' $false $false $false $true $null 'string')) }
                'readline_clear_history' { @() }
                'readline_list_history' { @() }
                'readline_read_history' { @((New-PhpBuiltinSigParam 'filename' $true $false $false $true $null '?string')) }
                'readline_write_history' { @((New-PhpBuiltinSigParam 'filename' $true $false $false $true $null '?string')) }
                'readline_completion_function' { @((New-PhpBuiltinSigParam 'callback' $false $false $false $true $null 'callable')) }
                'readline_callback_handler_install' { @((New-PhpBuiltinSigParam 'prompt' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'callback' $false $false $false $true $null 'callable')) }
                'readline_callback_read_char' { @() }
                'readline_callback_handler_remove' { @() }
                'readline_redisplay' { @() }
                'readline_on_new_line' { @() }
                'mb_convert_encoding' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'array|string'), (New-PhpBuiltinSigParam 'to_encoding' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'from_encoding' $true $false $false $true $null 'array|string|null')) }
                'mb_strlen' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_substr' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'start' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'length' $true $false $false $true $null '?int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_strcut' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'start' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'length' $true $false $false $true $null '?int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_strpos' { @((New-PhpBuiltinSigParam 'haystack' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'needle' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'offset' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_strrpos' { @((New-PhpBuiltinSigParam 'haystack' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'needle' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'offset' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_stripos' { @((New-PhpBuiltinSigParam 'haystack' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'needle' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'offset' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_strripos' { @((New-PhpBuiltinSigParam 'haystack' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'needle' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'offset' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_strstr' { @((New-PhpBuiltinSigParam 'haystack' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'needle' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'before_needle' $true $false $false $true $false 'bool'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_stristr' { @((New-PhpBuiltinSigParam 'haystack' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'needle' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'before_needle' $true $false $false $true $false 'bool'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_strrchr' { @((New-PhpBuiltinSigParam 'haystack' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'needle' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'before_needle' $true $false $false $true $false 'bool'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_strrichr' { @((New-PhpBuiltinSigParam 'haystack' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'needle' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'before_needle' $true $false $false $true $false 'bool'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_substr_count' { @((New-PhpBuiltinSigParam 'haystack' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'needle' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_str_split' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'length' $true $false $false $true ([long]1) 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_strwidth' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_strimwidth' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'start' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'trim_marker' $true $false $false $true ([AllPhp.ByteValues.PhpBytes]::Empty) 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_str_pad' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'length' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'pad_string' $true $false $false $true (To-PhpBytes ' ') 'string'), (New-PhpBuiltinSigParam 'pad_type' $true $false $false $true ([long]1) 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_trim' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'characters' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_ltrim' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'characters' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_rtrim' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'characters' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_ucfirst' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_lcfirst' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_ord' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_chr' { @((New-PhpBuiltinSigParam 'codepoint' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_scrub' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_check_encoding' { @((New-PhpBuiltinSigParam 'value' $true $false $false $true $null 'array|string|null'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_convert_case' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'mode' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_strtoupper' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_strtolower' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_convert_kana' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true (To-PhpBytes 'KV') 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_convert_variables' { @((New-PhpBuiltinSigParam 'to_encoding' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'from_encoding' $false $false $false $true $null 'array|string'), (New-PhpBuiltinSigParam 'var' $false $true $false $false $null 'mixed'), (New-PhpBuiltinSigParam 'vars' $true $true $true $false $null 'mixed')) }
                'mb_detect_encoding' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encodings' $true $false $false $true $null 'array|string|null'), (New-PhpBuiltinSigParam 'strict' $true $false $false $true $false 'bool')) }
                'mb_detect_order' { @((New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null 'array|string|null')) }
                'mb_internal_encoding' { @((New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_substitute_character' { @((New-PhpBuiltinSigParam 'substitute_character' $true $false $false $true $null 'string|int|null')) }
                'mb_language' { @((New-PhpBuiltinSigParam 'language' $true $false $false $true $null '?string')) }
                'mb_http_input' { @((New-PhpBuiltinSigParam 'type' $true $false $false $true $null '?string')) }
                'mb_http_output' { @((New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_get_info' { @((New-PhpBuiltinSigParam 'type' $true $false $false $true (To-PhpBytes 'all') 'string')) }
                'mb_list_encodings' { @() }
                'mb_encoding_aliases' { @((New-PhpBuiltinSigParam 'encoding' $false $false $false $true $null 'string')) }
                'mb_preferred_mime_name' { @((New-PhpBuiltinSigParam 'encoding' $false $false $false $true $null 'string')) }
                'mb_encode_numericentity' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'map' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'hex' $true $false $false $true $false 'bool')) }
                'mb_decode_numericentity' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'map' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_encode_mimeheader' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'charset' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'transfer_encoding' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'newline' $true $false $false $true (To-PhpBytes "`r`n") 'string'), (New-PhpBuiltinSigParam 'indent' $true $false $false $true ([long]0) 'int')) }
                'mb_decode_mimeheader' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string')) }
                'mb_parse_str' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'result' $false $true $false $false $null 'array')) }
                'mb_output_handler' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'status' $false $false $false $true $null 'int')) }
                'mb_send_mail' { @((New-PhpBuiltinSigParam 'to' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'subject' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_headers' $true $false $false $true (New-PhpArray) 'array|string'), (New-PhpBuiltinSigParam 'additional_params' $true $false $false $true $null '?string')) }
                'mb_regex_encoding' { @((New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'mb_regex_set_options' { @((New-PhpBuiltinSigParam 'options' $true $false $false $true $null '?string')) }
                'mb_ereg' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'matches' $true $true $false $false $null 'array')) }
                'mb_eregi' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'matches' $true $true $false $false $null 'array')) }
                'mb_ereg_match' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true $null '?string')) }
                'mb_ereg_replace' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'replacement' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true $null '?string')) }
                'mb_eregi_replace' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'replacement' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true $null '?string')) }
                'mb_ereg_replace_callback' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'callback' $false $false $false $true $null 'callable'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true $null '?string')) }
                'mb_split' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'limit' $true $false $false $true ([long]-1) 'int')) }
                'mb_ereg_search' { @((New-PhpBuiltinSigParam 'pattern' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true $null '?string')) }
                'mb_ereg_search_init' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'pattern' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true $null '?string')) }
                'mb_ereg_search_pos' { @((New-PhpBuiltinSigParam 'pattern' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true $null '?string')) }
                'mb_ereg_search_regs' { @((New-PhpBuiltinSigParam 'pattern' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true $null '?string')) }
                'mb_ereg_search_getpos' { @() }
                'mb_ereg_search_setpos' { @((New-PhpBuiltinSigParam 'offset' $false $false $false $true $null 'int')) }
                'mb_ereg_search_getregs' { @() }
                'sin' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'float')) }
                'iterator_to_array' { @((New-PhpBuiltinSigParam 'iterator' $false $false $false $true $null 'Traversable|array'), (New-PhpBuiltinSigParam 'preserve_keys' $true $false $false $true $true 'bool')) }
                'assert' { @((New-PhpBuiltinSigParam 'assertion'), (New-PhpBuiltinSigParam 'description' $true $false $false $true $null)) }
                'var_dump' { @((New-PhpBuiltinSigParam 'value'), (New-PhpBuiltinSigParam 'values' $true $false $true)) }
                'substr' { @((New-PhpBuiltinSigParam 'string'), (New-PhpBuiltinSigParam 'offset'), (New-PhpBuiltinSigParam 'length' $true $false $false $true $null)) }
                'sprintf' { @((New-PhpBuiltinSigParam 'format'), (New-PhpBuiltinSigParam 'values' $true $false $true)) }
                'implode' { @((New-PhpBuiltinSigParam 'separator'), (New-PhpBuiltinSigParam 'array' $true $false $false $false $null)) }
                'join' { @((New-PhpBuiltinSigParam 'separator'), (New-PhpBuiltinSigParam 'array' $true $false $false $false $null)) }
                'trim' { @((New-PhpBuiltinSigParam 'string'), (New-PhpBuiltinSigParam 'characters' $true $false $false $true (To-PhpBytes " `n`r`t`v`0"))) }
                'strtolower' { @((New-PhpBuiltinSigParam 'string')) }
                'strtoupper' { @((New-PhpBuiltinSigParam 'string')) }
                'strpos' { @((New-PhpBuiltinSigParam 'haystack'), (New-PhpBuiltinSigParam 'needle'), (New-PhpBuiltinSigParam 'offset' $true $false $false $true ([long]0))) }
                'str_replace' { @((New-PhpBuiltinSigParam 'search'), (New-PhpBuiltinSigParam 'replace'), (New-PhpBuiltinSigParam 'subject'), (New-PhpBuiltinSigParam 'count' $true $true $false $true $null)) }
                'str_ireplace' { @((New-PhpBuiltinSigParam 'search'), (New-PhpBuiltinSigParam 'replace'), (New-PhpBuiltinSigParam 'subject'), (New-PhpBuiltinSigParam 'count' $true $true $false $true $null)) }
                'is_callable' { @((New-PhpBuiltinSigParam 'value'), (New-PhpBuiltinSigParam 'syntax_only' $true $false $false $true $false), (New-PhpBuiltinSigParam 'callable_name' $true $true $false $true $null)) }
                'count' { @((New-PhpBuiltinSigParam 'value'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]0))) }
                'json_decode' { @((New-PhpBuiltinSigParam 'json'), (New-PhpBuiltinSigParam 'associative' $true $false $false $true $null), (New-PhpBuiltinSigParam 'depth' $true $false $false $true ([long]512)), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0))) }
                'base_convert' { @((New-PhpBuiltinSigParam 'num'), (New-PhpBuiltinSigParam 'from_base'), (New-PhpBuiltinSigParam 'to_base')) }
                'strip_tags' { @((New-PhpBuiltinSigParam 'string'), (New-PhpBuiltinSigParam 'allowed_tags' $true $false $false $true $null)) }
                'similar_text' { @((New-PhpBuiltinSigParam 'string1'), (New-PhpBuiltinSigParam 'string2'), (New-PhpBuiltinSigParam 'percent' $true $true $false $true $null)) }
                'putenv' { @((New-PhpBuiltinSigParam 'assignment')) }
                'feof' { @((New-PhpBuiltinSigParam 'stream')) }
                'fgets' { @((New-PhpBuiltinSigParam 'stream'), (New-PhpBuiltinSigParam 'length' $true $false $false $true $null)) }
                'get_resource_type' { @((New-PhpBuiltinSigParam 'resource')) }
                'get_resource_id' { @((New-PhpBuiltinSigParam 'resource')) }
                'get_resources' { @((New-PhpBuiltinSigParam 'type' $true $false $false $true $null)) }
                'stream_get_meta_data' { @((New-PhpBuiltinSigParam 'stream')) }
                'get_extension_funcs' { @((New-PhpBuiltinSigParam 'extension')) }
                'sscanf' { @((New-PhpBuiltinSigParam 'string'), (New-PhpBuiltinSigParam 'format'), (New-PhpBuiltinSigParam 'vars' $true $true $true)) }
                'stream_filter_register' { @((New-PhpBuiltinSigParam 'filter_name'), (New-PhpBuiltinSigParam 'class')) }
                'stream_bucket_make_writeable' { @((New-PhpBuiltinSigParam 'brigade')) }
                'stream_bucket_append' { @((New-PhpBuiltinSigParam 'brigade'), (New-PhpBuiltinSigParam 'bucket')) }
                'stream_bucket_new' { @((New-PhpBuiltinSigParam 'stream'), (New-PhpBuiltinSigParam 'buffer')) }
                'readfile' { @((New-PhpBuiltinSigParam 'filename'), (New-PhpBuiltinSigParam 'use_include_path' $true $false $false $true $false), (New-PhpBuiltinSigParam 'context' $true $false $false $true $null)) }
                'lcg_value' { @() }
                'mt_srand' { @((New-PhpBuiltinSigParam 'seed' $true $false $false $true $null '?int'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]0) 'int')) }
                'srand' { @((New-PhpBuiltinSigParam 'seed' $true $false $false $true $null '?int'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]0) 'int')) }
                'mt_rand' { @((New-PhpBuiltinSigParam 'min' $true $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'max' $true $false $false $true $null 'int')) }
                'rand' { @((New-PhpBuiltinSigParam 'min' $true $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'max' $true $false $false $true $null 'int')) }
                'mt_getrandmax' { @() }
                'getrandmax' { @() }
                'random_int' { @((New-PhpBuiltinSigParam 'min' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'max' $false $false $false $true $null 'int')) }
                'random_bytes' { @((New-PhpBuiltinSigParam 'length' $false $false $false $true $null 'int')) }
                'array_rand' { @((New-PhpBuiltinSigParam 'array' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'num' $true $false $false $true ([long]1) 'int')) }
                'shuffle' { @((New-PhpBuiltinSigParam 'array' $false $true $false $true $null 'array')) }
                'pack' { $acceptsNamedVariadic = $false; @((New-PhpBuiltinSigParam 'format' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'values' $true $false $true)) }
                'unpack' { @((New-PhpBuiltinSigParam 'format' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'offset' $true $false $false $true ([long]0) 'int')) }
                'filter_has_var' { @((New-PhpBuiltinSigParam 'input_type' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'var_name' $false $false $false $true $null 'string')) }
                'filter_input' { @((New-PhpBuiltinSigParam 'type' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'var_name' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'filter' $true $false $false $true ([long]516) 'int'), (New-PhpBuiltinSigParam 'options' $true $false $false $true ([long]0) 'array|int')) }
                'filter_var' { @((New-PhpBuiltinSigParam 'value' $false $false $false $true $null 'mixed'), (New-PhpBuiltinSigParam 'filter' $true $false $false $true ([long]516) 'int'), (New-PhpBuiltinSigParam 'options' $true $false $false $true ([long]0) 'array|int')) }
                'filter_input_array' { @((New-PhpBuiltinSigParam 'type' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'options' $true $false $false $true ([long]516) 'array|int'), (New-PhpBuiltinSigParam 'add_empty' $true $false $false $true $true 'bool')) }
                'filter_var_array' { @((New-PhpBuiltinSigParam 'array' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'options' $true $false $false $true ([long]516) 'array|int'), (New-PhpBuiltinSigParam 'add_empty' $true $false $false $true $true 'bool')) }
                'filter_list' { @() }
                'filter_id' { @((New-PhpBuiltinSigParam 'name' $false $false $false $true $null 'string')) }
                'preg_match' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'subject' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'matches' $true $true $false $false $null), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'offset' $true $false $false $true ([long]0) 'int')) }
                'preg_match_all' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'subject' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'matches' $true $true $false $false $null), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'offset' $true $false $false $true ([long]0) 'int')) }
                'preg_replace' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'replacement' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'subject' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'limit' $true $false $false $true ([long]-1) 'int'), (New-PhpBuiltinSigParam 'count' $true $true $false $false $null)) }
                'preg_filter' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'replacement' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'subject' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'limit' $true $false $false $true ([long]-1) 'int'), (New-PhpBuiltinSigParam 'count' $true $true $false $false $null)) }
                'preg_replace_callback' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'callback' $false $false $false $true $null 'callable'), (New-PhpBuiltinSigParam 'subject' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'limit' $true $false $false $true ([long]-1) 'int'), (New-PhpBuiltinSigParam 'count' $true $true $false $false $null), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int')) }
                'preg_replace_callback_array' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'subject' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'limit' $true $false $false $true ([long]-1) 'int'), (New-PhpBuiltinSigParam 'count' $true $true $false $false $null), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int')) }
                'preg_split' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'subject' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'limit' $true $false $false $true ([long]-1) 'int'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int')) }
                'preg_quote' { @((New-PhpBuiltinSigParam 'str' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'delimiter' $true $false $false $true $null '?string')) }
                'preg_grep' { @((New-PhpBuiltinSigParam 'pattern' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'array' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int')) }
                'preg_last_error' { @() }
                'preg_last_error_msg' { @() }
                'bcadd' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'scale' $true $false $false $true $null '?int')) }
                'bcsub' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'scale' $true $false $false $true $null '?int')) }
                'bcmul' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'scale' $true $false $false $true $null '?int')) }
                'bcdiv' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'scale' $true $false $false $true $null '?int')) }
                'bcmod' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'scale' $true $false $false $true $null '?int')) }
                'bcdivmod' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'scale' $true $false $false $true $null '?int')) }
                'bcpowmod' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'exponent' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'modulus' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'scale' $true $false $false $true $null '?int')) }
                'bcpow' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'exponent' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'scale' $true $false $false $true $null '?int')) }
                'bcsqrt' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'scale' $true $false $false $true $null '?int')) }
                'bccomp' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'scale' $true $false $false $true $null '?int')) }
                'bcscale' { @((New-PhpBuiltinSigParam 'scale' $true $false $false $true $null '?int')) }
                'bcfloor' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'string')) }
                'bcceil' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'string')) }
                'bcround' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'precision' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'mode' $true $false $false $false $null 'RoundingMode')) }
                'cal_days_in_month' { @((New-PhpBuiltinSigParam 'calendar' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'month' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'year' $false $false $false $true $null 'int')) }
                'cal_from_jd' { @((New-PhpBuiltinSigParam 'julian_day' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'calendar' $false $false $false $true $null 'int')) }
                'cal_info' { @((New-PhpBuiltinSigParam 'calendar' $true $false $false $true ([long]-1) 'int')) }
                'cal_to_jd' { @((New-PhpBuiltinSigParam 'calendar' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'month' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'day' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'year' $false $false $false $true $null 'int')) }
                'easter_date' { @((New-PhpBuiltinSigParam 'year' $true $false $false $true $null '?int'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]0) 'int')) }
                'easter_days' { @((New-PhpBuiltinSigParam 'year' $true $false $false $true $null '?int'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]0) 'int')) }
                'frenchtojd' { @((New-PhpBuiltinSigParam 'month' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'day' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'year' $false $false $false $true $null 'int')) }
                'gregoriantojd' { @((New-PhpBuiltinSigParam 'month' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'day' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'year' $false $false $false $true $null 'int')) }
                'jddayofweek' { @((New-PhpBuiltinSigParam 'julian_day' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]0) 'int')) }
                'jdmonthname' { @((New-PhpBuiltinSigParam 'julian_day' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'mode' $false $false $false $true $null 'int')) }
                'jdtofrench' { @((New-PhpBuiltinSigParam 'julian_day' $false $false $false $true $null 'int')) }
                'jdtogregorian' { @((New-PhpBuiltinSigParam 'julian_day' $false $false $false $true $null 'int')) }
                'jdtojewish' { @((New-PhpBuiltinSigParam 'julian_day' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'hebrew' $true $false $false $true $false 'bool'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int')) }
                'jdtojulian' { @((New-PhpBuiltinSigParam 'julian_day' $false $false $false $true $null 'int')) }
                'jdtounix' { @((New-PhpBuiltinSigParam 'julian_day' $false $false $false $true $null 'int')) }
                'jewishtojd' { @((New-PhpBuiltinSigParam 'month' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'day' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'year' $false $false $false $true $null 'int')) }
                'juliantojd' { @((New-PhpBuiltinSigParam 'month' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'day' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'year' $false $false $false $true $null 'int')) }
                'unixtojd' { @((New-PhpBuiltinSigParam 'timestamp' $true $false $false $true $null '?int')) }
                'array_map' { @((New-PhpBuiltinSigParam 'callback'), (New-PhpBuiltinSigParam 'array'), (New-PhpBuiltinSigParam 'arrays' $true $false $true)) }
                'array_filter' { @((New-PhpBuiltinSigParam 'array'), (New-PhpBuiltinSigParam 'callback' $true $false $false $true $null), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]0))) }
                'array_slice' { @((New-PhpBuiltinSigParam 'array'), (New-PhpBuiltinSigParam 'offset'), (New-PhpBuiltinSigParam 'length' $true $false $false $true $null), (New-PhpBuiltinSigParam 'preserve_keys' $true $false $false $true $false)) }
                'str_pad' { @((New-PhpBuiltinSigParam 'string'), (New-PhpBuiltinSigParam 'length'), (New-PhpBuiltinSigParam 'pad_string' $true $false $false $true (To-PhpBytes ' ')), (New-PhpBuiltinSigParam 'pad_type' $true $false $false $true ([long]1))) }
                'array_keys' { @((New-PhpBuiltinSigParam 'array'), (New-PhpBuiltinSigParam 'filter_value' $true $false $false $false $null), (New-PhpBuiltinSigParam 'strict' $true $false $false $true $false)) }
                'array_merge' { $acceptsNamedVariadic = $false; @((New-PhpBuiltinSigParam 'arrays' $true $false $true)) }
                'array_diff_key' { $acceptsNamedVariadic = $false; @((New-PhpBuiltinSigParam 'array'), (New-PhpBuiltinSigParam 'arrays' $true $false $true)) }
                'array_multisort' { $acceptsNamedVariadic = $false; @((New-PhpBuiltinSigParam 'array' $false $true), (New-PhpBuiltinSigParam 'array1_sort_order' $true $false $false $true ([long]4)), (New-PhpBuiltinSigParam 'array1_sort_flags' $true $false $false $true ([long]0)), (New-PhpBuiltinSigParam 'rest' $true $false $true)) }
                'htmlspecialchars' { @((New-PhpBuiltinSigParam 'string'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]11)), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null), (New-PhpBuiltinSigParam 'double_encode' $true $false $false $true $true)) }
                'htmlentities' { @((New-PhpBuiltinSigParam 'string'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]11)), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null), (New-PhpBuiltinSigParam 'double_encode' $true $false $false $true $true)) }
                'exit' { @((New-PhpBuiltinSigParam 'status' $true $false $false $true ([long]0))) }
                'die' { @((New-PhpBuiltinSigParam 'status' $true $false $false $true ([long]0))) }
                'ob_start' { @((New-PhpBuiltinSigParam 'callback' $true $false $false $true $null), (New-PhpBuiltinSigParam 'chunk_size' $true $false $false $true ([long]0)), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]112))) }
                'exec' { @((New-PhpBuiltinSigParam 'command'), (New-PhpBuiltinSigParam 'output' $true $true $false $true $null), (New-PhpBuiltinSigParam 'result_code' $true $true $false $true $null)) }
                'getimagesize' { @((New-PhpBuiltinSigParam 'filename'), (New-PhpBuiltinSigParam 'image_info' $true $true $false $true $null)) }
                'exif_read_data' { @((New-PhpBuiltinSigParam 'file'), (New-PhpBuiltinSigParam 'required_sections' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'as_arrays' $true $false $false $true $false 'bool'), (New-PhpBuiltinSigParam 'read_thumbnail' $true $false $false $true $false 'bool')) }
                'exif_thumbnail' { @((New-PhpBuiltinSigParam 'file'), (New-PhpBuiltinSigParam 'width' $true $true $false $true $null), (New-PhpBuiltinSigParam 'height' $true $true $false $true $null), (New-PhpBuiltinSigParam 'image_type' $true $true $false $true $null)) }
                'exif_imagetype' { @((New-PhpBuiltinSigParam 'filename')) }
                'exif_tagname' { @((New-PhpBuiltinSigParam 'index')) }
                'finfo_open' { @((New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'magic_database' $true $false $false $true $null '?string')) }
                'finfo_close' { @((New-PhpBuiltinSigParam 'finfo' $false $false $false $true $null 'finfo')) }
                'finfo_set_flags' { @((New-PhpBuiltinSigParam 'finfo' $false $false $false $true $null 'finfo'), (New-PhpBuiltinSigParam 'flags' $false $false $false $true $null 'int')) }
                'finfo_file' { @((New-PhpBuiltinSigParam 'finfo' $false $false $false $true $null 'finfo'), (New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'context' $true $false $false $true $null)) }
                'finfo_buffer' { @((New-PhpBuiltinSigParam 'finfo' $false $false $false $true $null 'finfo'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'context' $true $false $false $true $null)) }
                'mime_content_type' { @((New-PhpBuiltinSigParam 'filename')) }
                'textdomain' { @((New-PhpBuiltinSigParam 'domain' $false $false $false $true $null '?string')) }
                'gettext' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string')) }
                '_' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string')) }
                'dgettext' { @((New-PhpBuiltinSigParam 'domain' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string')) }
                'dcgettext' { @((New-PhpBuiltinSigParam 'domain' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'category' $false $false $false $true $null 'int')) }
                'bindtextdomain' { @((New-PhpBuiltinSigParam 'domain' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'directory' $false $false $false $true $null '?string')) }
                'ngettext' { @((New-PhpBuiltinSigParam 'singular' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'plural' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'count' $false $false $false $true $null 'int')) }
                'dngettext' { @((New-PhpBuiltinSigParam 'domain' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'singular' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'plural' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'count' $false $false $false $true $null 'int')) }
                'dcngettext' { @((New-PhpBuiltinSigParam 'domain' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'singular' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'plural' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'count' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'category' $false $false $false $true $null 'int')) }
                'bind_textdomain_codeset' { @((New-PhpBuiltinSigParam 'domain' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'codeset' $false $false $false $true $null '?string')) }
                'shmop_open' { @((New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'mode' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'permissions' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'size' $false $false $false $true $null 'int')) }
                'shmop_read' { @((New-PhpBuiltinSigParam 'shmop' $false $false $false $true $null 'Shmop'), (New-PhpBuiltinSigParam 'offset' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'size' $false $false $false $true $null 'int')) }
                'shmop_write' { @((New-PhpBuiltinSigParam 'shmop' $false $false $false $true $null 'Shmop'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'offset' $false $false $false $true $null 'int')) }
                'shmop_size' { @((New-PhpBuiltinSigParam 'shmop' $false $false $false $true $null 'Shmop')) }
                'shmop_delete' { @((New-PhpBuiltinSigParam 'shmop' $false $false $false $true $null 'Shmop')) }
                'shmop_close' { @((New-PhpBuiltinSigParam 'shmop' $false $false $false $true $null 'Shmop')) }
                'ftok' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'project_id' $false $false $false $true $null 'string')) }
                'dba_open' { @((New-PhpBuiltinSigParam 'path' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'mode' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'handler' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'permission' $true $false $false $true ([long]420) 'int'), (New-PhpBuiltinSigParam 'map_size' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true $null '?int')) }
                'dba_popen' { @((New-PhpBuiltinSigParam 'path' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'mode' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'handler' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'permission' $true $false $false $true ([long]420) 'int'), (New-PhpBuiltinSigParam 'map_size' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true $null '?int')) }
                'dba_close' { @((New-PhpBuiltinSigParam 'dba' $false $false $false $true $null 'Dba\Connection')) }
                'dba_exists' { @((New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'dba' $false $false $false $true $null 'Dba\Connection')) }
                'dba_fetch' { @((New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'dba' $false $false $false $true $null), (New-PhpBuiltinSigParam 'skip' $true $false $false $true ([long]0))) }
                'dba_insert' { @((New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'value' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'dba' $false $false $false $true $null 'Dba\Connection')) }
                'dba_replace' { @((New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'value' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'dba' $false $false $false $true $null 'Dba\Connection')) }
                'dba_delete' { @((New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string|array'), (New-PhpBuiltinSigParam 'dba' $false $false $false $true $null 'Dba\Connection')) }
                'dba_firstkey' { @((New-PhpBuiltinSigParam 'dba' $false $false $false $true $null 'Dba\Connection')) }
                'dba_nextkey' { @((New-PhpBuiltinSigParam 'dba' $false $false $false $true $null 'Dba\Connection')) }
                'dba_key_split' { @((New-PhpBuiltinSigParam 'key' $false $false $false $true $null '?string')) }
                'dba_handlers' { @((New-PhpBuiltinSigParam 'full_info' $true $false $false $true $false 'bool')) }
                'dba_list' { @() }
                'dba_optimize' { @((New-PhpBuiltinSigParam 'dba' $false $false $false $true $null 'Dba\Connection')) }
                'dba_sync' { @((New-PhpBuiltinSigParam 'dba' $false $false $false $true $null 'Dba\Connection')) }
                'getmyuid' { @() }
                'getmygid' { @() }
                'getmypid' { @() }
                'sem_get' { @((New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'max_acquire' $true $false $false $true ([long]1) 'int'), (New-PhpBuiltinSigParam 'permissions' $true $false $false $true ([long]438) 'int'), (New-PhpBuiltinSigParam 'auto_release' $true $false $false $true $true 'bool')) }
                'sem_acquire' { @((New-PhpBuiltinSigParam 'semaphore' $false $false $false $true $null 'SysvSemaphore'), (New-PhpBuiltinSigParam 'non_blocking' $true $false $false $true $false 'bool')) }
                'sem_release' { @((New-PhpBuiltinSigParam 'semaphore' $false $false $false $true $null 'SysvSemaphore')) }
                'sem_remove' { @((New-PhpBuiltinSigParam 'semaphore' $false $false $false $true $null 'SysvSemaphore')) }
                'msg_get_queue' { @((New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'permissions' $true $false $false $true ([long]438) 'int')) }
                'msg_queue_exists' { @((New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'int')) }
                'msg_remove_queue' { @((New-PhpBuiltinSigParam 'queue' $false $false $false $true $null 'SysvMessageQueue')) }
                'msg_stat_queue' { @((New-PhpBuiltinSigParam 'queue' $false $false $false $true $null 'SysvMessageQueue')) }
                'msg_set_queue' { @((New-PhpBuiltinSigParam 'queue' $false $false $false $true $null 'SysvMessageQueue'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'array')) }
                'msg_send' { @((New-PhpBuiltinSigParam 'queue' $false $false $false $true $null 'SysvMessageQueue'), (New-PhpBuiltinSigParam 'message_type' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'message' $false $false $false $true $null), (New-PhpBuiltinSigParam 'serialize' $true $false $false $true $true 'bool'), (New-PhpBuiltinSigParam 'blocking' $true $false $false $true $true 'bool'), (New-PhpBuiltinSigParam 'error_code' $true $false $true $true $null)) }
                'msg_receive' { @((New-PhpBuiltinSigParam 'queue' $false $false $false $true $null 'SysvMessageQueue'), (New-PhpBuiltinSigParam 'desired_message_type' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'received_message_type' $false $false $true $false $null), (New-PhpBuiltinSigParam 'max_message_size' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'message' $false $false $true $false $null), (New-PhpBuiltinSigParam 'unserialize' $true $false $false $true $true 'bool'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'error_code' $true $false $true $true $null)) }
                'shm_attach' { @((New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'size' $true $false $false $true $null '?int'), (New-PhpBuiltinSigParam 'permissions' $true $false $false $true ([long]438) 'int')) }
                'shm_detach' { @((New-PhpBuiltinSigParam 'shm' $false $false $false $true $null 'SysvSharedMemory')) }
                'shm_remove' { @((New-PhpBuiltinSigParam 'shm' $false $false $false $true $null 'SysvSharedMemory')) }
                'shm_has_var' { @((New-PhpBuiltinSigParam 'shm' $false $false $false $true $null 'SysvSharedMemory'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'int')) }
                'shm_put_var' { @((New-PhpBuiltinSigParam 'shm' $false $false $false $true $null 'SysvSharedMemory'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'value' $false $false $false $true $null)) }
                'shm_get_var' { @((New-PhpBuiltinSigParam 'shm' $false $false $false $true $null 'SysvSharedMemory'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'int')) }
                'shm_remove_var' { @((New-PhpBuiltinSigParam 'shm' $false $false $false $true $null 'SysvSharedMemory'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'int')) }
                'posix_access' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int')) }
                'posix_ctermid' { @() }
                'posix_eaccess' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int')) }
                'posix_errno' { @() }
                'posix_fpathconf' { @((New-PhpBuiltinSigParam 'file_descriptor' $false $false $false $true $null), (New-PhpBuiltinSigParam 'name' $false $false $false $true $null 'int')) }
                'posix_get_last_error' { @() }
                'posix_getcwd' { @() }
                'posix_getegid' { @() }
                'posix_geteuid' { @() }
                'posix_getgid' { @() }
                'posix_getgrgid' { @((New-PhpBuiltinSigParam 'group_id' $false $false $false $true $null 'int')) }
                'posix_getgrnam' { @((New-PhpBuiltinSigParam 'name' $false $false $false $true $null 'string')) }
                'posix_getgroups' { @() }
                'posix_getlogin' { @() }
                'posix_getpgid' { @((New-PhpBuiltinSigParam 'process_id' $false $false $false $true $null 'int')) }
                'posix_getpgrp' { @() }
                'posix_getpid' { @() }
                'posix_getppid' { @() }
                'posix_getpwnam' { @((New-PhpBuiltinSigParam 'username' $false $false $false $true $null 'string')) }
                'posix_getpwuid' { @((New-PhpBuiltinSigParam 'user_id' $false $false $false $true $null 'int')) }
                'posix_getrlimit' { @((New-PhpBuiltinSigParam 'resource' $true $false $false $true $null '?int')) }
                'posix_getsid' { @((New-PhpBuiltinSigParam 'process_id' $false $false $false $true $null 'int')) }
                'posix_getuid' { @() }
                'posix_initgroups' { @((New-PhpBuiltinSigParam 'username' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'base_group_id' $false $false $false $true $null 'int')) }
                'posix_isatty' { @((New-PhpBuiltinSigParam 'file_descriptor' $false $false $false $true $null)) }
                'posix_kill' { @((New-PhpBuiltinSigParam 'process_id' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'signal' $false $false $false $true $null 'int')) }
                'posix_mkfifo' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'permissions' $false $false $false $true $null 'int')) }
                'posix_mknod' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'flags' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'major' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'minor' $true $false $false $true ([long]0) 'int')) }
                'posix_pathconf' { @((New-PhpBuiltinSigParam 'path' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'name' $false $false $false $true $null 'int')) }
                'posix_setegid' { @((New-PhpBuiltinSigParam 'group_id' $false $false $false $true $null 'int')) }
                'posix_seteuid' { @((New-PhpBuiltinSigParam 'user_id' $false $false $false $true $null 'int')) }
                'posix_setgid' { @((New-PhpBuiltinSigParam 'group_id' $false $false $false $true $null 'int')) }
                'posix_setpgid' { @((New-PhpBuiltinSigParam 'process_id' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'process_group_id' $false $false $false $true $null 'int')) }
                'posix_setrlimit' { @((New-PhpBuiltinSigParam 'resource' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'soft_limit' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'hard_limit' $false $false $false $true $null 'int')) }
                'posix_setsid' { @() }
                'posix_setuid' { @((New-PhpBuiltinSigParam 'user_id' $false $false $false $true $null 'int')) }
                'posix_strerror' { @((New-PhpBuiltinSigParam 'error_code' $false $false $false $true $null 'int')) }
                'posix_sysconf' { @((New-PhpBuiltinSigParam 'conf_id' $false $false $false $true $null 'int')) }
                'posix_times' { @() }
                'posix_ttyname' { @((New-PhpBuiltinSigParam 'file_descriptor' $false $false $false $true $null)) }
                'posix_uname' { @() }
                'socket_select' { @((New-PhpBuiltinSigParam 'read' $false $false $true $true $null '?array'), (New-PhpBuiltinSigParam 'write' $false $false $true $true $null '?array'), (New-PhpBuiltinSigParam 'except' $false $false $true $true $null '?array'), (New-PhpBuiltinSigParam 'seconds' $false $false $false $true $null '?int'), (New-PhpBuiltinSigParam 'microseconds' $true $false $false $true ([long]0) 'int')) }
                'socket_create_listen' { @((New-PhpBuiltinSigParam 'port' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'backlog' $true $false $false $true ([long]2147483647) 'int')) }
                'socket_accept' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket')) }
                'socket_set_nonblock' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket')) }
                'socket_set_block' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket')) }
                'socket_listen' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'backlog' $true $false $false $true ([long]0) 'int')) }
                'socket_close' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket')) }
                'socket_write' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'length' $true $false $false $true $null '?int')) }
                'socket_read' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'length' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]2) 'int')) }
                'socket_getsockname' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'address' $false $false $true $false $null), (New-PhpBuiltinSigParam 'port' $true $false $true $true $null)) }
                'socket_getpeername' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'address' $false $false $true $false $null), (New-PhpBuiltinSigParam 'port' $true $false $true $true $null)) }
                'socket_create' { @((New-PhpBuiltinSigParam 'domain' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'type' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'protocol' $false $false $false $true $null 'int')) }
                'socket_connect' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'address' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'port' $true $false $false $true $null '?int')) }
                'socket_strerror' { @((New-PhpBuiltinSigParam 'error_code' $false $false $false $true $null 'int')) }
                'socket_bind' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'address' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'port' $true $false $false $true ([long]0) 'int')) }
                'socket_recv' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'data' $false $false $true $false $null), (New-PhpBuiltinSigParam 'length' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'flags' $false $false $false $true $null 'int')) }
                'socket_send' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'length' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'flags' $false $false $false $true $null 'int')) }
                'socket_recvfrom' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'data' $false $false $true $false $null), (New-PhpBuiltinSigParam 'length' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'flags' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'address' $false $false $true $false $null), (New-PhpBuiltinSigParam 'port' $true $false $true $true $null)) }
                'socket_sendto' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'length' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'flags' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'address' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'port' $true $false $false $true $null '?int')) }
                'socket_get_option' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'level' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'option' $false $false $false $true $null 'int')) }
                'socket_getopt' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'level' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'option' $false $false $false $true $null 'int')) }
                'socket_set_option' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'level' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'option' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'value' $false $false $false $true $null)) }
                'socket_setopt' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'level' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'option' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'value' $false $false $false $true $null)) }
                'socket_create_pair' { @((New-PhpBuiltinSigParam 'domain' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'type' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'protocol' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'pair' $false $false $true $false $null)) }
                'socket_shutdown' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]2) 'int')) }
                'socket_last_error' { @((New-PhpBuiltinSigParam 'socket' $true $false $false $true $null '?Socket')) }
                'socket_clear_error' { @((New-PhpBuiltinSigParam 'socket' $true $false $false $true $null '?Socket')) }
                'socket_import_stream' { @((New-PhpBuiltinSigParam 'stream' $false $false $false $true $null)) }
                'socket_export_stream' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket')) }
                'socket_sendmsg' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int')) }
                'socket_recvmsg' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'message' $false $false $true $true $null 'array'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int')) }
                'socket_cmsg_space' { @((New-PhpBuiltinSigParam 'level' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'type' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'num' $true $false $false $true ([long]0) 'int')) }
                'socket_addrinfo_lookup' { @((New-PhpBuiltinSigParam 'host' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'service' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'hints' $true $false $false $true (New-PhpArray) 'array')) }
                'socket_addrinfo_connect' { @((New-PhpBuiltinSigParam 'address' $false $false $false $true $null 'AddressInfo')) }
                'socket_addrinfo_bind' { @((New-PhpBuiltinSigParam 'address' $false $false $false $true $null 'AddressInfo')) }
                'socket_addrinfo_explain' { @((New-PhpBuiltinSigParam 'address' $false $false $false $true $null 'AddressInfo')) }
                'socket_wsaprotocol_info_export' { @((New-PhpBuiltinSigParam 'socket' $false $false $false $true $null 'Socket'), (New-PhpBuiltinSigParam 'process_id' $false $false $false $true $null 'int')) }
                'socket_wsaprotocol_info_import' { @((New-PhpBuiltinSigParam 'info_id' $false $false $false $true $null 'string')) }
                'socket_wsaprotocol_info_release' { @((New-PhpBuiltinSigParam 'info_id' $false $false $false $true $null 'string')) }
                'stream_set_blocking' { @((New-PhpBuiltinSigParam 'stream' $false $false $false $true $null), (New-PhpBuiltinSigParam 'enable' $false $false $false $true $null 'bool')) }
                'stream_socket_server' { @((New-PhpBuiltinSigParam 'address' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'error_code' $true $false $true $true $null), (New-PhpBuiltinSigParam 'error_message' $true $false $true $true $null), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]12) 'int'), (New-PhpBuiltinSigParam 'context' $true $false $false $true $null)) }
                'stream_socket_pair' { @((New-PhpBuiltinSigParam 'domain' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'type' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'protocol' $false $false $false $true $null 'int')) }
                'stream_socket_client' { @((New-PhpBuiltinSigParam 'address' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'error_code' $true $false $true $true $null), (New-PhpBuiltinSigParam 'error_message' $true $false $true $true $null), (New-PhpBuiltinSigParam 'timeout' $true $false $false $true $null '?float'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]4) 'int'), (New-PhpBuiltinSigParam 'context' $true $false $false $true $null)) }
                'tidy_parse_string' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'config' $true $false $false $true $null 'array|string|null'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'tidy_get_error_buffer' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_get_output' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_parse_file' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'config' $true $false $false $true $null 'array|string|null'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'use_include_path' $true $false $false $true $false 'bool')) }
                'tidy_clean_repair' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_repair_string' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'config' $true $false $false $true $null 'array|string|null'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'tidy_repair_file' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'config' $true $false $false $true $null 'array|string|null'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'use_include_path' $true $false $false $true $false 'bool')) }
                'tidy_diagnose' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_get_release' { @() }
                'tidy_get_opt_doc' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy'), (New-PhpBuiltinSigParam 'option' $false $false $false $true $null 'string')) }
                'tidy_get_config' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_get_status' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_get_html_ver' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_is_xhtml' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_is_xml' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_error_count' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_warning_count' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_access_count' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_config_count' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_getopt' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy'), (New-PhpBuiltinSigParam 'option' $false $false $false $true $null 'string')) }
                'tidy_get_root' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_get_html' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_get_head' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'tidy_get_body' { @((New-PhpBuiltinSigParam 'tidy' $false $false $false $true $null 'tidy')) }
                'ob_tidyhandler' { @((New-PhpBuiltinSigParam 'input' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]0) 'int')) }
                'enchant_broker_init' { @() }
                'enchant_broker_free' { @((New-PhpBuiltinSigParam 'broker' $false $false $false $true $null 'EnchantBroker')) }
                'enchant_broker_get_error' { @((New-PhpBuiltinSigParam 'broker' $false $false $false $true $null 'EnchantBroker')) }
                'enchant_broker_set_dict_path' { @((New-PhpBuiltinSigParam 'broker' $false $false $false $true $null 'EnchantBroker'), (New-PhpBuiltinSigParam 'type' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'path' $false $false $false $true $null 'string')) }
                'enchant_broker_get_dict_path' { @((New-PhpBuiltinSigParam 'broker' $false $false $false $true $null 'EnchantBroker'), (New-PhpBuiltinSigParam 'type' $false $false $false $true $null 'int')) }
                'enchant_broker_list_dicts' { @((New-PhpBuiltinSigParam 'broker' $false $false $false $true $null 'EnchantBroker')) }
                'enchant_broker_request_dict' { @((New-PhpBuiltinSigParam 'broker' $false $false $false $true $null 'EnchantBroker'), (New-PhpBuiltinSigParam 'tag' $false $false $false $true $null 'string')) }
                'enchant_broker_request_pwl_dict' { @((New-PhpBuiltinSigParam 'broker' $false $false $false $true $null 'EnchantBroker'), (New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'enchant_broker_free_dict' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary')) }
                'enchant_broker_dict_exists' { @((New-PhpBuiltinSigParam 'broker' $false $false $false $true $null 'EnchantBroker'), (New-PhpBuiltinSigParam 'tag' $false $false $false $true $null 'string')) }
                'enchant_broker_set_ordering' { @((New-PhpBuiltinSigParam 'broker' $false $false $false $true $null 'EnchantBroker'), (New-PhpBuiltinSigParam 'tag' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'ordering' $false $false $false $true $null 'string')) }
                'enchant_broker_describe' { @((New-PhpBuiltinSigParam 'broker' $false $false $false $true $null 'EnchantBroker')) }
                'enchant_dict_quick_check' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary'), (New-PhpBuiltinSigParam 'word' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'suggestions' $true $true $false $true $null)) }
                'enchant_dict_check' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary'), (New-PhpBuiltinSigParam 'word' $false $false $false $true $null 'string')) }
                'enchant_dict_suggest' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary'), (New-PhpBuiltinSigParam 'word' $false $false $false $true $null 'string')) }
                'enchant_dict_add' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary'), (New-PhpBuiltinSigParam 'word' $false $false $false $true $null 'string')) }
                'enchant_dict_remove' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary'), (New-PhpBuiltinSigParam 'word' $false $false $false $true $null 'string')) }
                'enchant_dict_add_to_personal' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary'), (New-PhpBuiltinSigParam 'word' $false $false $false $true $null 'string')) }
                'enchant_dict_add_to_session' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary'), (New-PhpBuiltinSigParam 'word' $false $false $false $true $null 'string')) }
                'enchant_dict_remove_from_session' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary'), (New-PhpBuiltinSigParam 'word' $false $false $false $true $null 'string')) }
                'enchant_dict_is_added' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary'), (New-PhpBuiltinSigParam 'word' $false $false $false $true $null 'string')) }
                'enchant_dict_is_in_session' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary'), (New-PhpBuiltinSigParam 'word' $false $false $false $true $null 'string')) }
                'enchant_dict_store_replacement' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary'), (New-PhpBuiltinSigParam 'misspelled' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'correct' $false $false $false $true $null 'string')) }
                'enchant_dict_get_error' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary')) }
                'enchant_dict_describe' { @((New-PhpBuiltinSigParam 'dictionary' $false $false $false $true $null 'EnchantDictionary')) }
                'sodium_crypto_aead_aes256gcm_is_available' { @() }
                'sodium_crypto_aead_aes256gcm_decrypt' { @((New-PhpBuiltinSigParam 'ciphertext' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_aead_aes256gcm_encrypt' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_aead_aes256gcm_keygen' { @() }
                'sodium_crypto_aead_aegis128l_decrypt' { @((New-PhpBuiltinSigParam 'ciphertext' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_aead_aegis128l_encrypt' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_aead_aegis128l_keygen' { @() }
                'sodium_crypto_aead_aegis256_decrypt' { @((New-PhpBuiltinSigParam 'ciphertext' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_aead_aegis256_encrypt' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_aead_aegis256_keygen' { @() }
                'sodium_crypto_aead_chacha20poly1305_decrypt' { @((New-PhpBuiltinSigParam 'ciphertext' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_aead_chacha20poly1305_encrypt' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_aead_chacha20poly1305_keygen' { @() }
                'sodium_crypto_aead_chacha20poly1305_ietf_decrypt' { @((New-PhpBuiltinSigParam 'ciphertext' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_aead_chacha20poly1305_ietf_encrypt' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_aead_chacha20poly1305_ietf_keygen' { @() }
                'sodium_crypto_aead_xchacha20poly1305_ietf_decrypt' { @((New-PhpBuiltinSigParam 'ciphertext' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_aead_xchacha20poly1305_ietf_keygen' { @() }
                'sodium_crypto_aead_xchacha20poly1305_ietf_encrypt' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_auth' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_auth_keygen' { @() }
                'sodium_crypto_auth_verify' { @((New-PhpBuiltinSigParam 'mac' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_box' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key_pair' $false $false $false $true $null 'string')) }
                'sodium_crypto_box_keypair' { @() }
                'sodium_crypto_box_seed_keypair' { @((New-PhpBuiltinSigParam 'seed' $false $false $false $true $null 'string')) }
                'sodium_crypto_box_keypair_from_secretkey_and_publickey' { @((New-PhpBuiltinSigParam 'secret_key' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'public_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_box_open' { @((New-PhpBuiltinSigParam 'ciphertext' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key_pair' $false $false $false $true $null 'string')) }
                'sodium_crypto_box_publickey' { @((New-PhpBuiltinSigParam 'key_pair' $false $false $false $true $null 'string')) }
                'sodium_crypto_box_publickey_from_secretkey' { @((New-PhpBuiltinSigParam 'secret_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_box_seal' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'public_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_box_seal_open' { @((New-PhpBuiltinSigParam 'ciphertext' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key_pair' $false $false $false $true $null 'string')) }
                'sodium_crypto_box_secretkey' { @((New-PhpBuiltinSigParam 'key_pair' $false $false $false $true $null 'string')) }
                'sodium_crypto_core_ristretto255_add' { @((New-PhpBuiltinSigParam 'p' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'q' $false $false $false $true $null 'string')) }
                'sodium_crypto_core_ristretto255_from_hash' { @((New-PhpBuiltinSigParam 's' $false $false $false $true $null 'string')) }
                'sodium_crypto_core_ristretto255_is_valid_point' { @((New-PhpBuiltinSigParam 's' $false $false $false $true $null 'string')) }
                'sodium_crypto_core_ristretto255_random' { @() }
                'sodium_crypto_core_ristretto255_scalar_add' { @((New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'string')) }
                'sodium_crypto_core_ristretto255_scalar_complement' { @((New-PhpBuiltinSigParam 's' $false $false $false $true $null 'string')) }
                'sodium_crypto_core_ristretto255_scalar_invert' { @((New-PhpBuiltinSigParam 's' $false $false $false $true $null 'string')) }
                'sodium_crypto_core_ristretto255_scalar_mul' { @((New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'string')) }
                'sodium_crypto_core_ristretto255_scalar_negate' { @((New-PhpBuiltinSigParam 's' $false $false $false $true $null 'string')) }
                'sodium_crypto_core_ristretto255_scalar_random' { @() }
                'sodium_crypto_core_ristretto255_scalar_reduce' { @((New-PhpBuiltinSigParam 's' $false $false $false $true $null 'string')) }
                'sodium_crypto_core_ristretto255_scalar_sub' { @((New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'string')) }
                'sodium_crypto_core_ristretto255_sub' { @((New-PhpBuiltinSigParam 'p' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'q' $false $false $false $true $null 'string')) }
                'sodium_crypto_kx_keypair' { @() }
                'sodium_crypto_kx_publickey' { @((New-PhpBuiltinSigParam 'key_pair' $false $false $false $true $null 'string')) }
                'sodium_crypto_kx_secretkey' { @((New-PhpBuiltinSigParam 'key_pair' $false $false $false $true $null 'string')) }
                'sodium_crypto_kx_seed_keypair' { @((New-PhpBuiltinSigParam 'seed' $false $false $false $true $null 'string')) }
                'sodium_crypto_kx_client_session_keys' { @((New-PhpBuiltinSigParam 'client_key_pair' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'server_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_kx_server_session_keys' { @((New-PhpBuiltinSigParam 'server_key_pair' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'client_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_generichash' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $true $false $false $true (To-PhpBytes '') 'string'), (New-PhpBuiltinSigParam 'length' $true $false $false $true ([long]32) 'int')) }
                'sodium_crypto_generichash_keygen' { @() }
                'sodium_crypto_generichash_init' { @((New-PhpBuiltinSigParam 'key' $true $false $false $true (To-PhpBytes '') 'string'), (New-PhpBuiltinSigParam 'length' $true $false $false $true ([long]32) 'int')) }
                'sodium_crypto_generichash_update' { @((New-PhpBuiltinSigParam 'state' $false $true $false $true $null 'string'), (New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string')) }
                'sodium_crypto_generichash_final' { @((New-PhpBuiltinSigParam 'state' $false $true $false $true $null 'string'), (New-PhpBuiltinSigParam 'length' $true $false $false $true ([long]32) 'int')) }
                'sodium_crypto_kdf_derive_from_key' { @((New-PhpBuiltinSigParam 'subkey_length' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'subkey_id' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'context' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_kdf_keygen' { @() }
                'sodium_crypto_pwhash' { @((New-PhpBuiltinSigParam 'length' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'password' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'salt' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'opslimit' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'memlimit' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'algo' $true $false $false $true ([long]2) 'int')) }
                'sodium_crypto_pwhash_str' { @((New-PhpBuiltinSigParam 'password' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'opslimit' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'memlimit' $false $false $false $true $null 'int')) }
                'sodium_crypto_pwhash_str_verify' { @((New-PhpBuiltinSigParam 'hash' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'password' $false $false $false $true $null 'string')) }
                'sodium_crypto_pwhash_str_needs_rehash' { @((New-PhpBuiltinSigParam 'password' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'opslimit' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'memlimit' $false $false $false $true $null 'int')) }
                'sodium_crypto_pwhash_scryptsalsa208sha256' { @((New-PhpBuiltinSigParam 'length' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'password' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'salt' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'opslimit' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'memlimit' $false $false $false $true $null 'int')) }
                'sodium_crypto_pwhash_scryptsalsa208sha256_str' { @((New-PhpBuiltinSigParam 'password' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'opslimit' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'memlimit' $false $false $false $true $null 'int')) }
                'sodium_crypto_pwhash_scryptsalsa208sha256_str_verify' { @((New-PhpBuiltinSigParam 'hash' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'password' $false $false $false $true $null 'string')) }
                'sodium_crypto_scalarmult' { @((New-PhpBuiltinSigParam 'n' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'p' $false $false $false $true $null 'string')) }
                'sodium_crypto_scalarmult_ristretto255' { @((New-PhpBuiltinSigParam 'n' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'p' $false $false $false $true $null 'string')) }
                'sodium_crypto_scalarmult_ristretto255_base' { @((New-PhpBuiltinSigParam 'n' $false $false $false $true $null 'string')) }
                'sodium_crypto_secretbox' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_secretbox_keygen' { @() }
                'sodium_crypto_secretbox_open' { @((New-PhpBuiltinSigParam 'ciphertext' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_secretstream_xchacha20poly1305_keygen' { @() }
                'sodium_crypto_secretstream_xchacha20poly1305_init_push' { @((New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_secretstream_xchacha20poly1305_push' { @((New-PhpBuiltinSigParam 'state' $false $true $false $true $null 'string'), (New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $true $false $false $true (To-PhpBytes '') 'string'), (New-PhpBuiltinSigParam 'tag' $true $false $false $true ([long]0) 'int')) }
                'sodium_crypto_secretstream_xchacha20poly1305_init_pull' { @((New-PhpBuiltinSigParam 'header' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_secretstream_xchacha20poly1305_pull' { @((New-PhpBuiltinSigParam 'state' $false $true $false $true $null 'string'), (New-PhpBuiltinSigParam 'ciphertext' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'additional_data' $true $false $false $true (To-PhpBytes '') 'string')) }
                'sodium_crypto_secretstream_xchacha20poly1305_rekey' { @((New-PhpBuiltinSigParam 'state' $false $true $false $true $null 'string')) }
                'sodium_crypto_shorthash' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_shorthash_keygen' { @() }
                'sodium_crypto_sign' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'secret_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_sign_detached' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'secret_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_sign_ed25519_pk_to_curve25519' { @((New-PhpBuiltinSigParam 'public_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_sign_ed25519_sk_to_curve25519' { @((New-PhpBuiltinSigParam 'secret_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_sign_keypair' { @() }
                'sodium_crypto_sign_keypair_from_secretkey_and_publickey' { @((New-PhpBuiltinSigParam 'secret_key' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'public_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_sign_open' { @((New-PhpBuiltinSigParam 'signed_message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'public_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_sign_publickey' { @((New-PhpBuiltinSigParam 'key_pair' $false $false $false $true $null 'string')) }
                'sodium_crypto_sign_secretkey' { @((New-PhpBuiltinSigParam 'key_pair' $false $false $false $true $null 'string')) }
                'sodium_crypto_sign_publickey_from_secretkey' { @((New-PhpBuiltinSigParam 'secret_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_sign_seed_keypair' { @((New-PhpBuiltinSigParam 'seed' $false $false $false $true $null 'string')) }
                'sodium_crypto_sign_verify_detached' { @((New-PhpBuiltinSigParam 'signature' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'public_key' $false $false $false $true $null 'string')) }
                'sodium_crypto_stream' { @((New-PhpBuiltinSigParam 'length' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_stream_keygen' { @() }
                'sodium_crypto_stream_xor' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_stream_xchacha20' { @((New-PhpBuiltinSigParam 'length' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_stream_xchacha20_keygen' { @() }
                'sodium_crypto_stream_xchacha20_xor' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_crypto_stream_xchacha20_xor_ic' { @((New-PhpBuiltinSigParam 'message' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'nonce' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'counter' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string')) }
                'sodium_add' { @((New-PhpBuiltinSigParam 'string1' $false $true $false $true $null 'string'), (New-PhpBuiltinSigParam 'string2' $false $false $false $true $null 'string')) }
                'sodium_compare' { @((New-PhpBuiltinSigParam 'string1' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'string2' $false $false $false $true $null 'string')) }
                'sodium_increment' { @((New-PhpBuiltinSigParam 'string' $false $true $false $true $null 'string')) }
                'sodium_memcmp' { @((New-PhpBuiltinSigParam 'string1' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'string2' $false $false $false $true $null 'string')) }
                'sodium_memzero' { @((New-PhpBuiltinSigParam 'string' $false $true $false $true $null 'string')) }
                'sodium_pad' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'block_size' $false $false $false $true $null 'int')) }
                'sodium_unpad' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'block_size' $false $false $false $true $null 'int')) }
                'sodium_bin2hex' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string')) }
                'sodium_hex2bin' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'ignore' $true $false $false $true (To-PhpBytes '') 'string')) }
                'sodium_bin2base64' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'id' $false $false $false $true $null 'int')) }
                'sodium_base642bin' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'id' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'ignore' $true $false $false $true (To-PhpBytes '') 'string')) }
                'sodium_crypto_scalarmult_base' { @((New-PhpBuiltinSigParam 'secret_key' $false $false $false $true $null 'string')) }
                'password_hash' { @((New-PhpBuiltinSigParam 'password' $false $false $false $true $null 'string' $sensAttr), (New-PhpBuiltinSigParam 'algo' $false $false $false $true $null 'string|int|null'), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array')) }
                'password_verify' { @((New-PhpBuiltinSigParam 'password' $false $false $false $true $null 'string' $sensAttr), (New-PhpBuiltinSigParam 'hash' $false $false $false $true $null 'string')) }
                'password_needs_rehash' { @((New-PhpBuiltinSigParam 'hash' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'algo' $false $false $false $true $null 'string|int|null'), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array')) }
                'password_get_info' { @((New-PhpBuiltinSigParam 'hash' $false $false $false $true $null 'string')) }
                'password_algos' { @() }
                'http_response_code' { @((New-PhpBuiltinSigParam 'response_code' $true $false $false $true $null '?int')) }
                'curl_close' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle')) }
                'curl_copy_handle' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle')) }
                'curl_errno' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle')) }
                'curl_error' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle')) }
                'curl_escape' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string')) }
                'curl_unescape' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string')) }
                'curl_multi_setopt' { @((New-PhpBuiltinSigParam 'multi_handle' $false $false $false $true $null 'CurlMultiHandle'), (New-PhpBuiltinSigParam 'option' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'value' $false $false $false $true $null 'mixed')) }
                'curl_exec' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle')) }
                'curl_file_create' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'mime_type' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'posted_filename' $true $false $false $true $null '?string')) }
                'curl_getinfo' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle'), (New-PhpBuiltinSigParam 'option' $true $false $false $true $null '?int')) }
                'curl_init' { @((New-PhpBuiltinSigParam 'url' $true $false $false $true $null '?string')) }
                'curl_upkeep' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle')) }
                'curl_multi_add_handle' { @((New-PhpBuiltinSigParam 'multi_handle' $false $false $false $true $null 'CurlMultiHandle'), (New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle')) }
                'curl_multi_get_handles' { @((New-PhpBuiltinSigParam 'multi_handle' $false $false $false $true $null 'CurlMultiHandle')) }
                'curl_multi_close' { @((New-PhpBuiltinSigParam 'multi_handle' $false $false $false $true $null 'CurlMultiHandle')) }
                'curl_multi_errno' { @((New-PhpBuiltinSigParam 'multi_handle' $false $false $false $true $null 'CurlMultiHandle')) }
                'curl_multi_exec' { @((New-PhpBuiltinSigParam 'multi_handle' $false $false $false $true $null 'CurlMultiHandle'), (New-PhpBuiltinSigParam 'still_running' $false $true $false $false $null)) }
                'curl_multi_getcontent' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle')) }
                'curl_multi_info_read' { @((New-PhpBuiltinSigParam 'multi_handle' $false $false $false $true $null 'CurlMultiHandle'), (New-PhpBuiltinSigParam 'queued_messages' $true $true $false $true $null)) }
                'curl_multi_init' { @() }
                'curl_multi_remove_handle' { @((New-PhpBuiltinSigParam 'multi_handle' $false $false $false $true $null 'CurlMultiHandle'), (New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle')) }
                'curl_multi_select' { @((New-PhpBuiltinSigParam 'multi_handle' $false $false $false $true $null 'CurlMultiHandle'), (New-PhpBuiltinSigParam 'timeout' $true $false $false $true ([double]1.0) 'float')) }
                'curl_multi_strerror' { @((New-PhpBuiltinSigParam 'error_code' $false $false $false $true $null 'int')) }
                'curl_pause' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle'), (New-PhpBuiltinSigParam 'flags' $false $false $false $true $null 'int')) }
                'curl_reset' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle')) }
                'curl_setopt_array' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle'), (New-PhpBuiltinSigParam 'options' $false $false $false $true $null 'array')) }
                'curl_setopt' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'CurlHandle'), (New-PhpBuiltinSigParam 'option' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'value' $false $false $false $true $null 'mixed')) }
                'curl_share_close' { @((New-PhpBuiltinSigParam 'share_handle' $false $false $false $true $null 'CurlShareHandle')) }
                'curl_share_errno' { @((New-PhpBuiltinSigParam 'share_handle' $false $false $false $true $null 'CurlShareHandle')) }
                'curl_share_init' { @() }
                'curl_share_setopt' { @((New-PhpBuiltinSigParam 'share_handle' $false $false $false $true $null 'CurlShareHandle'), (New-PhpBuiltinSigParam 'option' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'value' $false $false $false $true $null 'mixed')) }
                'curl_share_strerror' { @((New-PhpBuiltinSigParam 'error_code' $false $false $false $true $null 'int')) }
                'curl_share_init_persistent' { @((New-PhpBuiltinSigParam 'share_options' $false $false $false $true $null 'array')) }
                'curl_strerror' { @((New-PhpBuiltinSigParam 'error_code' $false $false $false $true $null 'int')) }
                'curl_version' { @() }
                'gd_info' { @() }
                'imageloadfont' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'imagesetstyle' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'style' $false $false $false $true $null 'array')) }
                'imagecreatetruecolor' { @((New-PhpBuiltinSigParam 'width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'height' $false $false $false $true $null 'int')) }
                'imageistruecolor' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage')) }
                'imagetruecolortopalette' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'dither' $false $false $false $true $null 'bool'), (New-PhpBuiltinSigParam 'num_colors' $false $false $false $true $null 'int')) }
                'imagepalettetotruecolor' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage')) }
                'imagecolormatch' { @((New-PhpBuiltinSigParam 'image1' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'image2' $false $false $false $true $null 'GdImage')) }
                'imagesetthickness' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'thickness' $false $false $false $true $null 'int')) }
                'imagefilledellipse' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'center_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'center_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'height' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagefilledarc' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'center_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'center_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'height' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'start_angle' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'end_angle' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'style' $false $false $false $true $null 'int')) }
                'imagealphablending' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'enable' $false $false $false $true $null 'bool')) }
                'imagesavealpha' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'enable' $false $false $false $true $null 'bool')) }
                'imagelayereffect' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'effect' $false $false $false $true $null 'int')) }
                'imagecolorallocatealpha' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'red' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'green' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'blue' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'alpha' $false $false $false $true $null 'int')) }
                'imagecolorresolvealpha' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'red' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'green' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'blue' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'alpha' $false $false $false $true $null 'int')) }
                'imagecolorclosestalpha' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'red' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'green' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'blue' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'alpha' $false $false $false $true $null 'int')) }
                'imagecolorexactalpha' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'red' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'green' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'blue' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'alpha' $false $false $false $true $null 'int')) }
                'imagecopyresampled' { @((New-PhpBuiltinSigParam 'dst_image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'src_image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'dst_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'dst_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'dst_width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'dst_height' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_height' $false $false $false $true $null 'int')) }
                'imagegrabwindow' { @((New-PhpBuiltinSigParam 'handle' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'client_area' $true $false $false $true $false 'bool')) }
                'imagegrabscreen' { @() }
                'imagerotate' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'angle' $false $false $false $true $null 'float'), (New-PhpBuiltinSigParam 'background_color' $false $false $false $true $null 'int')) }
                'imagesettile' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'tile' $false $false $false $true $null 'GdImage')) }
                'imagesetbrush' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'brush' $false $false $false $true $null 'GdImage')) }
                'imagecreate' { @((New-PhpBuiltinSigParam 'width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'height' $false $false $false $true $null 'int')) }
                'imagetypes' { @() }
                'imagecreatefromstring' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string')) }
                'imagecreatefromgif' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'imagecreatefromjpeg' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'imagecreatefrompng' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'imagecreatefromxbm' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'imagecreatefromxpm' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'imagecreatefromwbmp' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'imagecreatefromgd' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'imagecreatefromgd2' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'imagecreatefromgd2part' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'height' $false $false $false $true $null 'int')) }
                'imagecreatefrombmp' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'imagecreatefromtga' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'imagexbm' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'filename' $false $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'foreground_color' $true $false $false $true $null '?int')) }
                'imagegif' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'file' $true $false $false $true $null)) }
                'imagepng' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'file' $true $false $false $true $null), (New-PhpBuiltinSigParam 'quality' $true $false $false $true ([long]-1) 'int'), (New-PhpBuiltinSigParam 'filters' $true $false $false $true ([long]-1) 'int')) }
                'imagejpeg' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'file' $true $false $false $true $null), (New-PhpBuiltinSigParam 'quality' $true $false $false $true ([long]-1) 'int')) }
                'imagewbmp' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'file' $true $false $false $true $null), (New-PhpBuiltinSigParam 'foreground_color' $true $false $false $true $null '?int')) }
                'imagegd' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'file' $true $false $false $true $null '?string')) }
                'imagegd2' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'file' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'chunk_size' $true $false $false $true ([long]128) 'int'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]1) 'int')) }
                'imagebmp' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'file' $true $false $false $true $null), (New-PhpBuiltinSigParam 'compressed' $true $false $false $true $true 'bool')) }
                'imagedestroy' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage')) }
                'imagecolorallocate' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'red' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'green' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'blue' $false $false $false $true $null 'int')) }
                'imagepalettecopy' { @((New-PhpBuiltinSigParam 'dst' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'src' $false $false $false $true $null 'GdImage')) }
                'imagecolorat' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'int')) }
                'imagecolorclosest' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'red' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'green' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'blue' $false $false $false $true $null 'int')) }
                'imagecolorclosesthwb' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'red' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'green' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'blue' $false $false $false $true $null 'int')) }
                'imagecolordeallocate' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagecolorresolve' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'red' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'green' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'blue' $false $false $false $true $null 'int')) }
                'imagecolorexact' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'red' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'green' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'blue' $false $false $false $true $null 'int')) }
                'imagecolorset' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'red' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'green' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'blue' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'alpha' $true $false $false $true ([long]0) 'int')) }
                'imagecolorsforindex' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagegammacorrect' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'input_gamma' $false $false $false $true $null 'float'), (New-PhpBuiltinSigParam 'output_gamma' $false $false $false $true $null 'float')) }
                'imagesetpixel' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imageline' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'x1' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y1' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'x2' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y2' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagedashedline' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'x1' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y1' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'x2' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y2' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagerectangle' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'x1' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y1' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'x2' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y2' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagefilledrectangle' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'x1' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y1' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'x2' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y2' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagearc' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'center_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'center_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'height' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'start_angle' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'end_angle' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imageellipse' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'center_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'center_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'height' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagefilltoborder' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'border_color' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagefill' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagecolorstotal' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage')) }
                'imagecolortransparent' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'color' $true $false $false $true $null '?int')) }
                'imageinterlace' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'enable' $true $false $false $true $null '?bool')) }
                'imagepolygon' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'points' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'num_points_or_color' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $true $false $false $true $null '?int')) }
                'imageopenpolygon' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'points' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'num_points_or_color' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $true $false $false $true $null '?int')) }
                'imagefilledpolygon' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'points' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'num_points_or_color' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $true $false $false $true $null '?int')) }
                'imagefontwidth' { @((New-PhpBuiltinSigParam 'font' $false $false $false $true $null 'GdFont|int')) }
                'imagefontheight' { @((New-PhpBuiltinSigParam 'font' $false $false $false $true $null 'GdFont|int')) }
                'imagechar' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'font' $false $false $false $true $null 'GdFont|int'), (New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'char' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagecharup' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'font' $false $false $false $true $null 'GdFont|int'), (New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'char' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagestring' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'font' $false $false $false $true $null 'GdFont|int'), (New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagestringup' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'font' $false $false $false $true $null 'GdFont|int'), (New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int')) }
                'imagecopy' { @((New-PhpBuiltinSigParam 'dst_image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'src_image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'dst_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'dst_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_height' $false $false $false $true $null 'int')) }
                'imagecopymerge' { @((New-PhpBuiltinSigParam 'dst_image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'src_image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'dst_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'dst_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_height' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'pct' $false $false $false $true $null 'int')) }
                'imagecopymergegray' { @((New-PhpBuiltinSigParam 'dst_image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'src_image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'dst_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'dst_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_height' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'pct' $false $false $false $true $null 'int')) }
                'imagecopyresized' { @((New-PhpBuiltinSigParam 'dst_image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'src_image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'dst_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'dst_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'dst_width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'dst_height' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'src_height' $false $false $false $true $null 'int')) }
                'imagesx' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage')) }
                'imagesy' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage')) }
                'imagesetclip' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'x1' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y1' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'x2' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y2' $false $false $false $true $null 'int')) }
                'imagegetclip' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage')) }
                'imageftbbox' { @((New-PhpBuiltinSigParam 'size' $false $false $false $true $null 'float'), (New-PhpBuiltinSigParam 'angle' $false $false $false $true $null 'float'), (New-PhpBuiltinSigParam 'font_filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array')) }
                'imagefttext' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'size' $false $false $false $true $null 'float'), (New-PhpBuiltinSigParam 'angle' $false $false $false $true $null 'float'), (New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'font_filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'text' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array')) }
                'imagettfbbox' { @((New-PhpBuiltinSigParam 'size' $false $false $false $true $null 'float'), (New-PhpBuiltinSigParam 'angle' $false $false $false $true $null 'float'), (New-PhpBuiltinSigParam 'font_filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array')) }
                'imagettftext' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'size' $false $false $false $true $null 'float'), (New-PhpBuiltinSigParam 'angle' $false $false $false $true $null 'float'), (New-PhpBuiltinSigParam 'x' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'y' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'color' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'font_filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'text' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array')) }
                'imagefilter' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'filter' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'args' $true $false $true $false $null)) }
                'imageconvolution' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'matrix' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'divisor' $false $false $false $true $null 'float'), (New-PhpBuiltinSigParam 'offset' $false $false $false $true $null 'float')) }
                'imageflip' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'mode' $false $false $false $true $null 'int')) }
                'imageantialias' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'enable' $false $false $false $true $null 'bool')) }
                'imagecrop' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'rectangle' $false $false $false $true $null 'array')) }
                'imagecropauto' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'threshold' $true $false $false $true ([double]0.5) 'float'), (New-PhpBuiltinSigParam 'color' $true $false $false $true ([long]-1) 'int')) }
                'imagescale' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'width' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'height' $true $false $false $true ([long]-1) 'int'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]3) 'int')) }
                'imageaffine' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'affine' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'clip' $true $false $false $true $null '?array')) }
                'imageaffinematrixget' { @((New-PhpBuiltinSigParam 'type' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'options' $false $false $false $true $null)) }
                'imageaffinematrixconcat' { @((New-PhpBuiltinSigParam 'matrix1' $false $false $false $true $null 'array'), (New-PhpBuiltinSigParam 'matrix2' $false $false $false $true $null 'array')) }
                'imagegetinterpolation' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage')) }
                'imagesetinterpolation' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'method' $true $false $false $true ([long]3) 'int')) }
                'imageresolution' { @((New-PhpBuiltinSigParam 'image' $false $false $false $true $null 'GdImage'), (New-PhpBuiltinSigParam 'resolution_x' $true $false $false $true $null '?int'), (New-PhpBuiltinSigParam 'resolution_y' $true $false $false $true $null '?int')) }
                'getimagesizefromstring' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'image_info' $true $true $false $true $null 'array')) }
                'hash' { @((New-PhpBuiltinSigParam 'algo' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'binary' $true $false $false $true $false 'bool'), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array')) }
                'hash_file' { @((New-PhpBuiltinSigParam 'algo' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'binary' $true $false $false $true $false 'bool'), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array')) }
                'hash_hmac' { @((New-PhpBuiltinSigParam 'algo' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string' $sensAttr), (New-PhpBuiltinSigParam 'binary' $true $false $false $true $false 'bool')) }
                'hash_hmac_file' { @((New-PhpBuiltinSigParam 'algo' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string' $sensAttr), (New-PhpBuiltinSigParam 'binary' $true $false $false $true $false 'bool')) }
                'hash_init' { @((New-PhpBuiltinSigParam 'algo' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'key' $true $false $false $true ([AllPhp.ByteValues.PhpBytes]::Empty) 'string' $sensAttr), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array')) }
                'hash_update' { @((New-PhpBuiltinSigParam 'context' $false $false $false $true $null 'HashContext'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string')) }
                'hash_update_stream' { @((New-PhpBuiltinSigParam 'context' $false $false $false $true $null 'HashContext'), (New-PhpBuiltinSigParam 'stream'), (New-PhpBuiltinSigParam 'length' $true $false $false $true ([long]-1) 'int')) }
                'hash_update_file' { @((New-PhpBuiltinSigParam 'context' $false $false $false $true $null 'HashContext'), (New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'stream_context' $true $false $false $true $null)) }
                'hash_final' { @((New-PhpBuiltinSigParam 'context' $false $false $false $true $null 'HashContext'), (New-PhpBuiltinSigParam 'binary' $true $false $false $true $false 'bool')) }
                'hash_copy' { @((New-PhpBuiltinSigParam 'context' $false $false $false $true $null 'HashContext')) }
                'hash_algos' { @() }
                'hash_hmac_algos' { @() }
                'hash_pbkdf2' { @((New-PhpBuiltinSigParam 'algo' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'password' $false $false $false $true $null 'string' $sensAttr), (New-PhpBuiltinSigParam 'salt' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'iterations' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'length' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'binary' $true $false $false $true $false 'bool'), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array')) }
                'hash_equals' { @((New-PhpBuiltinSigParam 'known_string' $false $false $false $true $null 'string' $sensAttr), (New-PhpBuiltinSigParam 'user_string' $false $false $false $true $null 'string' $sensAttr)) }
                'hash_hkdf' { @((New-PhpBuiltinSigParam 'algo' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'key' $false $false $false $true $null 'string' $sensAttr), (New-PhpBuiltinSigParam 'length' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'info' $true $false $false $true ([AllPhp.ByteValues.PhpBytes]::Empty) 'string'), (New-PhpBuiltinSigParam 'salt' $true $false $false $true ([AllPhp.ByteValues.PhpBytes]::Empty) 'string')) }
                'md5' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'binary' $true $false $false $true $false 'bool')) }
                'md5_file' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'binary' $true $false $false $true $false 'bool')) }
                'xmlwriter_open_uri' { @((New-PhpBuiltinSigParam 'uri' $false $false $false $true $null 'string')) }
                'xmlwriter_open_memory' { @() }
                'xmlwriter_set_indent' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter'), (New-PhpBuiltinSigParam 'enable' $false $false $false $true $null 'bool')) }
                'xmlwriter_set_indent_string' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter'), (New-PhpBuiltinSigParam 'indentation' $false $false $false $true $null 'string')) }
                'xmlwriter_start_attribute' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter'), (New-PhpBuiltinSigParam 'name' $false $false $false $true $null 'string')) }
                'xmlwriter_end_attribute' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter')) }
                'xmlwriter_write_attribute' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter'), (New-PhpBuiltinSigParam 'name' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'value' $false $false $false $true $null 'string')) }
                'xmlwriter_start_element' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter'), (New-PhpBuiltinSigParam 'name' $false $false $false $true $null 'string')) }
                'xmlwriter_end_element' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter')) }
                'xmlwriter_full_end_element' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter')) }
                'xmlwriter_write_element' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter'), (New-PhpBuiltinSigParam 'name' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'content' $true $false $false $true $null '?string')) }
                'xmlwriter_start_document' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter'), (New-PhpBuiltinSigParam 'version' $true $false $false $true (To-PhpBytes '1.0') '?string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'standalone' $true $false $false $true $null '?string')) }
                'xmlwriter_end_document' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter')) }
                'xmlwriter_output_memory' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter'), (New-PhpBuiltinSigParam 'flush' $true $false $false $true $true 'bool')) }
                'xmlwriter_flush' { @((New-PhpBuiltinSigParam 'writer' $false $false $false $true $null 'XMLWriter'), (New-PhpBuiltinSigParam 'empty' $true $false $false $true $true 'bool')) }
                'iconv' { @((New-PhpBuiltinSigParam 'from_encoding' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'to_encoding' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string')) }
                'iconv_strlen' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'iconv_substr' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'offset' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'length' $true $false $false $true $null '?int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'iconv_strpos' { @((New-PhpBuiltinSigParam 'haystack' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'needle' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'offset' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'iconv_strrpos' { @((New-PhpBuiltinSigParam 'haystack' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'needle' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'iconv_mime_encode' { @((New-PhpBuiltinSigParam 'field_name' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'field_value' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array')) }
                'iconv_mime_decode' { @((New-PhpBuiltinSigParam 'string' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'iconv_mime_decode_headers' { @((New-PhpBuiltinSigParam 'headers' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'iconv_set_encoding' { @((New-PhpBuiltinSigParam 'type' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $false $false $false $true $null 'string')) }
                'iconv_get_encoding' { @((New-PhpBuiltinSigParam 'type' $true $false $false $true (To-PhpBytes 'all') 'string')) }
                'ob_iconv_handler' { @((New-PhpBuiltinSigParam 'contents' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'status' $false $false $false $true $null 'int')) }
                'libxml_set_streams_context' { @((New-PhpBuiltinSigParam 'context')) }
                'libxml_use_internal_errors' { @((New-PhpBuiltinSigParam 'use_errors' $true $false $false $true $null '?bool')) }
                'libxml_get_last_error' { @() }
                'libxml_get_errors' { @() }
                'libxml_clear_errors' { @() }
                'libxml_disable_entity_loader' { @((New-PhpBuiltinSigParam 'disable' $true $false $false $true $true 'bool')) }
                'libxml_set_external_entity_loader' { @((New-PhpBuiltinSigParam 'resolver_function' $false $false $false $true $null '?callable')) }
                'libxml_get_external_entity_loader' { @() }
                'xml_parser_create' { @((New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string')) }
                'xml_parser_create_ns' { @((New-PhpBuiltinSigParam 'encoding' $true $false $false $true $null '?string'), (New-PhpBuiltinSigParam 'separator' $true $false $false $true (To-PhpBytes ':') 'string')) }
                'xml_set_object' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'object')) }
                'xml_set_element_handler' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'start_handler'), (New-PhpBuiltinSigParam 'end_handler')) }
                'xml_set_character_data_handler' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'handler')) }
                'xml_set_processing_instruction_handler' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'handler')) }
                'xml_set_default_handler' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'handler')) }
                'xml_set_unparsed_entity_decl_handler' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'handler')) }
                'xml_set_notation_decl_handler' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'handler')) }
                'xml_set_external_entity_ref_handler' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'handler')) }
                'xml_set_start_namespace_decl_handler' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'handler')) }
                'xml_set_end_namespace_decl_handler' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'handler')) }
                'xml_parse' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'is_final' $true $false $false $true $false 'bool')) }
                'xml_parse_into_struct' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'values' $false $true), (New-PhpBuiltinSigParam 'index' $true $true $false $true $null)) }
                'xml_get_error_code' { @((New-PhpBuiltinSigParam 'parser')) }
                'xml_error_string' { @((New-PhpBuiltinSigParam 'error_code' $false $false $false $true $null 'int')) }
                'xml_get_current_line_number' { @((New-PhpBuiltinSigParam 'parser')) }
                'xml_get_current_column_number' { @((New-PhpBuiltinSigParam 'parser')) }
                'xml_get_current_byte_index' { @((New-PhpBuiltinSigParam 'parser')) }
                'xml_parser_free' { @((New-PhpBuiltinSigParam 'parser')) }
                'xml_parser_set_option' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'option' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'value')) }
                'xml_parser_get_option' { @((New-PhpBuiltinSigParam 'parser'), (New-PhpBuiltinSigParam 'option' $false $false $false $true $null 'int')) }
                'phpinfo' { @((New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]-1) 'int')) }
                'ob_gzhandler' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'flags' $false $false $false $true $null 'int')) }
                'zlib_get_coding_type' { @() }
                'gzfile' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'use_include_path' $true $false $false $true $false 'bool')) }
                'gzopen' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'mode' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'use_include_path' $true $false $false $true $false 'bool')) }
                'readgzfile' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'use_include_path' $true $false $false $true $false 'bool')) }
                'zlib_encode' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'encoding' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'level' $true $false $false $true ([long]-1) 'int')) }
                'zlib_decode' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'max_length' $true $false $false $true ([long]0) 'int')) }
                'gzdeflate' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'level' $true $false $false $true ([long]-1) 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true ([long]-15) 'int')) }
                'gzencode' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'level' $true $false $false $true ([long]-1) 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true ([long]31) 'int')) }
                'gzcompress' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'level' $true $false $false $true ([long]-1) 'int'), (New-PhpBuiltinSigParam 'encoding' $true $false $false $true ([long]15) 'int')) }
                'gzinflate' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'max_length' $true $false $false $true ([long]0) 'int')) }
                'gzdecode' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'max_length' $true $false $false $true ([long]0) 'int')) }
                'gzuncompress' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'max_length' $true $false $false $true ([long]0) 'int')) }
                'gzwrite' { @((New-PhpBuiltinSigParam 'stream'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'length' $true $false $false $true $null '?int')) }
                'gzputs' { @((New-PhpBuiltinSigParam 'stream'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'length' $true $false $false $true $null '?int')) }
                'gzrewind' { @((New-PhpBuiltinSigParam 'stream')) }
                'gzclose' { @((New-PhpBuiltinSigParam 'stream')) }
                'gzeof' { @((New-PhpBuiltinSigParam 'stream')) }
                'gzgetc' { @((New-PhpBuiltinSigParam 'stream')) }
                'gzpassthru' { @((New-PhpBuiltinSigParam 'stream')) }
                'gzseek' { @((New-PhpBuiltinSigParam 'stream'), (New-PhpBuiltinSigParam 'offset' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'whence' $true $false $false $true ([long]0) 'int')) }
                'gztell' { @((New-PhpBuiltinSigParam 'stream')) }
                'gzread' { @((New-PhpBuiltinSigParam 'stream'), (New-PhpBuiltinSigParam 'length' $false $false $false $true $null 'int')) }
                'gzgets' { @((New-PhpBuiltinSigParam 'stream'), (New-PhpBuiltinSigParam 'length' $true $false $false $true $null '?int')) }
                'deflate_init' { @((New-PhpBuiltinSigParam 'encoding' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array|object')) }
                'deflate_add' { @((New-PhpBuiltinSigParam 'context'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'flush_mode' $true $false $false $true ([long]2) 'int')) }
                'inflate_init' { @((New-PhpBuiltinSigParam 'encoding' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'options' $true $false $false $true (New-PhpArray) 'array|object')) }
                'inflate_add' { @((New-PhpBuiltinSigParam 'context'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'flush_mode' $true $false $false $true ([long]2) 'int')) }
                'inflate_get_status' { @((New-PhpBuiltinSigParam 'context')) }
                'inflate_get_read_len' { @((New-PhpBuiltinSigParam 'context')) }
                'ftell' { @((New-PhpBuiltinSigParam 'stream')) }
                'rewind' { @((New-PhpBuiltinSigParam 'stream')) }
                'fflush' { @((New-PhpBuiltinSigParam 'stream')) }
                'flock' { @((New-PhpBuiltinSigParam 'stream'), (New-PhpBuiltinSigParam 'operation' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'would_block' $true $true $false $false $null '?int')) }
                'fstat' { @((New-PhpBuiltinSigParam 'stream')) }
                'ftruncate' { @((New-PhpBuiltinSigParam 'stream'), (New-PhpBuiltinSigParam 'size' $false $false $false $true $null 'int')) }
                'fpassthru' { @((New-PhpBuiltinSigParam 'stream')) }
                'stream_filter_remove' { @((New-PhpBuiltinSigParam 'stream_filter')) }
                'stream_copy_to_stream' { @((New-PhpBuiltinSigParam 'from'), (New-PhpBuiltinSigParam 'to'), (New-PhpBuiltinSigParam 'length' $true $false $false $true $null '?int'), (New-PhpBuiltinSigParam 'offset' $true $false $false $true ([long]0) 'int')) }
                'stream_set_chunk_size' { @((New-PhpBuiltinSigParam 'stream'), (New-PhpBuiltinSigParam 'size' $false $false $false $true $null 'int')) }
                'gmp_init' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'string|int'), (New-PhpBuiltinSigParam 'base' $true $false $false $true ([long]0) 'int')) }
                'gmp_import' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'word_size' $true $false $false $true ([long]1) 'int'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]17) 'int')) }
                'gmp_export' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'word_size' $true $false $false $true ([long]1) 'int'), (New-PhpBuiltinSigParam 'flags' $true $false $false $true ([long]17) 'int')) }
                'gmp_intval' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_strval' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'base' $true $false $false $true ([long]10) 'int')) }
                'gmp_add' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_sub' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_mul' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_div_qr' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'rounding_mode' $true $false $false $true ([long]0) 'int')) }
                'gmp_div_q' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'rounding_mode' $true $false $false $true ([long]0) 'int')) }
                'gmp_div_r' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'rounding_mode' $true $false $false $true ([long]0) 'int')) }
                'gmp_div' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'rounding_mode' $true $false $false $true ([long]0) 'int')) }
                'gmp_mod' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_divexact' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_neg' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_abs' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_fact' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_sqrt' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_sqrtrem' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_root' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'nth' $false $false $false $true $null 'int')) }
                'gmp_rootrem' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'nth' $false $false $false $true $null 'int')) }
                'gmp_pow' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'exponent' $false $false $false $true $null 'int')) }
                'gmp_powm' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'exponent' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'modulus' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_perfect_square' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_perfect_power' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_prob_prime' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'repetitions' $true $false $false $true ([long]10) 'int')) }
                'gmp_gcd' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_gcdext' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_lcm' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_invert' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_jacobi' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_legendre' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_kronecker' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_cmp' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_sign' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_random_seed' { @((New-PhpBuiltinSigParam 'seed' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_random_bits' { @((New-PhpBuiltinSigParam 'bits' $false $false $false $true $null 'int')) }
                'gmp_random_range' { @((New-PhpBuiltinSigParam 'min' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'max' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_and' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_or' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_com' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_xor' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_setbit' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP'), (New-PhpBuiltinSigParam 'index' $false $false $false $true $null 'int'), (New-PhpBuiltinSigParam 'value' $true $false $false $true $true 'bool')) }
                'gmp_clrbit' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP'), (New-PhpBuiltinSigParam 'index' $false $false $false $true $null 'int')) }
                'gmp_testbit' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'index' $false $false $false $true $null 'int')) }
                'gmp_scan0' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'start' $false $false $false $true $null 'int')) }
                'gmp_scan1' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'start' $false $false $false $true $null 'int')) }
                'gmp_popcount' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_hamdist' { @((New-PhpBuiltinSigParam 'num1' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'num2' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_nextprime' { @((New-PhpBuiltinSigParam 'num' $false $false $false $true $null 'GMP|string|int')) }
                'gmp_binomial' { @((New-PhpBuiltinSigParam 'n' $false $false $false $true $null 'GMP|string|int'), (New-PhpBuiltinSigParam 'k' $false $false $false $true $null 'int')) }
                'bzopen' { @((New-PhpBuiltinSigParam 'file'), (New-PhpBuiltinSigParam 'mode' $false $false $false $true $null 'string')) }
                'bzread' { @((New-PhpBuiltinSigParam 'bz'), (New-PhpBuiltinSigParam 'length' $true $false $false $true ([long]1024) 'int')) }
                'bzwrite' { @((New-PhpBuiltinSigParam 'bz'), (New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'length' $true $false $false $true $null '?int')) }
                'bzflush' { @((New-PhpBuiltinSigParam 'bz')) }
                'bzclose' { @((New-PhpBuiltinSigParam 'bz')) }
                'bzerrno' { @((New-PhpBuiltinSigParam 'bz')) }
                'bzerrstr' { @((New-PhpBuiltinSigParam 'bz')) }
                'bzerror' { @((New-PhpBuiltinSigParam 'bz')) }
                'bzcompress' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'block_size' $true $false $false $true ([long]4) 'int'), (New-PhpBuiltinSigParam 'work_factor' $true $false $false $true ([long]0) 'int')) }
                'bzdecompress' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'use_less_memory' $true $false $false $true $false 'bool')) }
                'zip_open' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string')) }
                'zip_close' { @((New-PhpBuiltinSigParam 'zip')) }
                'zip_read' { @((New-PhpBuiltinSigParam 'zip')) }
                'zip_entry_open' { @((New-PhpBuiltinSigParam 'zip_dp'), (New-PhpBuiltinSigParam 'zip_entry'), (New-PhpBuiltinSigParam 'mode' $true $false $false $true 'rb' 'string')) }
                'zip_entry_close' { @((New-PhpBuiltinSigParam 'zip_ent')) }
                'zip_entry_read' { @((New-PhpBuiltinSigParam 'zip_entry'), (New-PhpBuiltinSigParam 'len' $true $false $false $true ([long]1024) 'int')) }
                'zip_entry_name' { @((New-PhpBuiltinSigParam 'zip_entry')) }
                'zip_entry_filesize' { @((New-PhpBuiltinSigParam 'zip_entry')) }
                'zip_entry_compressedsize' { @((New-PhpBuiltinSigParam 'zip_entry')) }
                'zip_entry_compressionmethod' { @((New-PhpBuiltinSigParam 'zip_entry')) }
                'simplexml_load_file' { @((New-PhpBuiltinSigParam 'filename' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'class_name' $true $false $false $true 'SimpleXMLElement' '?string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'namespace_or_prefix' $true $false $false $true '' 'string'), (New-PhpBuiltinSigParam 'is_prefix' $true $false $false $true $false 'bool')) }
                'simplexml_load_string' { @((New-PhpBuiltinSigParam 'data' $false $false $false $true $null 'string'), (New-PhpBuiltinSigParam 'class_name' $true $false $false $true 'SimpleXMLElement' '?string'), (New-PhpBuiltinSigParam 'options' $true $false $false $true ([long]0) 'int'), (New-PhpBuiltinSigParam 'namespace_or_prefix' $true $false $false $true '' 'string'), (New-PhpBuiltinSigParam 'is_prefix' $true $false $false $true $false 'bool')) }
                'simplexml_import_dom' { @((New-PhpBuiltinSigParam 'node' $false $false $false $true $null 'object'), (New-PhpBuiltinSigParam 'class_name' $true $false $false $true 'SimpleXMLElement' '?string')) }
                default { $null }
            }
            if ($null -eq $ps) { return $null }
            return [pscustomobject]@{ Kind='functiondef'; Name=$low; Params=$ps; ReturnType=''; ReturnByRef=$false; Attributes=@(); IsInternal=$true; AcceptsNamedVariadic=$acceptsNamedVariadic }
        }
        function Resolve-PhpBuiltinNamedArguments([string]$fnName, $callArgs) {
            $low = ConvertTo-PhpAsciiLower $fnName
            $errFnDisp = if ($state.ContainsKey('BuiltinDisplayOverride') -and -not [string]::IsNullOrEmpty([string]$state['BuiltinDisplayOverride'])) { [string]$state['BuiltinDisplayOverride'] } else { $low }
            $def = Get-PhpBuiltinSignatureDef $low
            if ($null -eq $def) {
                throw 'ALL PHP: Named arguments for builtins are not yet supported'
            }
            $params = @($def.Params)
            $bound = [System.Collections.Generic.Dictionary[int,object]]::new()
            $pos = 0
            $sawNamed = $false
            $extraPos = [System.Collections.Generic.List[object]]::new()
            $extraNamed = [System.Collections.Generic.List[object]]::new()
            $extraNamedSeen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            foreach ($arg in @($callArgs)) {
                if ($null -ne $arg -and $arg.PSObject.Properties['PhpType'] -and $arg.PhpType -ceq 'named_argument') {
                    $sawNamed = $true
                    $matchIdx = -1
                    for ($pi = 0; $pi -lt $params.Count; $pi++) {
                        if (-not $params[$pi].Variadic -and (Test-PhpRawNameEqual $params[$pi].Name $arg.Name)) { $matchIdx = $pi; break }
                    }
                    if ($matchIdx -ge 0) {
                        if ($bound.ContainsKey($matchIdx)) {
                            Throw-PhpError 'Error' ('Named parameter $' + $arg.Name + ' overwrites previous argument') 'ALL PHP: Named parameter overwrites previous argument'
                        }
                        $bound[$matchIdx] = $arg.Value
                    } else {
                        $hasVar = ($params.Count -gt 0 -and $params[$params.Count - 1].Variadic)
                        if (-not $hasVar) {
                            Throw-PhpError 'Error' ('Unknown named parameter $' + $arg.Name)
                        }
                        if ($def.PSObject.Properties['AcceptsNamedVariadic'] -and -not [bool]$def.AcceptsNamedVariadic) {
                            if ($low -ceq 'array_multisort' -and $pos -eq 0 -and $bound.Count -eq 0) {
                                $poppedWrap = $null
                                if ($state.CallStack.Count -gt 0 -and $state.CallStack[$state.CallStack.Count - 1].Name -in @('call_user_func','call_user_func_array','forward_static_call','forward_static_call_array')) {
                                    $poppedWrap = $state.CallStack[$state.CallStack.Count - 1]
                                    $state.CallStack.RemoveAt($state.CallStack.Count - 1)
                                }
                                $pushedMsErr = $false
                                if ($null -ne $state.ActiveBuiltinFrame) {
                                    [void]$state.CallStack.Add($state.ActiveBuiltinFrame)
                                    $pushedMsErr = $true
                                }
                                try {
                                    Throw-PhpError 'ArgumentCountError' 'array_multisort() expects at least 1 argument, 0 given'
                                } finally {
                                    if ($pushedMsErr -and $state.CallStack.Count -gt 0) { $state.CallStack.RemoveAt($state.CallStack.Count - 1) }
                                    if ($null -ne $poppedWrap) { [void]$state.CallStack.Add($poppedWrap) }
                                }
                            }
                            Throw-PhpError 'ArgumentCountError' ($errFnDisp + '() does not accept unknown named parameters')
                        }
                        if (-not $extraNamedSeen.Add([string]$arg.Name)) {
                            Throw-PhpError 'Error' ('Named parameter $' + $arg.Name + ' overwrites previous argument')
                        }
                        [void]$extraNamed.Add($arg)
                    }
                } else {
                    if ($sawNamed) {
                        Throw-PhpError 'Error' 'Cannot use positional argument after named argument'
                    }
                    if ($pos -lt $params.Count -and -not $params[$pos].Variadic) {
                        $bound[$pos] = $arg
                        $pos++
                    } else {
                        [void]$extraPos.Add($arg)
                    }
                }
            }
            $maxNonVarBound = -1
            for ($pi = 0; $pi -lt $params.Count; $pi++) {
                if (-not $params[$pi].Variadic -and $bound.ContainsKey($pi)) { $maxNonVarBound = $pi }
            }
            $resolved = [System.Collections.Generic.List[object]]::new()
            for ($pi = 0; $pi -lt $params.Count; $pi++) {
                $p = $params[$pi]
                if ($p.Variadic) {
                    foreach ($ep in $extraPos) { [void]$resolved.Add($ep) }
                    foreach ($en in $extraNamed) { [void]$resolved.Add($en) }
                    break
                }
                if ($bound.ContainsKey($pi)) {
                    [void]$resolved.Add($bound[$pi])
                } elseif (-not $p.Optional) {
                    Throw-PhpError 'ArgumentCountError' ($errFnDisp + '(): Argument #' + ($pi + 1) + ' ($' + $p.Name + ') not passed')
                } elseif ($pi -lt $maxNonVarBound -or $extraPos.Count -gt 0) {
                    if (-not [bool]$p.HasKnownDefault) {
                        Throw-PhpError 'ArgumentCountError' ($errFnDisp + '(): Argument #' + ($pi + 1) + ' ($' + $p.Name + ') must be passed explicitly, because the default value is not known')
                    }
                    [void]$resolved.Add((Copy-PhpValue $p.DefaultValue))
                }
            }
            return ,($resolved.ToArray())
        }
        function Get-PhpFccSignatureDef($fcc) {
            if ($null -eq $fcc) { return $null }
            if ($fcc.PSObject.Properties['MethodDef'] -and $null -ne $fcc.MethodDef) { return $fcc.MethodDef }
            if (($fcc.PSObject.Properties['UseMagicCall'] -and [bool]$fcc.UseMagicCall) -or ($fcc.PSObject.Properties['UseMagicStatic'] -and [bool]$fcc.UseMagicStatic)) {
                return [pscustomobject]@{
                    Kind='functiondef'; Name=[string]$fcc.Name
                    Params=@([pscustomobject]@{ Name='arguments'; Default=$null; Optional=$false; ByRef=$false; Variadic=$true; TypeName='mixed'; Promoted=$false })
                    ReturnType=''; ReturnByRef=$false; Attributes=@(); IsInternal=$true
                }
            }
            if ($fcc.Mode -ceq 'function') {
                if ($state.Functions.ContainsKey($fcc.Name)) { return $state.Functions[$fcc.Name] }
                return (Get-PhpBuiltinSignatureDef ([string]$fcc.Name))
            }
            if ($fcc.Mode -ceq 'method') { return (Find-OptionalPhpMethod ([string]$fcc.BoundThis.Class) ([string]$fcc.Name)) }
            if ($fcc.Mode -ceq 'static') { return (Find-OptionalPhpMethod ([string]$fcc.Class) ([string]$fcc.Name)) }
            return $null
        }
        function Get-PhpClosureStaticVarDecls($definition) {
            $declsOut = [System.Collections.Generic.List[object]]::new()
            if ($null -eq $definition -or -not $definition.PSObject.Properties['Body'] -or $null -eq $definition.Body) { return $declsOut }
            $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            $stack = [System.Collections.Generic.Stack[object]]::new()
            $stack.Push($definition.Body)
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
                if ($k -in @('closure','functiondef','class','interface','trait','enum')) { continue }
                if ($k -ceq 'staticdecl') {
                    if ($cur.PSObject.Properties['Decls'] -and $null -ne $cur.Decls) {
                        foreach ($sv in @($cur.Decls)) {
                            if ($null -ne $sv -and $sv.PSObject.Properties['Name'] -and $seen.Add([string]$sv.Name)) {
                                $svInit = if ($sv.PSObject.Properties['Init']) { $sv.Init } else { $null }
                                [void]$declsOut.Add([pscustomobject]@{ Name=[string]$sv.Name; Init=$svInit })
                            }
                        }
                    }
                    continue
                }
                foreach ($prop in $cur.PSObject.Properties) {
                    if ($prop.Name -in @('Kind','Line','DefinitionLine','SourcePath','Name','Op','Type','Attributes','StrictSourceUnit')) { continue }
                    $pv = $prop.Value
                    if ($null -ne $pv -and ($pv -is [pscustomobject] -or ($pv -is [System.Collections.IEnumerable] -and -not ($pv -is [string])))) {
                        $stack.Push($pv)
                    }
                }
            }
            return $declsOut
        }
        function Get-PhpClosureStaticVarNames($definition) {
            $names = [System.Collections.Generic.List[string]]::new()
            foreach ($sd in (Get-PhpClosureStaticVarDecls $definition)) {
                [void]$names.Add([string]$sd.Name)
            }
            return $names
        }
        function Evaluate-PhpClosureStaticInitialValue($initNode) {
            if ($null -eq $initNode) { return $null }
            $prevInC = ($state.ContainsKey('InConstExpr') -and [bool]$state['InConstExpr'])
            $prevQD = $state.QuietDepth
            $state['InConstExpr'] = $true
            $state.QuietDepth++
            try {
                return (Copy-PhpValue (Invoke-PhpExpr $initNode))
            } catch {
                return $null
            } finally {
                $state.QuietDepth = $prevQD
                $state['InConstExpr'] = $prevInC
            }
        }
        function Format-PhpBytesDump($value, [string]$pad, $referenceContext=$null, [bool]$includeRefcount=$false) {
            $builder=[AllPhp.ByteValues.PhpByteBuilder]::new()
            $referenceMark=''
            if (Is-PhpRefCell $value) {
                if($pad.Length-gt0 -and $null-ne$referenceContext -and (Get-PhpReferenceOwnerCount $referenceContext $value)-gt1){$referenceMark='&'}
                $value=$value.Value
            }
            if ($null -eq $value) { $builder.AppendUtf8($pad+$referenceMark+"NULL`n");return $builder.ToPhpBytes() }
            if ($value -is [bool]) {
                $text=if($value){'true'}else{'false'}
                $builder.AppendUtf8($pad+$referenceMark+'bool('+$text+")`n");return $builder.ToPhpBytes()
            }
            if ($value -is [long]) {
                $builder.AppendUtf8($pad+$referenceMark+'int('+$value.ToString([Globalization.CultureInfo]::InvariantCulture)+")`n")
                return $builder.ToPhpBytes()
            }
            if ($value -is [double]) {
                $builder.AppendUtf8($pad+$referenceMark+'float('+(Format-PhpFloat $value (Get-PhpSerializePrecision))+")`n");return $builder.ToPhpBytes()
            }
            if (Is-PhpStringValue $value) {
                $bytes=To-PhpBytes $value
                $rcStr = if ($includeRefcount) { ' interned' } else { '' }
                $builder.AppendUtf8($pad+$referenceMark+'string('+$bytes.Length+') "');$builder.Append($bytes)
                $builder.AppendUtf8('"'+$rcStr+"`n");return $builder.ToPhpBytes()
            }
            if (Is-PhpArray $value) {
                if($null-eq$referenceContext){$referenceContext=if(-not$includeRefcount -and -not (Test-PhpValuesContainRefCell @($value))){New-PhpEmptyReferenceContext}else{New-PhpReferenceContext @($value)}}
                foreach($backing in $referenceContext.DumpArrays){
                    if([object]::ReferenceEquals($backing,$value.ReferenceBacking)){$builder.AppendUtf8($pad+"*RECURSION*`n");return $builder.ToPhpBytes()}
                }
                [void]$referenceContext.DumpArrays.Add($value.ReferenceBacking)
                try {
                $arrOpen = if ($includeRefcount) { ' refcount(2){' } else { ' {' }
                $builder.AppendUtf8($pad+$referenceMark+'array('+$value.Items.Count+')'+$arrOpen+"`n")
                foreach($key in $value.Items.Keys) {
                    if($key.IsInteger){$builder.AppendUtf8($pad+'  ['+$key.IntegerValue+"]=>`n")}
                    else{$builder.AppendUtf8($pad+'  ["');$builder.Append($key.BytesValue);$builder.AppendUtf8("`"]=>`n")}
                    $builder.Append((Format-PhpBytesDump $value.Items[$key] ($pad+'  ') $referenceContext $includeRefcount))
                }
                $builder.AppendUtf8($pad+"}`n");return $builder.ToPhpBytes()
                } finally {$referenceContext.DumpArrays.RemoveAt($referenceContext.DumpArrays.Count-1)}
            }
            if ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'closure') {
                if ($null -eq $referenceContext) { $referenceContext = if (-not $includeRefcount -and -not (Test-PhpValuesContainRefCell @($value))) { New-PhpEmptyReferenceContext } else { New-PhpReferenceContext @($value) } }
                foreach ($seen in $state.DumpStack) {
                    if ([object]::ReferenceEquals($seen, $value)) {
                        $builder.AppendUtf8($pad + "*RECURSION*`n")
                        return $builder.ToPhpBytes()
                    }
                }
                [void]$state.DumpStack.Add($value)
                try {
                $cid = if ($value.PSObject.Properties['Id']) { $value.Id } else { 0 }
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
                $hasCThis = ($null -ne $value.BoundThis)
                $cParamsList = if ($null -ne $cDef -and $cDef.PSObject.Properties['Params']) { @($cDef.Params) } else { @() }
                $hasCParams = ($cParamsList.Count -gt 0)
                $cFieldCount = 3 + $(if ($hasCStatic) { 1 } else { 0 }) + $(if ($hasCThis) { 1 } else { 0 }) + $(if ($hasCParams) { 1 } else { 0 })
                $objOpen = if ($includeRefcount) { ' refcount(2){' } else { ' {' }
                $builder.AppendUtf8($pad+$referenceMark+'object(Closure)#'+$cid+' ('+$cFieldCount+')'+$objOpen+"`n")
                $builder.AppendUtf8($pad+'  ["name"]=>'+"`n")
                $builder.Append((Format-PhpBytesDump (To-PhpBytes $cName) ($pad+'  ') $referenceContext $includeRefcount))
                $builder.AppendUtf8($pad+'  ["file"]=>'+"`n")
                $builder.Append((Format-PhpBytesDump (To-PhpBytes $cFile) ($pad+'  ') $referenceContext $includeRefcount))
                $builder.AppendUtf8($pad+'  ["line"]=>'+"`n")
                $builder.Append((Format-PhpBytesDump $cLine ($pad+'  ') $referenceContext $includeRefcount))
                if ($hasCStatic) {
                    $builder.AppendUtf8($pad+'  ["static"]=>'+"`n")
                    $builder.Append((Format-PhpBytesDump $cStaticArr ($pad+'  ') $referenceContext $includeRefcount))
                }
                if ($hasCThis) {
                    $builder.AppendUtf8($pad+'  ["this"]=>'+"`n")
                    $builder.Append((Format-PhpBytesDump $value.BoundThis ($pad+'  ') $referenceContext $includeRefcount))
                }
                if ($hasCParams) {
                    $cParamArr = New-PhpArray
                    foreach ($cp in $cParamsList) {
                        $cpReq = (-not ($cp.PSObject.Properties['Variadic'] -and [bool]$cp.Variadic) -and ($null -eq $cp.Default -or ($cp.PSObject.Properties['DefaultIgnoredBeforeRequired'] -and [bool]$cp.DefaultIgnoredBeforeRequired)))
                        $cpLbl = if ($cpReq) { '<required>' } else { '<optional>' }
                        Set-PhpArrayItem $cParamArr ('$' + [string]$cp.Name) (To-PhpBytes $cpLbl) $false
                    }
                    $builder.AppendUtf8($pad+'  ["parameter"]=>'+"`n")
                    $builder.Append((Format-PhpBytesDump $cParamArr ($pad+'  ') $referenceContext $includeRefcount))
                }
                $builder.AppendUtf8($pad+"}`n")
                return $builder.ToPhpBytes()
                } finally { $state.DumpStack.RemoveAt($state.DumpStack.Count - 1) }
            }
            if ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'first_class_callable') {
                foreach ($seen in $state.DumpStack) {
                    if ([object]::ReferenceEquals($seen, $value)) {
                        $builder.AppendUtf8($pad + "*RECURSION*`n")
                        return $builder.ToPhpBytes()
                    }
                }
                [void]$state.DumpStack.Add($value)
                try {
                $cid = if ($value.PSObject.Properties['Id']) { $value.Id } else { 0 }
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
                $paramList = if ($null -ne $fccDef) { @($fccDef.Params) } else { @() }
                $hasThisField = ($value.Mode -ceq 'method' -and $value.PSObject.Properties['BoundThis'] -and $null -ne $value.BoundThis)
                $fieldCount = 1 + $(if ($hasFccStatic) { 1 } else { 0 }) + $(if ($hasThisField) { 1 } else { 0 }) + $(if ($paramList.Count -gt 0) { 1 } else { 0 })
                $objOpen = if ($includeRefcount) { ' refcount(2){' } else { ' {' }
                $builder.AppendUtf8($pad+$referenceMark+'object(Closure)#'+$cid+' ('+$fieldCount+')'+$objOpen+"`n")
                $builder.AppendUtf8($pad+'  ["function"]=>'+"`n")
                $builder.Append((Format-PhpBytesDump (To-PhpBytes $fnDisp) ($pad+'  ') $referenceContext $includeRefcount))
                if ($hasFccStatic) {
                    $builder.AppendUtf8($pad+'  ["static"]=>'+"`n")
                    $builder.Append((Format-PhpBytesDump $fccStaticArr ($pad+'  ') $referenceContext $includeRefcount))
                }
                if ($hasThisField) {
                    $builder.AppendUtf8($pad+'  ["this"]=>'+"`n")
                    $builder.Append((Format-PhpBytesDump $value.BoundThis ($pad+'  ') $referenceContext $includeRefcount))
                }
                if ($paramList.Count -gt 0) {
                    $paramArr = New-PhpArray
                    foreach ($pp in $paramList) {
                        $isReq = ($null -eq $pp.Default -and -not ($pp.PSObject.Properties['Optional'] -and [bool]$pp.Optional) -and -not ($pp.PSObject.Properties['Variadic'] -and [bool]$pp.Variadic))
                        $pLabel = if ($isReq) { '<required>' } else { '<optional>' }
                        Set-PhpArrayItem $paramArr ('$' + [string]$pp.Name) (To-PhpBytes $pLabel) $false
                    }
                    $builder.AppendUtf8($pad+'  ["parameter"]=>'+"`n")
                    $builder.Append((Format-PhpBytesDump $paramArr ($pad+'  ') $referenceContext $includeRefcount))
                }
                $builder.AppendUtf8($pad+"}`n")
                return $builder.ToPhpBytes()
                } finally { $state.DumpStack.RemoveAt($state.DumpStack.Count - 1) }
            }
            if ($null -ne $value -and $value -is [pscustomobject] -and (($value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'resource') -or ($value.PSObject.Properties['IsPhpResource'] -and [bool]$value.IsPhpResource))) {
                $resId = if ($value.PSObject.Properties['ResourceId'] -and [long]$value.ResourceId -gt 0) { [long]$value.ResourceId } elseif ($value.PSObject.Properties['Id']) { [long]$value.Id } else { [long]0 }
                $resType = if ($value.PSObject.Properties['Class'] -and -not [string]::IsNullOrEmpty([string]$value.Class)) { [string]$value.Class } else { 'Unknown' }
                $builder.AppendUtf8($pad+$referenceMark+'resource('+$resId+') of type ('+$resType+")`n")
                return $builder.ToPhpBytes()
            }
            if (Is-PhpObject $value) {
                $dispClass = Format-PhpClassDisplayName ([string]$value.Class)
                if (-not $includeRefcount -and $state.Classes.ContainsKey($value.Class) -and
                    $state.Classes[$value.Class].PSObject.Properties['Enum'] -and
                    $state.Classes[$value.Class].Enum) {
                    $builder.AppendUtf8($pad+$referenceMark+'enum('+$dispClass+'::')
                    $builder.Append((To-PhpBytes $value.Props['name']))
                    $builder.AppendUtf8(")`n");return $builder.ToPhpBytes()
                }
                if ($null -eq $referenceContext) { $referenceContext = if (-not $includeRefcount -and -not (Test-PhpValuesContainRefCell @($value))) { New-PhpEmptyReferenceContext } else { New-PhpReferenceContext @($value) } }
                foreach($seen in $state.DumpStack) {
                    if([object]::ReferenceEquals($seen,$value)) {
                        $builder.AppendUtf8($pad+"*RECURSION*`n");return $builder.ToPhpBytes()
                    }
                }
                [void]$state.DumpStack.Add($value)
                try {
                    $id=0
                    if($value.PSObject.Properties['Id']){$id=$value.Id}
                    $objOpen = if ($includeRefcount) {
                        $objRefs = 0
                        if ($referenceContext.PSObject.Properties['ObjectHandleCounts'] -and $referenceContext.ObjectHandleCounts.ContainsKey([Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($value))) {
                            $objRefs = $referenceContext.ObjectHandleCounts[[Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($value)]
                        }
                        if ($objRefs -lt 1) { $objRefs = 1 }
                        ' refcount(' + $objRefs + '){'
                    } else { ' {' }
                    if ($value.Class -ieq 'WeakReference') {
                        $wt = if ($value.PSObject.Properties['WeakTarget']) { $value.WeakTarget } else { $null }
                        $builder.AppendUtf8($pad+$referenceMark+'object(WeakReference)#'+$id+' (1)'+$objOpen+"`n")
                        $builder.AppendUtf8($pad+'  ["object"]=>'+"`n")
                        $builder.Append((Format-PhpBytesDump $wt ($pad+'  ') $referenceContext $includeRefcount))
                        $builder.AppendUtf8($pad+"}`n");return $builder.ToPhpBytes()
                    }
                    if ($value.Class -ieq 'WeakMap' -and $value.PSObject.Properties['WeakEntries']) {
                        $wEntries = @($value.WeakEntries)
                        $builder.AppendUtf8($pad+$referenceMark+'object(WeakMap)#'+$id+' ('+$wEntries.Count+')'+$objOpen+"`n")
                        for ($wi = 0; $wi -lt $wEntries.Count; $wi++) {
                            $we = $wEntries[$wi]
                            $builder.AppendUtf8($pad+'  ['+$wi+"]=>`n")
                            $pairOpen = if ($includeRefcount) { ' refcount(1){' } else { ' {' }
                            $builder.AppendUtf8($pad+'  array(2)'+$pairOpen+"`n")
                            $builder.AppendUtf8($pad+'    ["key"]=>'+"`n")
                            $builder.Append((Format-PhpBytesDump $we.KeyObj ($pad+'    ') $referenceContext $includeRefcount))
                            $builder.AppendUtf8($pad+'    ["value"]=>'+"`n")
                            if ($we.ValueCell.PSObject.Properties['IsWeakMapRef'] -and [bool]$we.ValueCell.IsWeakMapRef) {
                                for ($rci = 0; $rci -lt $referenceContext.Cells.Count; $rci++) {
                                    if ([object]::ReferenceEquals($referenceContext.Cells[$rci], $we.ValueCell) -and $referenceContext.Counts[$rci] -lt 2) {
                                        $referenceContext.Counts[$rci] = [long]2
                                        break
                                    }
                                }
                            }
                            $builder.Append((Format-PhpBytesDump $we.ValueCell ($pad+'    ') $referenceContext $includeRefcount))
                            $builder.AppendUtf8($pad+"  }`n")
                        }
                        $builder.AppendUtf8($pad+"}`n");return $builder.ToPhpBytes()
                    }
                    if ($value.Class -ieq 'Generator' -and $value.PSObject.Properties['GeneratorState'] -and $null -ne $value.GeneratorState) {
                        $gs = $value.GeneratorState
                        $genFnName = if ($gs.Owner.Length -gt 0) {
                            [string]$gs.Owner + '::' + [string]$gs.Definition.Name
                        } elseif ($null -ne $gs.Closure) {
                            Get-PhpClosureDisplayName $gs.Closure $gs.Definition
                        } else {
                            [string]$gs.Definition.Name
                        }
                        $builder.AppendUtf8($pad+$referenceMark+'object(Generator)#'+$id+' (1)'+$objOpen+"`n")
                        $builder.AppendUtf8($pad+'  ["function"]=>'+"`n")
                        $builder.Append((Format-PhpBytesDump (To-PhpBytes $genFnName) ($pad+'  ') $referenceContext $includeRefcount))
                        $builder.AppendUtf8($pad+"}`n");return $builder.ToPhpBytes()
                    }
                    $debugMagic=Find-OptionalPhpMethod $value.Class '__debugInfo'
                    if ($null -ne $debugMagic) {
                        $debugArr=Invoke-PhpMethod $value '__debugInfo' @()
                        if ($null -eq $debugArr) {
                            Write-PhpDiagnostic 8192 ('Returning null from ' + (Format-PhpClassDisplayName $value.Class) + '::__debugInfo() is deprecated, return an empty array instead')
                            $debugArr=New-PhpArray
                        } elseif (-not (Is-PhpArray $debugArr)) {
                            Throw-PhpRuntimeFatalError '__debuginfo() must return an array' 'ALL PHP: __debuginfo() must return an array'
                        }
                        $dbgObjPrefix = 'object('
                        if ($value.PSObject.Properties['LazyState'] -and $null -ne $value.LazyState) {
                            if ($value.LazyState.Mode -ceq 'proxy') { $dbgObjPrefix = 'lazy proxy object(' }
                            elseif (-not [bool]$value.LazyState.Initialized -and -not [bool]$value.LazyState.Initializing) { $dbgObjPrefix = 'lazy ghost object(' }
                        }
                        $builder.AppendUtf8($pad+$referenceMark+$dbgObjPrefix+$dispClass+')#'+$id+' ('+$debugArr.Items.Count+')'+$objOpen+"`n")
                        $debugRefContext=if($null-ne$referenceContext){$referenceContext}elseif(-not$includeRefcount -and -not(Test-PhpValuesContainRefCell @($debugArr))){New-PhpEmptyReferenceContext}else{New-PhpReferenceContext @($debugArr)}
                        foreach($dKey in $debugArr.Items.Keys) {
                            if ($dKey.IsInteger) {
                                $builder.AppendUtf8($pad+'  ['+$dKey.IntegerValue+"]=>`n")
                            } else {
                                $dBytes=$dKey.BytesValue.ToArray()
                                if ($dBytes.Length -ge 3 -and $dBytes[0] -eq 0) {
                                    $secondZero=[Array]::IndexOf($dBytes,[byte]0,1)
                                    if ($secondZero -gt 1) {
                                        $scopeText=Format-PhpClassDisplayName ([Text.Encoding]::UTF8.GetString($dBytes,1,$secondZero-1))
                                        $propNameText=[Text.Encoding]::UTF8.GetString($dBytes,$secondZero+1,$dBytes.Length-$secondZero-1)
                                        $visSuffix=if($scopeText -ceq '*'){':protected'}else{':"'+$scopeText+'":private'}
                                        $builder.AppendUtf8($pad+'  ["'+$propNameText+'"'+$visSuffix+"]=>`n")
                                    } else {
                                        $builder.AppendUtf8($pad+'  ["');$builder.Append($dKey.BytesValue);$builder.AppendUtf8("`"]=>`n")
                                    }
                                } else {
                                    $builder.AppendUtf8($pad+'  ["');$builder.Append($dKey.BytesValue);$builder.AppendUtf8("`"]=>`n")
                                }
                            }
                            $builder.Append((Format-PhpBytesDump $debugArr.Items[$dKey] ($pad+'  ') $debugRefContext $includeRefcount))
                        }
                        $builder.AppendUtf8($pad+"}`n");return $builder.ToPhpBytes()
                    }
                    if ($value.PSObject.Properties['LazyState'] -and $null -ne $value.LazyState -and $value.LazyState.Mode -ceq 'proxy' -and [bool]$value.LazyState.Initialized) {
                        $builder.AppendUtf8($pad+$referenceMark+'lazy proxy object('+$dispClass+')#'+$id+' (1)'+$objOpen+"`n")
                        $builder.AppendUtf8($pad+'  ["instance"]=>'+"`n")
                        $realInstDump = $value.LazyState.RealInstance
                        $addedRealRefCount = $false
                        $prevRealRefCount = [long]0
                        $realHadRefKey = $false
                        $realHid = 0
                        if ($includeRefcount -and $null -ne $referenceContext -and $referenceContext.PSObject.Properties['ObjectHandleCounts'] -and (Is-PhpObject $realInstDump)) {
                            $realHid = [Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($realInstDump)
                            $realHadRefKey = $referenceContext.ObjectHandleCounts.ContainsKey($realHid)
                            if ($realHadRefKey) {
                                $prevRealRefCount = [long]$referenceContext.ObjectHandleCounts[$realHid]
                                $referenceContext.ObjectHandleCounts[$realHid] = $prevRealRefCount + [long]1
                            } else {
                                $referenceContext.ObjectHandleCounts[$realHid] = [long]2
                            }
                            $addedRealRefCount = $true
                        }
                        try {
                            $builder.Append((Format-PhpBytesDump $realInstDump ($pad+'  ') $referenceContext $includeRefcount))
                        } finally {
                            if ($addedRealRefCount) {
                                if ($realHadRefKey) { $referenceContext.ObjectHandleCounts[$realHid] = $prevRealRefCount }
                                else { [void]$referenceContext.ObjectHandleCounts.Remove($realHid) }
                            }
                        }
                        $builder.AppendUtf8($pad+"}`n");return $builder.ToPhpBytes()
                    }
                    $plainObjPrefix = 'object('
                    if ($value.PSObject.Properties['LazyState'] -and $null -ne $value.LazyState -and -not [bool]$value.LazyState.Initialized -and -not [bool]$value.LazyState.Initializing) {
                        $plainObjPrefix = if ($value.LazyState.Mode -ceq 'proxy') { 'lazy proxy object(' } else { 'lazy ghost object(' }
                    }
                    $entries=Get-PhpObjectDumpEntries $value
                    if ($state.PreludeLoaded -and (Test-PhpInstanceOf $value.Class 'XMLReader')) {
                        $xrProps = [System.Collections.Generic.List[object]]::new()
                        foreach ($xe in $entries) { [void]$xrProps.Add($xe) }
                        foreach ($xvn in @('attributeCount','baseURI','depth','hasAttributes','hasValue','isDefault','isEmptyElement','localName','name','namespaceURI','nodeType','prefix','value','xmlLang')) {
                            $xvRes = Invoke-PhpXmlReaderOp 'XMLReader::getPropRaw' $value @((To-PhpBytes $xvn))
                            if ($null -ne $xvRes -and $xvRes.PSObject.Properties['XmlReaderUnsetProp'] -and [bool]$xvRes.XmlReaderUnsetProp) {
                                continue
                            }
                            [void]$xrProps.Add([pscustomobject]@{
                                Name=$xvn; Suffix=''; PlainSuffix=''; Present=$true; TypeName=''
                                Visibility='public'; Owner='XMLReader'; Storage=$null; StorageKey=$xvn
                                Value=$xvRes
                            })
                        }
                        $entries = $xrProps.ToArray()
                    }
                    $count=0
                    foreach($entry in $entries){if($entry.Present){$count++}}
                    if ($value.PSObject.Properties['UnsettingPropCount'] -and [int]$value.UnsettingPropCount -gt 0) { $count += [int]$value.UnsettingPropCount }
                    $builder.AppendUtf8($pad+$referenceMark+$plainObjPrefix+$dispClass+')#'+$id+' ('+$count+')'+$objOpen+"`n")
                    foreach($entry in $entries) {
                        $propDumpKey = if ($entry.Suffix -ceq '') { To-PhpKey (To-PhpBytes ([string]$entry.Name)) } else { $null }
                        if ($null -ne $propDumpKey -and $propDumpKey.IsInteger) {
                            $builder.AppendUtf8($pad+'  ['+$propDumpKey.IntegerValue+"]=>`n")
                        } else {
                            $builder.AppendUtf8($pad+'  ["'+$entry.Name+'"'+$entry.Suffix+"]=>`n")
                        }
                        if($entry.Present){$builder.Append((Format-PhpBytesDump $entry.Value ($pad+'  ') $referenceContext $includeRefcount))}
                        else{$builder.AppendUtf8($pad+'  uninitialized('+$entry.TypeName+")`n")}
                    }
                    $builder.AppendUtf8($pad+"}`n");return $builder.ToPhpBytes()
                } finally {$state.DumpStack.RemoveAt($state.DumpStack.Count-1)}
            }
            throw 'ALL PHP: var_dump() of this value type is not implemented'
        }
        function Format-PhpBytesPrintR($value, [int]$indent) {
            if (Is-PhpRefCell $value) { $value=$value.Value }
            $pad=' '*$indent
            $builder=[AllPhp.ByteValues.PhpByteBuilder]::new()
            if(Is-PhpArray $value) {
                $builder.AppendUtf8("Array`n"+$pad+"(`n")
                foreach($key in $value.Items.Keys) {
                    $builder.AppendUtf8($pad+'    [')
                    $builder.Append((To-PhpBytes (Get-PhpKeyValue $key)))
                    $builder.AppendUtf8('] => ')
                    $builder.Append((Format-PhpBytesPrintR $value.Items[$key] ($indent+8)))
                    $builder.AppendUtf8("`n")
                }
                $builder.AppendUtf8($pad+")`n");return $builder.ToPhpBytes()
            }
            if ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'closure') {
                foreach ($seen in $state.DumpStack) {
                    if ([object]::ReferenceEquals($seen, $value)) { return [AllPhp.ByteValues.PhpBytes]::FromUtf8('*RECURSION*') }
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
                    $builder.AppendUtf8("Closure Object`n" + $pad + "(`n")
                    $builder.AppendUtf8($pad + '    [name] => ' + $cName + "`n")
                    $builder.AppendUtf8($pad + '    [file] => ' + $cFile + "`n")
                    $builder.AppendUtf8($pad + '    [line] => ' + $cLine.ToString([Globalization.CultureInfo]::InvariantCulture) + "`n")
                    if ($hasCStatic) {
                        $builder.AppendUtf8($pad + '    [static] => ')
                        $builder.Append((Format-PhpBytesPrintR $cStaticArr ($indent + 8)))
                        $builder.AppendUtf8("`n")
                    }
                    if ($null -ne $value.BoundThis) {
                        $builder.AppendUtf8($pad + '    [this] => ')
                        $builder.Append((Format-PhpBytesPrintR $value.BoundThis ($indent + 8)))
                        $builder.AppendUtf8("`n")
                    }
                    $cParamsList = if ($null -ne $cDef -and $cDef.PSObject.Properties['Params']) { @($cDef.Params) } else { @() }
                    if ($cParamsList.Count -gt 0) {
                        $cParamArr = New-PhpArray
                        foreach ($cp in $cParamsList) {
                            $cpReq = (-not ($cp.PSObject.Properties['Variadic'] -and [bool]$cp.Variadic) -and ($null -eq $cp.Default -or ($cp.PSObject.Properties['DefaultIgnoredBeforeRequired'] -and [bool]$cp.DefaultIgnoredBeforeRequired)))
                            $cpLbl = if ($cpReq) { '<required>' } else { '<optional>' }
                            Set-PhpArrayItem $cParamArr ('$' + [string]$cp.Name) (To-PhpBytes $cpLbl) $false
                        }
                        $builder.AppendUtf8($pad + '    [parameter] => ')
                        $builder.Append((Format-PhpBytesPrintR $cParamArr ($indent + 8)))
                        $builder.AppendUtf8("`n")
                    }
                    $builder.AppendUtf8($pad + ")`n")
                    return $builder.ToPhpBytes()
                } finally { $state.DumpStack.RemoveAt($state.DumpStack.Count - 1) }
            }
            if ($null -ne $value -and $value.PSObject.Properties['PhpType'] -and $value.PhpType -ceq 'first_class_callable') {
                foreach ($seen in $state.DumpStack) {
                    if ([object]::ReferenceEquals($seen, $value)) { return [AllPhp.ByteValues.PhpBytes]::FromUtf8('*RECURSION*') }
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
                    $builder.AppendUtf8("Closure Object`n" + $pad + "(`n")
                    $builder.AppendUtf8($pad + '    [function] => ' + $fnDisp + "`n")
                    if ($hasFccStatic) {
                        $builder.AppendUtf8($pad + '    [static] => ')
                        $builder.Append((Format-PhpBytesPrintR $fccStaticArr ($indent + 8)))
                        $builder.AppendUtf8("`n")
                    }
                    if ($value.Mode -ceq 'method' -and $value.PSObject.Properties['BoundThis'] -and $null -ne $value.BoundThis) {
                        $builder.AppendUtf8($pad + '    [this] => ')
                        $builder.Append((Format-PhpBytesPrintR $value.BoundThis ($indent + 8)))
                        $builder.AppendUtf8("`n")
                    }
                    $paramList = if ($null -ne $fccDef) { @($fccDef.Params) } else { @() }
                    if ($paramList.Count -gt 0) {
                        $paramArr = New-PhpArray
                        foreach ($pp in $paramList) {
                            $isReq = ($null -eq $pp.Default -and -not ($pp.PSObject.Properties['Optional'] -and [bool]$pp.Optional) -and -not ($pp.PSObject.Properties['Variadic'] -and [bool]$pp.Variadic))
                            $pLabel = if ($isReq) { '<required>' } else { '<optional>' }
                            Set-PhpArrayItem $paramArr ('$' + [string]$pp.Name) (To-PhpBytes $pLabel) $false
                        }
                        $builder.AppendUtf8($pad + '    [parameter] => ')
                        $builder.Append((Format-PhpBytesPrintR $paramArr ($indent + 8)))
                        $builder.AppendUtf8("`n")
                    }
                    $builder.AppendUtf8($pad + ")`n")
                    return $builder.ToPhpBytes()
                } finally { $state.DumpStack.RemoveAt($state.DumpStack.Count - 1) }
            }
            if(Is-PhpObject $value) {
                foreach($seen in $state.DumpStack) {
                    if([object]::ReferenceEquals($seen,$value)){return [AllPhp.ByteValues.PhpBytes]::FromUtf8('*RECURSION*')}
                }
                [void]$state.DumpStack.Add($value)
                try {
                    $debugMagic=Find-OptionalPhpMethod $value.Class '__debugInfo'
                    if ($null -ne $debugMagic) {
                        $debugArr=Invoke-PhpMethod $value '__debugInfo' @()
                        if ($null -eq $debugArr) {
                            Write-PhpDiagnostic 8192 ('Returning null from ' + (Format-PhpClassDisplayName $value.Class) + '::__debugInfo() is deprecated, return an empty array instead')
                            $debugArr=New-PhpArray
                        } elseif (-not (Is-PhpArray $debugArr)) {
                            Throw-PhpRuntimeFatalError '__debuginfo() must return an array' 'ALL PHP: __debuginfo() must return an array'
                        }
                        $builder.AppendUtf8((Format-PhpClassDisplayName ([string]$value.Class))+" Object`n"+$pad+"(`n")
                        foreach($dKey in $debugArr.Items.Keys) {
                            $builder.AppendUtf8($pad+'    [')
                            if ($dKey.IsInteger) {
                                $builder.AppendUtf8($dKey.IntegerValue.ToString([Globalization.CultureInfo]::InvariantCulture))
                            } else {
                                $dBytes=$dKey.BytesValue.ToArray()
                                if ($dBytes.Length -ge 3 -and $dBytes[0] -eq 0) {
                                    $secondZero=[Array]::IndexOf($dBytes,[byte]0,1)
                                    if ($secondZero -gt 1) {
                                        $scopeText=Format-PhpClassDisplayName ([Text.Encoding]::UTF8.GetString($dBytes,1,$secondZero-1))
                                        $propNameText=[Text.Encoding]::UTF8.GetString($dBytes,$secondZero+1,$dBytes.Length-$secondZero-1)
                                        $plainSuffix=if($scopeText -ceq '*'){':protected'}else{':'+$scopeText+':private'}
                                        $builder.AppendUtf8($propNameText+$plainSuffix)
                                    } else { $builder.Append($dKey.BytesValue) }
                                } else { $builder.Append($dKey.BytesValue) }
                            }
                            $builder.AppendUtf8('] => ')
                            $builder.Append((Format-PhpBytesPrintR $debugArr.Items[$dKey] ($indent+8)))
                            $builder.AppendUtf8("`n")
                        }
                        $builder.AppendUtf8($pad+")`n");return $builder.ToPhpBytes()
                    }
                    $enum=($state.Classes.ContainsKey($value.Class)-and
                        $state.Classes[$value.Class].PSObject.Properties['Enum']-and$state.Classes[$value.Class].Enum)
                    $kind=if($enum){
                        $bt=$state.Classes[$value.Class].BackingType
                        if(-not[string]::IsNullOrEmpty([string]$bt)){' Enum:'+[string]$bt}else{' Enum'}
                    }else{' Object'}
                    $builder.AppendUtf8((Format-PhpClassDisplayName ([string]$value.Class))+$kind+"`n"+$pad+"(`n")
                    foreach($entry in (Get-PhpObjectDumpEntries $value)) {
                        if(-not$entry.Present){continue}
                        $builder.AppendUtf8($pad+'    ['+$entry.Name+$entry.PlainSuffix+'] => ')
                        $builder.Append((Format-PhpBytesPrintR $entry.Value ($indent+8)))
                        $builder.AppendUtf8("`n")
                    }
                    $builder.AppendUtf8($pad+")`n");return $builder.ToPhpBytes()
                } finally {$state.DumpStack.RemoveAt($state.DumpStack.Count-1)}
            }
            return (To-PhpBytes $value)
        }
        function Evaluate-PhpBuiltinArguments($expressions, [string]$name) {
            $referenceArgumentsRoot=$state.ReferenceTemporaryRoots.Count
            $prevBuiltinArgAlloc = [long]$state['ObjAllocCount']
            $hadTrackedBeforeArgs = ($state.TrackedObjects.Count -gt 0)
            try {
            $result=[Collections.Generic.List[object]]::new()
            # These are the currently implemented mutating array builtins. Their
            # first operand retains its existing lvalue storage. All by-value
            # array arguments must snapshot at evaluation time, before later
            # argument expressions can mutate the source array.
            $lowerName=(ConvertTo-PhpAsciiLower $name)
            $firstByReference=$lowerName -cin @('array_push','array_pop','array_shift','array_unshift','sort','rsort','asort','arsort','ksort','krsort','usort','uasort','uksort','shuffle','array_multisort','array_splice','next','prev','reset','end','array_walk','array_walk_recursive')
            $isMultisort=($lowerName -ceq 'array_multisort')
            $isSettype=($lowerName -ceq 'settype')
            $isPregMatch=($lowerName -cin @('preg_match','preg_match_all','mb_ereg','mb_eregi'))
            $isPregReplaceCount=($lowerName -cin @('preg_replace','preg_filter','preg_replace_callback'))
            $isPregReplaceCbArray=($lowerName -ceq 'preg_replace_callback_array')
            $isHeadersSent=($lowerName -ceq 'headers_sent')
            $isIsCallable=($lowerName -ceq 'is_callable')
            $isExec=($lowerName -ceq 'exec')
            $isParseStr=($lowerName -cin @('parse_str','mb_parse_str'))
            $isMbConvertVars=($lowerName -ceq 'mb_convert_variables')
            $isProcOpen=($lowerName -ceq 'proc_open')
            $isFsockopen=($lowerName -ceq 'fsockopen')
            $isStrReplace=($lowerName -cin @('str_replace','str_ireplace'))
            $isSimilarText=($lowerName -ceq 'similar_text')
            $isSscanf=($lowerName -ceq 'sscanf')
            $isGetimagesize=($lowerName -cin @('getimagesize','getimagesizefromstring'))
            $isExifThumbnail=($lowerName -ceq 'exif_thumbnail')
            $isXmlParseIntoStruct=($lowerName -ceq 'xml_parse_into_struct')
            $isMsgSend=($lowerName -ceq 'msg_send')
            $isMsgReceive=($lowerName -ceq 'msg_receive')
            $isSocketSelect=($lowerName -ceq 'socket_select')
            $isSocketGetName=($lowerName -cin @('socket_getsockname','socket_getpeername'))
            $isSocketRecv=($lowerName -ceq 'socket_recv')
            $isSocketRecvFrom=($lowerName -ceq 'socket_recvfrom')
            $isSocketCreatePair=($lowerName -ceq 'socket_create_pair')
            $isSocketRecvMsg=($lowerName -ceq 'socket_recvmsg')
            $isStreamSocketSrvCli=($lowerName -cin @('stream_socket_server','stream_socket_client'))
            $isEnchantQuickCheck=($lowerName -ceq 'enchant_dict_quick_check')
            $isSodiumStateRef=($lowerName -cin @('sodium_crypto_generichash_update','sodium_crypto_generichash_final','sodium_crypto_secretstream_xchacha20poly1305_push','sodium_crypto_secretstream_xchacha20poly1305_pull','sodium_crypto_secretstream_xchacha20poly1305_rekey'))
            $isSodiumStrRef=($lowerName -cin @('sodium_increment','sodium_memzero'))
            $isSodiumAddRef=($lowerName -ceq 'sodium_add')
            $isCurlMultiRef=($lowerName -cin @('curl_multi_exec','curl_multi_info_read'))
            $posIndex=0
            $sawNamed=$false
            for($i=0;$i-lt$expressions.Count;$i++) {
                $expression=$expressions[$i]
                if($expression.Kind-ceq'named_argument') {
                    $sawNamed=$true
                    if(($isSettype -and $expression.Name -ceq 'var') -or ($isPregMatch -and $expression.Name -ceq 'matches') -or ($isPregReplaceCount -and $expression.Name -ceq 'count') -or ($isPregReplaceCbArray -and $expression.Name -ceq 'count') -or ($isHeadersSent -and $expression.Name -in @('filename','line')) -or ($isIsCallable -and $expression.Name -ceq 'callable_name') -or ($isExec -and $expression.Name -in @('output','result_code')) -or ($isParseStr -and $expression.Name -ceq 'result') -or ($isProcOpen -and $expression.Name -ceq 'pipes') -or ($isFsockopen -and $expression.Name -in @('error_code','error_message')) -or ($isStrReplace -and $expression.Name -ceq 'count') -or ($isSimilarText -and $expression.Name -ceq 'percent') -or ($isGetimagesize -and $expression.Name -ceq 'image_info') -or ($isExifThumbnail -and $expression.Name -in @('width','height','image_type')) -or ($isXmlParseIntoStruct -and $expression.Name -in @('values','index')) -or ($isMsgSend -and $expression.Name -ceq 'error_code') -or ($isMsgReceive -and $expression.Name -in @('received_message_type','message','error_code')) -or ($isSocketSelect -and $expression.Name -in @('read','write','except')) -or ($isSocketGetName -and $expression.Name -in @('address','port')) -or ($isSocketRecv -and $expression.Name -ceq 'data') -or ($isSocketRecvFrom -and $expression.Name -in @('data','address','port')) -or ($isSocketCreatePair -and $expression.Name -ceq 'pair') -or ($isSocketRecvMsg -and $expression.Name -ceq 'message') -or ($isStreamSocketSrvCli -and $expression.Name -in @('error_code','error_message')) -or ($isEnchantQuickCheck -and $expression.Name -ceq 'suggestions') -or ($isSodiumStateRef -and $expression.Name -ceq 'state') -or ($isSodiumStrRef -and $expression.Name -ceq 'string') -or ($isSodiumAddRef -and $expression.Name -ceq 'string1') -or ($isCurlMultiRef -and $expression.Name -in @('still_running','queued_messages'))) {
                        $exprInner=$expression.Expr
                        if($exprInner.Kind -notin @('variable','dynamic_variable','index','property','static_property') -or ($exprInner.Kind -ceq 'variable' -and $exprInner.Name -ceq 'GLOBALS')) {
                            Throw-PhpError 'Error' ($lowerName + '(): Argument ($' + $expression.Name + ') could not be passed by reference') ('ALL PHP: ' + $lowerName + '() argument must be passed by reference')
                        }
                        $cell=Get-PhpLValueCell $exprInner
                        [void]$result.Add([pscustomobject]@{
                            PhpType='named_argument';Name=$expression.Name;Value=$cell
                        })
                        Add-PhpReferenceArgumentRoot $cell
                        continue
                    }
                    $value=Invoke-PhpExpr $expression.Expr
                    [void]$result.Add([pscustomobject]@{
                        PhpType='named_argument';Name=$expression.Name;Value=(Copy-PhpValue $value)
                    })
                    Add-PhpReferenceArgumentRoot $value
                } elseif ($expression.Kind -ceq 'spread_argument') {
                    $spreadVal=Invoke-PhpExpr $expression.Expr
                    foreach($item in (Expand-PhpSpreadValue $spreadVal 'argument')) {
                        if ($item.IsInteger) {
                            if ($sawNamed) {
                                Throw-PhpError 'Error' 'Cannot use positional argument after named argument during unpacking' 'ALL PHP: Positional argument after named argument'
                            }
                            $val = if ($firstByReference -and $posIndex -eq 0 -and $null -ne $item.RawRefCell) { $item.RawRefCell }
                                   elseif ($firstByReference -and $posIndex -eq 0) { $item.Value }
                                   else { Copy-PhpValue $item.Value }
                            [void]$result.Add($val)
                            Add-PhpReferenceArgumentRoot $val
                            $posIndex++
                        } else {
                            $sawNamed=$true
                            $val=Copy-PhpValue $item.Value
                            [void]$result.Add([pscustomobject]@{
                                PhpType='named_argument';Name=$item.Key;Value=$val
                            })
                            Add-PhpReferenceArgumentRoot $val
                        }
                    }
                } else {
                    if ($sawNamed) {
                        Throw-PhpError 'Error' 'Cannot use positional argument after named argument' 'ALL PHP: Positional argument after named argument'
                    }
                    if(($isSettype -and $posIndex -eq 0) -or ($isPregMatch -and $posIndex -eq 2) -or ($isPregReplaceCount -and $posIndex -eq 4) -or ($isPregReplaceCbArray -and $posIndex -eq 3) -or ($isHeadersSent -and ($posIndex -eq 0 -or $posIndex -eq 1)) -or ($isIsCallable -and $posIndex -eq 2) -or ($isExec -and ($posIndex -eq 1 -or $posIndex -eq 2)) -or ($isParseStr -and $posIndex -eq 1) -or ($isMbConvertVars -and $posIndex -ge 2) -or ($isProcOpen -and $posIndex -eq 2) -or ($isFsockopen -and ($posIndex -eq 2 -or $posIndex -eq 3)) -or ($isStrReplace -and $posIndex -eq 3) -or ($isSimilarText -and $posIndex -eq 2) -or ($isSscanf -and $posIndex -ge 2) -or ($isGetimagesize -and $posIndex -eq 1) -or ($isExifThumbnail -and $posIndex -in @(1,2,3)) -or ($isXmlParseIntoStruct -and ($posIndex -eq 2 -or $posIndex -eq 3)) -or ($isMsgSend -and $posIndex -eq 5) -or ($isMsgReceive -and $posIndex -in @(2,4,7)) -or ($isSocketSelect -and $posIndex -in @(0,1,2)) -or ($isSocketGetName -and $posIndex -in @(1,2)) -or ($isSocketRecv -and $posIndex -eq 1) -or ($isSocketRecvFrom -and $posIndex -in @(1,4,5)) -or ($isSocketCreatePair -and $posIndex -eq 3) -or ($isSocketRecvMsg -and $posIndex -eq 1) -or ($isStreamSocketSrvCli -and $posIndex -in @(1,2)) -or ($isEnchantQuickCheck -and $posIndex -eq 2) -or (($isSodiumStateRef -or $isSodiumStrRef -or $isSodiumAddRef) -and $posIndex -eq 0) -or ($isCurlMultiRef -and $posIndex -eq 1)) {
                        if($expression.Kind -notin @('variable','dynamic_variable','index','property','static_property') -or ($expression.Kind -ceq 'variable' -and $expression.Name -ceq 'GLOBALS')) {
                            $refParamLabel = if (($isStrReplace -and $posIndex -eq 3) -or ($isPregReplaceCount -and $posIndex -eq 4) -or ($isPregReplaceCbArray -and $posIndex -eq 3)) { ' ($count)' } elseif ($isPregMatch -and $posIndex -eq 2) { ' ($matches)' } elseif ($isSimilarText -and $posIndex -eq 2) { ' ($percent)' } else { '' }
                            Throw-PhpError 'Error' ($lowerName + '(): Argument #' + ($posIndex + 1) + $refParamLabel + ' could not be passed by reference') ('ALL PHP: ' + $lowerName + '() reference argument must be passed by reference')
                        }
                        $cell=Get-PhpLValueCell $expression
                        [void]$result.Add($cell)
                        Add-PhpReferenceArgumentRoot $cell
                        $posIndex++
                        continue
                    }
                    $argLine = if ($expression.PSObject.Properties['Line'] -and $null -ne $expression.Line) { [long]$expression.Line } else { [long]$state.Line }
                    $savedEvalLine = $state.Line
                    try {
                        if ($firstByReference -and $posIndex -eq 0 -and ($isCli -or $PhpDiagnostics) -and
                            $expression.Kind -notin @('variable','dynamic_variable','index','property','static_property')) {
                            if ($expression.Kind -in @('call','method','static_method','invoke')) {
                                $state.Line = $argLine
                                $refCell = Invoke-PhpReferenceCall $expression $null 'Only variables should be passed by reference'
                                $value = $refCell.Value
                            } else {
                                $value = Invoke-PhpExpr $expression
                                $state.Line = $argLine
                                Write-PhpDiagnostic 8 'Only variables should be passed by reference'
                            }
                        } else {
                            $value=Invoke-PhpExpr $expression
                        }
                    } finally {
                        $state.Line = $savedEvalLine
                    }
                    if (-not (($firstByReference -and $posIndex -eq 0) -or ($isMultisort -and (Is-PhpArray $value)))) {
                        $value=Copy-PhpValue $value
                    }
                    [void]$result.Add($value)
                    Add-PhpReferenceArgumentRoot $value
                    $posIndex++
                }
            }
            if ($state.TrackedObjects.Count -gt 0 -and ([bool]$state['HasDestructibleTracked'] -or $state.TrackedObjects.Count -le 64) -and
                ($hadTrackedBeforeArgs -or [long]$state['ObjAllocCount'] -ne $prevBuiltinArgAlloc)) {
                [void](Reclaim-PhpUnreachableObjects $null $null $false $true)
            }
            return ,($result.ToArray())
            } finally {
                Remove-PhpReferenceTemporaryRoots $referenceArgumentsRoot
            }
        }


