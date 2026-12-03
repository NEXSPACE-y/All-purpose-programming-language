        if ($Code.IndexOf('<?all', [StringComparison]::OrdinalIgnoreCase) -ge 0) {
            $Code = [regex]::Replace($Code, '\?>\s*<\?all(?:\s|\b)([\s\S]*?)\?>\s*<\?php(?:\s|\b)', {
                param($m)
                $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($m.Groups[1].Value))
                return "; __all_inline_exec('$b64'); "
            }, [Text.RegularExpressions.RegexOptions]::IgnoreCase)
            $Code = [regex]::Replace($Code, '<\?all(?:\s|\b)([\s\S]*?)\?>', {
                param($m)
                $b64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($m.Groups[1].Value))
                return "__all_inline_exec('$b64');"
            }, [Text.RegularExpressions.RegexOptions]::IgnoreCase)
        }
        # ALL's own PHP subset interpreter. No PHP executable, eval, or Invoke-Expression.
        if ($isCli -and ($CliContext.Keys -contains 'SourceMode') -and
            $CliContext['SourceMode'] -in @('body','file','stdin')) {
            # CLI -r starts in PHP code mode. Preserve the actual input body,
            # including leading lines; do not add a synthetic opening tag.
            # Empty file/stdin input is a legitimate zero-statement program.
            $source = $Code
        } else {
            $source = $Code.Trim()
            if ($source -notmatch '^<\?php(?:\s|$)') {
                throw 'ALL PHP: A <?php opening tag is required'
            }
            $source = [regex]::Replace($source, '^<\?php\b', '')
            $source = $source.TrimEnd()
            if ($source.EndsWith('?>')) {
                $source = $source.Substring(0, $source.Length - 2)
            }
        }

        # Private host metadata: never a PHP value or native zval.
        function New-PhpSourceUnit([bool]$strict, [string]$path) {
            $fields=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
            $fields.Add('StrictTypes',$strict);$fields.Add('SourcePath',$path)
            return [Collections.ObjectModel.ReadOnlyDictionary[string,object]]::new($fields)
        }
        function Get-PhpDefinitionUnit($definition) {
            if($definition.PSObject.Properties['StrictSourceUnit']){return $definition.StrictSourceUnit}
            foreach($part in @('Body','Expr')) {
                if($definition.PSObject.Properties[$part] -and $null-ne$definition.$part -and
                   $definition.$part.PSObject.Properties['StrictSourceUnit']){return $definition.$part.StrictSourceUnit}
            }
            # Builtin prelude definitions are synthesized outside the PHP AST.
            return $state.InternalSourceUnit
        }
        function New-PhpCallPolicy([bool]$strict, [string]$kind='Direct', [bool]$internalFrame=$false) {
            $unit=$state.ActiveSourceUnit
            if($null-eq$unit){$unit=$state.InternalSourceUnit}
            return [pscustomobject]@{ArgumentStrict=$strict;Kind=$kind;CallerPath=$unit.SourcePath;CallerLine=[long]$state.Line;InternalFrame=$internalFrame}
        }
        function Get-PhpDirectCallPolicy {
            $unit=$state.ActiveSourceUnit
            if($null-eq$unit){$unit=$state.InternalSourceUnit}
            return (New-PhpCallPolicy ([bool]$unit.StrictTypes) 'Direct' $false)
        }
        function Get-PhpBuiltinCallPolicy {
            if($null-ne$state.BuiltinCallPolicy){return $state.BuiltinCallPolicy}
            return (Get-PhpDirectCallPolicy)
        }
        function New-PhpInternalCallPolicy([bool]$internalFrame=$true) {
            return (New-PhpCallPolicy $false 'InternalCallback' $internalFrame)
        }
        function Test-PhpFatalBacktraceEnabled {
            if ($null -eq $state -or -not $state.ContainsKey('Ini')) { return $false }
            if (-not $state.Ini.ContainsKey('fatal_error_backtraces')) { return $false }
            $fbRaw = ([string]$state.Ini['fatal_error_backtraces']).Trim().ToLowerInvariant()
            return ($fbRaw -in @('1','on','true','yes'))
        }
        function Throw-PhpStrictCompileError([string]$message,[long]$line,[string]$legacyMessage='',[bool]$noFatalBacktrace=$false,[bool]$catchableCompileError=$false) {
            $capTrace = if (-not $noFatalBacktrace -and (Test-PhpFatalBacktraceEnabled)) { Format-PhpStackTrace } else { '' }
            $errSrc = if ($line -le 0) { 'Unknown' } else { $state.ScriptName }
            $state.SourceCompileDiagnostic=[pscustomobject]@{Type='CompileError';Reason='strict_types';Message=$message;SourcePath=$errSrc;Line=$line;StackTrace=$capTrace;NoFatalBacktrace=$noFatalBacktrace;CatchableCompileError=$catchableCompileError}
            if($isCli) {
                $CliContext['CompileError']=[pscustomobject]@{Type='CompileError';Reason='strict_types';Message=$message;SourcePath=$errSrc;Line=$line;StackTrace=$capTrace;NoFatalBacktrace=$noFatalBacktrace;CatchableCompileError=$catchableCompileError}
            }
            if(-not$isCli -and -not$PhpDiagnostics -and -not[string]::IsNullOrEmpty($legacyMessage) -and -not$state.LoadedUnitBody) {
                throw $legacyMessage
            }
            throw ('ALL PHP: '+$message)
        }
        function Get-PhpDirectivePrefix($tokens) {
            $positions=[Collections.Generic.HashSet[int]]::new();$i=0
            while($i-lt$tokens.Count) {
                if($tokens[$i]-ceq';'){$i++;continue}
                if(-not(Test-PhpNameEqual $tokens[$i] 'declare')-or$i+1-ge$tokens.Count-or$tokens[$i+1]-cne'('){break}
                [void]$positions.Add($i);$i+=2;$depth=1
                while($i-lt$tokens.Count-and$depth-gt0) {
                    if($tokens[$i]-ceq'('){$depth++}elseif($tokens[$i]-ceq')'){$depth--}
                    $i++
                }
                if($depth-ne0-or$i-ge$tokens.Count-or$tokens[$i]-cne';'){break}
                $i++
            }
            return [pscustomobject]@{Positions=$positions;Length=$i;Tokens=$tokens}
        }
        function Test-PhpDirectiveStringLiteral([string]$text) {
            if($state.DocStrings.ContainsKey($text)) {
                $doc=$state.DocStrings[$text]
                if($doc.Nowdoc){return $true}
                $text=[string]$doc.Body
            }
            for($i=0;$i-lt$text.Length;$i++) {
                if($text[$i]-ceq[char]92){$i++;continue}
                if($text[$i]-ceq[char]36-and$i+1-lt$text.Length) {
                    $next=[int]$text[$i+1]
                    if($text[$i+1]-ceq'{'-or$text[$i+1]-ceq'_'-or($next-ge65-and$next-le90)-or($next-ge97-and$next-le122)-or$next-ge128){return $false}
                }
            }
            return $true
        }
        function Read-PhpDeclareStatement {
            $start=[int]$state.Pos;$line=[long]$state.TokenLines[$start]
            [void](Next-Token);Expect-Token '(';$entries=[Collections.Generic.List[object]]::new()
            while($true) {
                $name=Next-Token
                if($name-cnotmatch'^[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*$'){throw 'ALL PHP: Expected declare directive name'}
                Expect-Token '=';$expression=Read-Expr 1
                [void]$entries.Add([pscustomobject]@{Name=$name;Expression=$expression})
                if((Peek-Token)-cne','){break};[void](Next-Token)
            }
            Expect-Token ')';$blockMode=$false;$bodies=[Collections.Generic.List[object]]::new()
            if((Peek-Token)-ceq';'){[void](Next-Token)}
            elseif((Peek-Token)-ceq'{'){$blockMode=$true;[void]$bodies.Add((Read-Statement))}
            elseif((Peek-Token)-ceq':') {
                $blockMode=$true;[void](Next-Token)
                while(-not(Test-PhpNameEqual (Peek-Token) 'enddeclare')) {
                    if((Peek-Token)-ceq'(EOF)'){throw 'ALL PHP: Missing enddeclare'}
                    [void]$bodies.Add((Read-Statement))
                }
                [void](Next-Token);Expect-Token ';'
            } else {Expect-Token ';'}
            $inAssertDecl = ($state.ContainsKey('InAssertArgDepth') -and [int]$state.InAssertArgDepth -gt 0)
            return [pscustomobject]@{Kind='strict_declare';Line=$line;DeclarePosition=$start;Entries=$entries.ToArray();BlockMode=$blockMode;Body=$bodies.ToArray();InAssertArg=$inAssertDecl}
        }
        function Test-PhpDeclareNode($node) {
            $line=[long]$node.Line
            foreach($entry in $node.Entries) {
                $expression=$entry.Expression
                $isEncoding = Test-PhpNameEqual $entry.Name 'encoding'
                $literal=($expression.Kind-ceq'literal'-and$null-ne$expression.Value-and$expression.Value-isnot[bool])
                if($expression.Kind-ceq'double_string'){$literal=Test-PhpDirectiveStringLiteral $expression.Raw}
                if(-not$literal){
                    if ($isEncoding) { Throw-PhpStrictCompileError 'Encoding must be a literal' $line '' $false $true }
                    Throw-PhpStrictCompileError ('declare('+$entry.Name+') value must be a literal') $line
                }
                if(Test-PhpNameEqual $entry.Name 'strict_types') {
                    if(-not$state.StrictDirectivePrefix.Positions.Contains([int]$node.DeclarePosition)){Throw-PhpStrictCompileError 'strict_types declaration must be the very first statement in the script' $line}
                    if($node.BlockMode){Throw-PhpStrictCompileError 'strict_types declaration must not use block mode' $line}
                    if($expression.Kind-cne'literal'-or$expression.Value-isnot[long]-or($expression.Value-ne0-and$expression.Value-ne1)){Throw-PhpStrictCompileError 'strict_types declaration must have 0 or 1 as its value' $line}
                    if($expression.Value-eq1){$state.CompiledStrictTypes=$true}
                } elseif (Test-PhpNameEqual $entry.Name 'ticks') {
                    # Accepted compile-time directive (ticks).
                } elseif ($isEncoding) {
                    $mbRaw = if ($state.Ini.ContainsKey('zend.multibyte')) { ([string]$state.Ini['zend.multibyte']).Trim().ToLowerInvariant() } else { '0' }
                    $mbOn = ($mbRaw -notin @('0','false','off','no',''))
                    if (-not $mbOn) {
                        [void]$state.LiteralWarnings.Add([pscustomobject]@{ Level=[long]2; Message='declare(encoding=...) ignored because Zend multibyte feature is turned off by settings'; Line=$line })
                    }
                    if (-not $node.BlockMode -and -not $state.StrictDirectivePrefix.Positions.Contains([int]$node.DeclarePosition)) {
                        Throw-PhpStrictCompileError 'Encoding declaration pragma must be the very first statement in the script' $line
                    }
                    if ($mbOn) {
                        $encText = if ($expression.Kind -ceq 'double_string') {
                            $isEncBody = ($expression.PSObject.Properties['IsBody'] -and [bool]$expression.IsBody)
                            $isEncHere = ($expression.PSObject.Properties['Heredoc'] -and [bool]$expression.Heredoc)
                            Get-PhpHostText (Expand-PhpDoubleString $expression.Raw $isEncBody $isEncHere $false $line)
                        } elseif (Is-PhpBytes $expression.Value) {
                            Get-PhpHostText $expression.Value
                        } elseif ($expression.Value -is [string]) {
                            [string]$expression.Value
                        } elseif ($expression.Value -is [long]) {
                            $expression.Value.ToString([Globalization.CultureInfo]::InvariantCulture)
                        } elseif ($expression.Value -is [double]) {
                            Format-PhpFloat $expression.Value 0
                        } else {
                            [string]$expression.Value
                        }
                        $knownEncs = @('UTF-8','UTF-16','UTF-16BE','UTF-16LE','UTF-32','UTF-32BE','UTF-32LE','ASCII','US-ASCII',
                            'ISO-8859-1','ISO-8859-2','ISO-8859-3','ISO-8859-4','ISO-8859-5','ISO-8859-6','ISO-8859-7','ISO-8859-8',
                            'ISO-8859-9','ISO-8859-10','ISO-8859-11','ISO-8859-13','ISO-8859-14','ISO-8859-15','ISO-8859-16',
                            'SJIS','SJIS-win','Shift_JIS','EUC-JP','EUCJP-win','JIS','ISO-2022-JP','CP932',
                            'Windows-1251','Windows-1252','CP1251','CP1252','UCS-2','UCS-2BE','UCS-2LE','UCS-4','UCS-4BE','UCS-4LE',
                            '7bit','8bit','BASE64','KOI8-R','KOI8-U','GB18030','EUC-CN','CP936','BIG-5','CP950','EUC-KR','CP949')
                        $encSupported = $false
                        foreach ($ke in $knownEncs) {
                            if ([string]::Equals($encText, $ke, [System.StringComparison]::OrdinalIgnoreCase)) { $encSupported = $true; break }
                        }
                        if (-not $encSupported) {
                            [void]$state.LiteralWarnings.Add([pscustomobject]@{ Level=[long]2; Message=('Unsupported encoding [' + $encText + ']'); Line=$line })
                        }
                    }
                } else {
                    if (-not ($node.PSObject.Properties['InAssertArg'] -and [bool]$node.InAssertArg)) {
                        Write-PhpDiagnostic 2 ("Unsupported declare '" + $entry.Name + "'")
                    }
                }
            }
        }
        function Get-PhpSyntaxNodes($roots) {
            $pending=[Collections.Generic.Stack[object]]::new();$seen=[Collections.Generic.Dictionary[int,object]]::new();$nodes=[Collections.Generic.List[object]]::new()
            for($i=$roots.Count-1;$i-ge0;$i--){$pending.Push($roots[$i])}
            while($pending.Count) {
                $node=$pending.Pop()
                if($null-eq$node-or$node-is[string]-or$node-is[ValueType]-or$node-is[AllPhp.ByteValues.PhpBytes]){continue}
                if($node-is[System.Collections.IList]){for($i=$node.Count-1;$i-ge0;$i--){$pending.Push($node[$i])};continue}
                if($node-isnot[pscustomobject]){continue}
                if($node.PSObject.Properties['Kind']-and$node.Kind-ceq'literal'){continue}
                # Identity hash buckets retain collision checks without a
                # quadratic scan of every previously visited syntax node.
                $identity=[Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($node)
                $already=$false
                if($seen.ContainsKey($identity)){foreach($previous in $seen[$identity]){if([object]::ReferenceEquals($previous,$node)){$already=$true;break}}}
                else{$seen.Add($identity,[Collections.Generic.List[object]]::new())}
                if($already){continue};[void]$seen[$identity].Add($node)
                [void]$nodes.Add($node)
                $properties=@($node.PSObject.Properties)
                for($i=$properties.Count-1;$i-ge0;$i--){
                    $propItem = $properties[$i]
                    if($propItem.Name-ceq'StrictSourceUnit'){continue}
                    if($propItem.Name-ceq'Params' -and $null -ne $propItem.Value){
                        foreach($prNode in @($propItem.Value)){
                            if($null -ne $prNode -and (-not[string]::IsNullOrEmpty([string]$prNode.TypeName) -or $null -ne $prNode.Default -or [bool]$prNode.Promoted -or ($prNode.PSObject.Properties['GetHook'] -and $null -ne $prNode.GetHook) -or ($prNode.PSObject.Properties['SetHook'] -and $null -ne $prNode.SetHook) -or ($prNode.PSObject.Properties['Attributes'] -and @($prNode.Attributes).Count -gt 0))){
                                $pending.Push($prNode)
                            }
                        }
                        continue
                    }
                    $pending.Push($propItem.Value)
                }
            }
            return ,($nodes.ToArray())
        }
        # Private compiler metadata; source text and PHP values are unchanged.
        function Test-PhpParameterTypeAllowsNull([string]$typeName) {
            if([string]::IsNullOrEmpty($typeName)-or$typeName.StartsWith('?')){return $true}
            foreach($atom in $typeName.Split([char]'|')) {
                $lower=ConvertTo-PhpAsciiLower $atom
                if($lower-ceq'null'-or$lower-ceq'mixed'){return $true}
            }
            return $false
        }
        function Set-PhpCompilerMetadata($node,[string]$name,$value) {
            $node|Add-Member -NotePropertyName $name -NotePropertyValue $value -Force
        }
        function Get-PhpDefaultCallableName($definition) {
            if($definition.PSObject.Properties['Kind']-and$definition.Kind-ceq'closure') {
                return ('{closure:'+$state.ScriptName+':'+$definition.DefinitionLine+'}')
            }
            return (Get-PhpTypedDisplayName $definition)
        }
        function Register-PhpParameterTypeCompileEvent([string]$text,[long]$line,[long]$position) {
            $evtClass = if ($state.ContainsKey('ParseClassName')) { [string]$state.ParseClassName } else { '' }
            $evtParent = if ($state.ContainsKey('ParseClassParent')) { [string]$state['ParseClassParent'] } else { '' }
            $evtIsTrait = ($state.ContainsKey('ParseClassIsTrait') -and [bool]$state['ParseClassIsTrait'])
            $evtIsInterface = ($state.ContainsKey('ParseClassIsInterface') -and [bool]$state['ParseClassIsInterface'])
            [void]$state.ParameterTypeCompileEvents.Add([pscustomobject]@{
                Text=$text; Line=$line; Position=$position
                ClassName=$evtClass; ClassParent=$evtParent; IsTrait=$evtIsTrait; IsInterface=$evtIsInterface
            })
        }
        function Prepare-PhpEffectiveParameterTypes($definition) {
            $lastRequired=-1
            for($i=0;$i-lt$definition.Params.Count;$i++) {
                $parameter=$definition.Params[$i]
                if(-not$parameter.Variadic-and$null-eq$parameter.Default){$lastRequired=$i}
            }
            for($i=0;$i-lt$definition.Params.Count;$i++) {
                $parameter=$definition.Params[$i];$sourceType=[string]$parameter.TypeName;$sourceDefault=$parameter.Default
                if($sourceType.Length-eq0 -and $null-eq$sourceDefault -and -not[bool]$parameter.Promoted){continue}
                Set-PhpCompilerMetadata $parameter 'SourceTypeName' $sourceType
                Set-PhpCompilerMetadata $parameter 'SourceDefault' $sourceDefault
                $implicit=$false
                if($null-ne$sourceDefault-and$sourceDefault.Kind-ceq'literal'-and$null-eq$sourceDefault.Value-and
                   -not[bool]$parameter.Promoted-and-not(Test-PhpParameterTypeAllowsNull $sourceType)) {
                    $implicit=$true
                    if($sourceType.Contains('|')-or$sourceType.Contains('&')){$parameter.TypeName=$sourceType+'|null'}
                    else{$parameter.TypeName='?'+$sourceType}
                }
                Set-PhpCompilerMetadata $parameter 'EffectiveTypeName' ([string]$parameter.TypeName)
                Set-PhpCompilerMetadata $parameter 'ImplicitNullableDefault' $implicit
                # Zend keeps effective nullable type while converting a default
                # before a later required parameter to a required receive.
                $optBeforeReq = (-not [bool]$parameter.Variadic -and $null -ne $sourceDefault -and $i -lt $lastRequired)
                Set-PhpCompilerMetadata $parameter 'OptionalBeforeRequired' $optBeforeReq
                Set-PhpCompilerMetadata $parameter 'RequiredAfterName' $(if ($optBeforeReq -and $lastRequired -ge 0) { [string]$definition.Params[$lastRequired].Name } else { '' })
                $requiredDefault=($implicit-and$i-lt$lastRequired)
                Set-PhpCompilerMetadata $parameter 'DefaultIgnoredBeforeRequired' ($requiredDefault -or $optBeforeReq)
                if($requiredDefault){$parameter.Default=$null}
            }
        }
        function Add-PhpOrderedCompileEvent($events,[long]$position,[int]$priority,[string]$kind,$value,$owner=$null) {
            [void]$events.Add([pscustomobject]@{Position=$position;Priority=$priority;Sequence=$events.Count;Kind=$kind;Value=$value;Owner=$owner})
        }
        function Write-PhpParameterCompileDeprecation($definition,$parameter) {
            $message=(Get-PhpDefaultCallableName $definition)+'(): Implicitly marking parameter $'+$parameter.Name+
                ' as nullable is deprecated, the explicit nullable type must be used instead'
            $savedLine=$state.Line
            try{$state.Line=[long]$parameter.DefinitionLine;Write-PhpDiagnostic 8192 $message}
            finally{$state.Line=$savedLine}
        }
        function Test-PhpOrderedParameterDefault($definition,$parameter) {
            $sourceType=ConvertTo-PhpAsciiLower ([string]$parameter.SourceTypeName)
            if($sourceType-ceq'void'-or$sourceType-ceq'never') {
                Throw-PhpStrictCompileError ($sourceType+' cannot be used as a parameter type') ([long]$parameter.DefinitionLine)
            }
            $suppressAssertDeadWarn = ($definition.PSObject.Properties['InAssertArg'] -and [bool]$definition.InAssertArg)
            if(-not $suppressAssertDeadWarn -and -not [bool]$parameter.ImplicitNullableDefault -and $parameter.PSObject.Properties['OptionalBeforeRequired'] -and [bool]$parameter.OptionalBeforeRequired) {
                $reqAfterMsg = (Get-PhpDefaultCallableName $definition) + '(): Optional parameter $' + $parameter.Name + ' declared before required parameter $' + [string]$parameter.RequiredAfterName + ' is implicitly treated as a required parameter'
                $savedOptLine = $state.Line
                try { $state.Line = [long]$parameter.DefinitionLine; Write-PhpDiagnostic 8192 $reqAfterMsg }
                finally { $state.Line = $savedOptLine }
            }
            if(-not $suppressAssertDeadWarn -and $parameter.ImplicitNullableDefault){Write-PhpParameterCompileDeprecation $definition $parameter}
            if($null-eq$parameter.SourceDefault){return}
            $category=Get-PhpStaticDefaultCategory $parameter.SourceDefault
            # Effective nullable type is shared with call checks/signature
            # consumers. Promoted defaults never receive implicit nullability.
            if(-not(Test-PhpStaticCategoryFits $category ([string]$parameter.TypeName) $false)) {
                $shown=if($category-in@('true','false')){'bool'}else{$category}
                Throw-PhpStrictCompileError ('Cannot use '+$shown+' as default value for parameter $'+$parameter.Name+' of type '+(Get-PhpDeclaredTypeDisplay $parameter.TypeName)) ([long]$parameter.DefinitionLine)
            }
        }
        function Test-PhpOrderedPropertyDefault($property) {
            if($null-eq$property.Default){return}
            $category=Get-PhpStaticDefaultCategory $property.Default
            if(-not(Test-PhpStaticCategoryFits $category ([string]$property.TypeName) $false)) {
                $dispType=Get-PhpDeclaredTypeDisplay $property.TypeName
                if($category-ceq'null') {
                    if ($dispType.Contains('&') -and -not $dispType.Contains('|') -and -not $dispType.Contains('(')) {
                        Throw-PhpStrictCompileError ('Cannot use null as default value for property ' + (Format-PhpClassDisplayName $property.Owner) + '::$' + $property.Name + ' of type ' + $dispType) ([long]$property.DefinitionLine) ('ALL PHP: Type mismatch at property '+$property.Name+' (expected '+$property.TypeName+')')
                    }
                    $nullableSuggestion=if($dispType.Contains('|')-or$dispType.Contains('&')){$dispType+'|null'}else{'?'+$dispType}
                    Throw-PhpStrictCompileError ('Default value for property of type '+$dispType+' may not be null. Use the nullable type '+$nullableSuggestion+' to allow null default value') ([long]$property.DefinitionLine) ('ALL PHP: Type mismatch at property '+$property.Name+' (expected '+$property.TypeName+')')
                }
                $shown=if($category-in@('true','false')){'bool'}else{$category}
                Throw-PhpStrictCompileError ('Cannot use '+$shown+' as default value for property '+$property.Owner+'::$'+$property.Name+' of type '+$dispType) ([long]$property.DefinitionLine) ('ALL PHP: Type mismatch at property '+$property.Name+' (expected '+$property.TypeName+')')
            }
        }
        function Test-PhpOrderedDeclaredReturn($definition,$returned) {
            $returnType=ConvertTo-PhpAsciiLower ([string]$definition.ReturnType)
            $kind=if($definition.PSObject.Properties['Owner']-and-not[string]::IsNullOrEmpty([string]$definition.Owner)){'method'}else{'function'}
            if($returnType-ceq'never'){Throw-PhpStrictCompileError ('A never-returning '+$kind+' must not return') ([long]$returned.Line)}
            if($returnType-ceq'void'-and$null-ne$returned.Expr) {
                $message='A void '+$kind+' must not return a value'
                if($returned.Expr.Kind-ceq'literal'-and$null-eq$returned.Expr.Value){$message+=' (did you mean "return;" instead of "return null;"?)'}
                Throw-PhpStrictCompileError $message ([long]$returned.Line) 'ALL PHP: void function cannot return a value'
            }
            if($returnType-cne'void'-and$null-eq$returned.Expr -and -not ($definition.PSObject.Properties['IsGenerator'] -and [bool]$definition.IsGenerator)) {
                $message='A '+$kind+' with return type must return a value'
                if($returnType.StartsWith('?')-or$returnType.Split([char]'|')-contains'null'-or$returnType-ceq'mixed'){$message+=' (did you mean "return null;" instead of "return;"?)'}
                Throw-PhpStrictCompileError $message ([long]$returned.Line)
            }
        }
        function Assert-PhpStaticScopeUnique($root, [Collections.Generic.HashSet[string]]$seen = $null, [bool]$insideFunction = $false) {
            if ($null -eq $seen) { $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal) }
            $pending = [Collections.Generic.Stack[object]]::new()
            $visited = [Collections.Generic.Dictionary[int,object]]::new()
            if ($null -ne $root) { $pending.Push($root) }
            while ($pending.Count -gt 0) {
                $item = $pending.Pop()
                if ($null -eq $item -or $item -is [string] -or $item -is [ValueType] -or $item -is [AllPhp.ByteValues.PhpBytes]) { continue }
                if ($item -is [System.Collections.IList]) {
                    for ($i = $item.Count - 1; $i -ge 0; $i--) { $pending.Push($item[$i]) }
                    continue
                }
                if ($item -isnot [pscustomobject]) { continue }
                if ($item.PSObject.Properties['Kind'] -and $item.Kind -ceq 'literal') { continue }
                $identity = [Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($item)
                $already = $false
                if ($visited.ContainsKey($identity)) {
                    foreach ($prev in $visited[$identity]) {
                        if ([object]::ReferenceEquals($prev, $item)) { $already = $true; break }
                    }
                } else {
                    $visited.Add($identity, [Collections.Generic.List[object]]::new())
                }
                if ($already) { continue }
                [void]$visited[$identity].Add($item)
                if (-not $insideFunction -and $item.PSObject.Properties['Kind'] -and $item.Kind -in @('yield','yield_from')) {
                    $yLine = if ($item.PSObject.Properties['Line'] -and $null -ne $item.Line) { [long]$item.Line } else { [long]1 }
                    Throw-PhpStrictCompileError 'The "yield" expression can only be used inside a function' $yLine 'ALL PHP: yield used outside generator'
                }
                if ($item.PSObject.Properties['Kind'] -and $item.Kind -ceq 'staticdecl') {
                    foreach ($decl in $item.Decls) {
                        if (-not $seen.Add([string]$decl.Name)) {
                            $declLine = if ($decl.PSObject.Properties['Line'] -and $null -ne $decl.Line) { [long]$decl.Line } elseif ($item.PSObject.Properties['Line'] -and $null -ne $item.Line) { [long]$item.Line } else { [long]1 }
                            Throw-PhpStrictCompileError ('Duplicate declaration of static variable $' + $decl.Name) $declLine
                        }
                    }
                    continue
                }
                if ($item.PSObject.Properties['Params']) {
                    $bodySeen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
                    if ($item.PSObject.Properties['Captures'] -and $null -ne $item.Captures) {
                        foreach ($cap in @($item.Captures)) {
                            [void]$bodySeen.Add([string]$cap.Name)
                        }
                    }
                    if ($item.PSObject.Properties['Body'] -and $null -ne $item.Body) {
                        Assert-PhpStaticScopeUnique $item.Body $bodySeen $true
                    }
                    if ($item.PSObject.Properties['Expr'] -and $null -ne $item.Expr) {
                        Assert-PhpStaticScopeUnique $item.Expr ([Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)) $true
                    }
                    foreach ($stPrm in @($item.Params)) {
                        if ($null -ne $stPrm -and ($null -ne $stPrm.Default -or ($stPrm.PSObject.Properties['GetHook'] -and $null -ne $stPrm.GetHook) -or ($stPrm.PSObject.Properties['SetHook'] -and $null -ne $stPrm.SetHook))) {
                            Assert-PhpStaticScopeUnique $stPrm $seen $insideFunction
                        }
                    }
                    continue
                }
                $props = @($item.PSObject.Properties)
                for ($i = $props.Count - 1; $i -ge 0; $i--) {
                    $pName = $props[$i].Name
                    if ($pName -ceq 'StrictSourceUnit') { continue }
                    if ($pName -ceq 'GetHook' -or $pName -ceq 'SetHook') {
                        $hookVal = $props[$i].Value
                        if ($null -ne $hookVal) {
                            Assert-PhpStaticScopeUnique $hookVal ([Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)) $true
                        }
                        continue
                    }
                    $pending.Push($props[$i].Value)
                }
            }
        }
        function Assert-PhpContinueTargetingSwitch($root, [Collections.Generic.List[string]]$stack, [bool]$inAssertArg = $false) {
            if ($null -eq $root) { return }
            $work = [Collections.Generic.Stack[object]]::new()
            $curStack = $stack
            $work.Push([pscustomobject]@{ Act='visit'; Val=$root; InAssert=$inAssertArg })
            while ($work.Count -gt 0) {
                $fr = $work.Pop()
                if ($fr.Act -ceq 'pop_loop') {
                    if ($curStack.Count -gt 0) { $curStack.RemoveAt($curStack.Count - 1) }
                    continue
                }
                if ($fr.Act -ceq 'set_stack') {
                    $curStack = $fr.Stack
                    continue
                }
                if ($fr.Act -ceq 'push_loop') {
                    [void]$curStack.Add([string]$fr.Kind)
                    continue
                }
                $node = $fr.Val
                $curAssert = [bool]$fr.InAssert
                if ($null -eq $node -or $node -is [string] -or $node -is [ValueType] -or $node -is [AllPhp.ByteValues.PhpBytes]) { continue }
                if ($node -is [System.Collections.IList]) {
                    for ($li = $node.Count - 1; $li -ge 0; $li--) {
                        $work.Push([pscustomobject]@{ Act='visit'; Val=$node[$li]; InAssert=$curAssert })
                    }
                    continue
                }
                if ($node -isnot [pscustomobject]) { continue }
                $kind = if ($node.PSObject.Properties['Kind']) { [string]$node.Kind } else { '' }
                if ($kind -ceq 'literal') { continue }
                if ($kind -ceq 'call' -and $node.PSObject.Properties['Name'] -and (Test-PhpNameEqual ([string]$node.Name) 'assert')) {
                    $curAssert = $true
                }
                if ($node.PSObject.Properties['Params']) {
                    $savedCurStack = $curStack
                    if ($null -ne $node.Params) {
                        foreach ($csPrm in @($node.Params)) {
                            if ($null -ne $csPrm -and ($null -ne $csPrm.Default -or ($csPrm.PSObject.Properties['GetHook'] -and $null -ne $csPrm.GetHook) -or ($csPrm.PSObject.Properties['SetHook'] -and $null -ne $csPrm.SetHook))) {
                                $work.Push([pscustomobject]@{ Act='visit'; Val=$csPrm; InAssert=$curAssert })
                            }
                        }
                    }
                    if ($node.PSObject.Properties['Expr'] -and $null -ne $node.Expr) {
                        $work.Push([pscustomobject]@{ Act='set_stack'; Stack=$savedCurStack })
                        $work.Push([pscustomobject]@{ Act='visit'; Val=$node.Expr; InAssert=$curAssert })
                        $work.Push([pscustomobject]@{ Act='set_stack'; Stack=([Collections.Generic.List[string]]::new()) })
                    }
                    if ($node.PSObject.Properties['Body'] -and $null -ne $node.Body) {
                        $work.Push([pscustomobject]@{ Act='set_stack'; Stack=$savedCurStack })
                        $work.Push([pscustomobject]@{ Act='visit'; Val=$node.Body; InAssert=$curAssert })
                        $work.Push([pscustomobject]@{ Act='set_stack'; Stack=([Collections.Generic.List[string]]::new()) })
                    }
                    continue
                }
                if ($kind -ceq 'switch') {
                    $cases = @($node.Cases)
                    $work.Push([pscustomobject]@{ Act='pop_loop' })
                    for ($ci = $cases.Count - 1; $ci -ge 0; $ci--) {
                        $work.Push([pscustomobject]@{ Act='visit'; Val=$cases[$ci].Body; InAssert=$curAssert })
                        if ($null -ne $cases[$ci].Test) {
                            $work.Push([pscustomobject]@{ Act='visit'; Val=$cases[$ci].Test; InAssert=$curAssert })
                        }
                    }
                    $work.Push([pscustomobject]@{ Act='push_loop'; Kind='switch' })
                    $work.Push([pscustomobject]@{ Act='visit'; Val=$node.Subject; InAssert=$curAssert })
                    continue
                }
                if ($kind -in @('while','dowhile','for','foreach')) {
                    if ($node.PSObject.Properties['Body'] -and $null -ne $node.Body) {
                        $work.Push([pscustomobject]@{ Act='pop_loop' })
                        $work.Push([pscustomobject]@{ Act='visit'; Val=$node.Body; InAssert=$curAssert })
                        $work.Push([pscustomobject]@{ Act='push_loop'; Kind='loop' })
                    }
                    $props = @($node.PSObject.Properties)
                    for ($pi = $props.Count - 1; $pi -ge 0; $pi--) {
                        if ($props[$pi].Name -in @('StrictSourceUnit','Body')) { continue }
                        $work.Push([pscustomobject]@{ Act='visit'; Val=$props[$pi].Value; InAssert=$curAssert })
                    }
                    continue
                }
                if ($kind -ceq 'loopcontrol' -and $node.Action -ceq 'continue') {
                    if ($curAssert) { continue }
                    $lvl = if ($node.PSObject.Properties['Levels'] -and $null -ne $node.Levels) { [int]$node.Levels } else { 1 }
                    if ($lvl -ge 1 -and $lvl -le $curStack.Count -and $curStack[$curStack.Count - $lvl] -ceq 'switch') {
                        $cStr = if ($lvl -eq 1) { 'continue' } else { 'continue ' + $lvl }
                        $bStr = if ($lvl -eq 1) { 'break' } else { 'break ' + $lvl }
                        $msg = if (($curStack.Count - $lvl) -gt 0) {
                            '"' + $cStr + '" targeting switch is equivalent to "' + $bStr + '". Did you mean to use "continue ' + ($lvl + 1) + '"?'
                        } else {
                            '"' + $cStr + '" targeting switch is equivalent to "' + $bStr + '"'
                        }
                        [void]$state.LiteralWarnings.Add([pscustomobject]@{ Level=[long]2; Message=$msg; Line=[long]$node.Line })
                    }
                    continue
                }
                $props = @($node.PSObject.Properties)
                for ($pi = $props.Count - 1; $pi -ge 0; $pi--) {
                    if ($props[$pi].Name -ceq 'StrictSourceUnit') { continue }
                    $work.Push([pscustomobject]@{ Act='visit'; Val=$props[$pi].Value; InAssert=$curAssert })
                }
            }
        }
        function Assert-PhpEmptyIndexUsage($roots) {
            if ($state.ParsingInternalPrelude -or -not $isCli -or $null -eq $roots) { return }
            $toks = $state.Tokens
            $hasEmptyBracketPair = $false
            if ($null -ne $toks) {
                for ($ti = 0; ($ti + 1) -lt $toks.Count; $ti++) {
                    if ($toks[$ti] -ceq '[' -and $toks[$ti + 1] -ceq ']') { $hasEmptyBracketPair = $true; break }
                }
            } else { $hasEmptyBracketPair = $true }
            if (-not $hasEmptyBracketPair) { return }
            $knownFuncs = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::OrdinalIgnoreCase)
            $knownClasses = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::OrdinalIgnoreCase)

            function Visit-PhpCallArgs($callArgs, $paramsDef, [bool]$inRetByRef, [string]$curClass) {
                if ($null -eq $callArgs) { return }
                $posIdx = 0
                foreach ($arg in @($callArgs)) {
                    if ($null -eq $arg) { $posIdx++; continue }
                    $argKind = if ($arg.PSObject.Properties['Kind']) { [string]$arg.Kind } else { '' }
                    if ($argKind -ceq 'spread_argument') {
                        Visit-PhpEmptyIndexNode $arg.Expr 'read' $inRetByRef $curClass
                        continue
                    }
                    $isNamed = ($argKind -ceq 'named_argument')
                    $argExpr = if ($isNamed) { $arg.Expr } else { $arg }
                    $argCtx = 'func_arg'
                    if ($null -ne $paramsDef) {
                        $matchedParam = $null
                        if ($isNamed) {
                            $argN = [string]$arg.Name
                            foreach ($p in @($paramsDef)) {
                                if ($null -ne $p -and [string]$p.Name -ceq $argN) { $matchedParam = $p; break }
                            }
                        } else {
                            $pArr = @($paramsDef)
                            if ($posIdx -lt $pArr.Count) {
                                $matchedParam = $pArr[$posIdx]
                            } elseif ($pArr.Count -gt 0 -and $pArr[$pArr.Count - 1].PSObject.Properties['Variadic'] -and [bool]$pArr[$pArr.Count - 1].Variadic) {
                                $matchedParam = $pArr[$pArr.Count - 1]
                            }
                            $posIdx++
                        }
                        if ($null -ne $matchedParam -and -not (($matchedParam.PSObject.Properties['ByRef'] -and [bool]$matchedParam.ByRef) -or ($matchedParam.PSObject.Properties['ByReference'] -and [bool]$matchedParam.ByReference))) {
                            $argCtx = 'read'
                        }
                    } elseif (-not $isNamed) {
                        $posIdx++
                    }
                    Visit-PhpEmptyIndexNode $argExpr $argCtx $inRetByRef $curClass
                }
            }

            function Visit-PhpParamDefaults($paramsDef, [string]$curClass) {
                if ($null -eq $paramsDef) { return }
                foreach ($p in @($paramsDef)) {
                    if ($null -eq $p) { continue }
                    if ($p.PSObject.Properties['Default'] -and $null -ne $p.Default) {
                        Visit-PhpEmptyIndexNode $p.Default 'read' $false $curClass
                    }
                    if ($p.PSObject.Properties['GetHook'] -and $null -ne $p.GetHook) {
                        $ghRef = ($p.GetHook.PSObject.Properties['ByReference'] -and [bool]$p.GetHook.ByReference)
                        Visit-PhpEmptyIndexNode $p.GetHook 'read' $ghRef $curClass
                    }
                    if ($p.PSObject.Properties['SetHook'] -and $null -ne $p.SetHook) {
                        Visit-PhpEmptyIndexNode $p.SetHook 'read' $false $curClass
                    }
                }
            }

            function Visit-PhpEmptyIndexNode($node, [string]$ctx, [bool]$inRetByRef, [string]$curClass) {
                if ($null -eq $node -or $node -is [string] -or $node -is [ValueType] -or $node -is [AllPhp.ByteValues.PhpBytes]) { return }
                if ($node -is [Collections.IList]) {
                    foreach ($el in $node) { Visit-PhpEmptyIndexNode $el $ctx $inRetByRef $curClass }
                    return
                }
                if ($node -isnot [pscustomobject]) { return }
                if (-not $node.PSObject.Properties['Kind']) {
                    foreach ($prop in @($node.PSObject.Properties)) {
                        if ($prop.Name -ceq 'StrictSourceUnit') { continue }
                        Visit-PhpEmptyIndexNode $prop.Value 'read' $inRetByRef $curClass
                    }
                    return
                }
                switch ([string]$node.Kind) {
                    { $_ -in @('literal','class_name','variable') } { return }
                    'dynamic_variable' {
                        if ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr) {
                            Visit-PhpEmptyIndexNode $node.NameExpr 'read' $inRetByRef $curClass
                        }
                        return
                    }
                    'index' {
                        $idxLn = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { [long]$node.Line } else { [long]1 }
                        if ($null -eq $node.Key) {
                            if ($ctx -ceq 'unset') {
                                Throw-PhpStrictCompileError 'Cannot use [] for unsetting' $idxLn
                            }
                            if ($ctx -notin @('write','func_arg')) {
                                Throw-PhpStrictCompileError 'Cannot use [] for reading' $idxLn
                            }
                            $bKind = if ($null -ne $node.Base -and $node.Base.PSObject.Properties['Kind']) { [string]$node.Base.Kind } else { '' }
                            if ($bKind -notin @('variable','dynamic_variable','index','property','static_property','call','method','static_method','invoke','parent_hook_call')) {
                                Throw-PhpStrictCompileError 'Cannot use [] for reading' $idxLn
                            }
                            Visit-PhpEmptyIndexNode $node.Base $ctx $inRetByRef $curClass
                        } else {
                            Visit-PhpEmptyIndexNode $node.Key 'read' $inRetByRef $curClass
                            Visit-PhpEmptyIndexNode $node.Base $ctx $inRetByRef $curClass
                        }
                        return
                    }
                    'property' {
                        if ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr) {
                            Visit-PhpEmptyIndexNode $node.NameExpr 'read' $inRetByRef $curClass
                        }
                        Visit-PhpEmptyIndexNode $node.Base $ctx $inRetByRef $curClass
                        return
                    }
                    'static_property' {
                        if ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr) {
                            Visit-PhpEmptyIndexNode $node.NameExpr 'read' $inRetByRef $curClass
                        }
                        if ($node.PSObject.Properties['Base'] -and $null -ne $node.Base) {
                            Visit-PhpEmptyIndexNode $node.Base 'read' $inRetByRef $curClass
                        }
                        return
                    }
                    { $_ -in @('assign','assign_expr') } {
                        Visit-PhpEmptyIndexNode $node.Target 'write' $inRetByRef $curClass
                        Visit-PhpEmptyIndexNode $node.Value 'read' $inRetByRef $curClass
                        return
                    }
                    'assign_ref' {
                        Visit-PhpEmptyIndexNode $node.Target 'write' $inRetByRef $curClass
                        Visit-PhpEmptyIndexNode $node.Source 'write' $inRetByRef $curClass
                        return
                    }
                    'update' {
                        Visit-PhpEmptyIndexNode $node.Target 'write' $inRetByRef $curClass
                        return
                    }
                    'array' {
                        $arrWrite = ($ctx -ceq 'write')
                        foreach ($ent in @($node.Entries)) {
                            if ($null -eq $ent) { continue }
                            if ($ent.PSObject.Properties['Key'] -and $null -ne $ent.Key) {
                                Visit-PhpEmptyIndexNode $ent.Key 'read' $inRetByRef $curClass
                            }
                            $entCtx = if ($arrWrite -or ($ent.PSObject.Properties['ByReference'] -and [bool]$ent.ByReference)) { 'write' } else { 'read' }
                            if ($ent.PSObject.Properties['Value'] -and $null -ne $ent.Value) {
                                Visit-PhpEmptyIndexNode $ent.Value $entCtx $inRetByRef $curClass
                            }
                        }
                        return
                    }
                    'foreach' {
                        $feDestructRef = ($null -ne $node.ValueTarget -and $node.ValueTarget.PSObject.Properties['Kind'] -and $node.ValueTarget.Kind -ceq 'array' -and (Test-PhpDestructuringHasByRef $node.ValueTarget))
                        $feIterCtx = if (($node.PSObject.Properties['ByReference'] -and [bool]$node.ByReference) -or $feDestructRef) { 'write' } else { 'read' }
                        Visit-PhpEmptyIndexNode $node.Iter $feIterCtx $inRetByRef $curClass
                        if ($node.PSObject.Properties['KeyTarget'] -and $null -ne $node.KeyTarget) {
                            Visit-PhpEmptyIndexNode $node.KeyTarget 'write' $inRetByRef $curClass
                        }
                        if ($node.PSObject.Properties['ValueTarget'] -and $null -ne $node.ValueTarget) {
                            Visit-PhpEmptyIndexNode $node.ValueTarget 'write' $inRetByRef $curClass
                        }
                        if ($node.PSObject.Properties['Body'] -and $null -ne $node.Body) {
                            Visit-PhpEmptyIndexNode $node.Body 'read' $inRetByRef $curClass
                        }
                        return
                    }
                    'return' {
                        if ($node.PSObject.Properties['Expr'] -and $null -ne $node.Expr) {
                            Visit-PhpEmptyIndexNode $node.Expr $(if ($inRetByRef) { 'write' } else { 'read' }) $inRetByRef $curClass
                        }
                        return
                    }
                    'yield' {
                        if ($node.PSObject.Properties['Key'] -and $null -ne $node.Key) {
                            Visit-PhpEmptyIndexNode $node.Key 'read' $inRetByRef $curClass
                        }
                        if ($node.PSObject.Properties['Value'] -and $null -ne $node.Value) {
                            Visit-PhpEmptyIndexNode $node.Value $(if ($inRetByRef) { 'write' } else { 'read' }) $inRetByRef $curClass
                        }
                        return
                    }
                    'call' {
                        $cName = if ($node.PSObject.Properties['Name']) { [string]$node.Name } else { '' }
                        if ($cName -ceq 'isset' -or $cName -ceq 'empty') {
                            foreach ($a in @($node.Args)) { Visit-PhpEmptyIndexNode $a 'read' $inRetByRef $curClass }
                            return
                        }
                        if ($cName -ceq 'unset') {
                            foreach ($a in @($node.Args)) { Visit-PhpEmptyIndexNode $a 'unset' $inRetByRef $curClass }
                            return
                        }
                        $cParams = $null
                        $hasFallback = ($node.PSObject.Properties['Fallback'] -and -not [string]::IsNullOrEmpty([string]$node.Fallback))
                        if (-not $hasFallback -and -not [string]::IsNullOrEmpty($cName) -and $knownFuncs.ContainsKey($cName)) {
                            $cParams = $knownFuncs[$cName]
                        }
                        Visit-PhpCallArgs $node.Args $cParams $inRetByRef $curClass
                        return
                    }
                    'static_method' {
                        if ($node.PSObject.Properties['Base'] -and $null -ne $node.Base) {
                            Visit-PhpEmptyIndexNode $node.Base 'read' $inRetByRef $curClass
                        }
                        if ($node.PSObject.Properties['NameExpr'] -and $null -ne $node.NameExpr) {
                            Visit-PhpEmptyIndexNode $node.NameExpr 'read' $inRetByRef $curClass
                        }
                        $mParams = $null
                        $mName = if ($node.PSObject.Properties['Name']) { [string]$node.Name } else { '' }
                        if (-not [string]::IsNullOrEmpty($mName) -and $null -ne $node.Base -and $node.Base.PSObject.Properties['Kind'] -and $node.Base.Kind -ceq 'class_name') {
                            $clsKey = [string]$node.Base.Name
                            if ($clsKey -ieq 'self' -and -not [string]::IsNullOrEmpty($curClass)) { $clsKey = $curClass }
                            if ($knownClasses.ContainsKey($clsKey) -and $knownClasses[$clsKey].ContainsKey($mName)) {
                                $mParams = $knownClasses[$clsKey][$mName]
                            }
                        }
                        Visit-PhpCallArgs $node.Args $mParams $inRetByRef $curClass
                        return
                    }
                    { $_ -in @('method','invoke','new','parent_hook_call') } {
                        foreach ($prop in @($node.PSObject.Properties)) {
                            if ($prop.Name -in @('StrictSourceUnit','Args')) { continue }
                            Visit-PhpEmptyIndexNode $prop.Value 'read' $inRetByRef $curClass
                        }
                        if ($node.PSObject.Properties['Args']) {
                            Visit-PhpCallArgs $node.Args $null $inRetByRef $curClass
                        }
                        return
                    }
                    { $_ -in @('functiondef','closure') } {
                        if ($node.PSObject.Properties['Params']) { Visit-PhpParamDefaults $node.Params $curClass }
                        $fnRetByRef = ($node.PSObject.Properties['ReturnByRef'] -and [bool]$node.ReturnByRef)
                        if ($node.PSObject.Properties['Body'] -and $null -ne $node.Body) {
                            Visit-PhpEmptyIndexNode $node.Body 'read' $fnRetByRef $curClass
                        }
                        if ($node.PSObject.Properties['Expr'] -and $null -ne $node.Expr) {
                            Visit-PhpEmptyIndexNode $node.Expr 'read' $fnRetByRef $curClass
                        }
                        return
                    }
                    { $_ -in @('classdef','traitdef','enumdef','interfacedef') } {
                        $clsName = if ($node.PSObject.Properties['Name']) { [string]$node.Name } else { '' }
                        $clsDict = [Collections.Generic.Dictionary[string, object]]::new([StringComparer]::OrdinalIgnoreCase)
                        if ($node.PSObject.Properties['Methods']) {
                            foreach ($m in @($node.Methods)) {
                                if ($null -ne $m -and $m.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$m.Name)) {
                                    $clsDict[[string]$m.Name] = if ($m.PSObject.Properties['Params']) { $m.Params } else { @() }
                                }
                            }
                        }
                        if (-not [string]::IsNullOrEmpty($clsName)) { $knownClasses[$clsName] = $clsDict }
                        $nextClass = if (-not [string]::IsNullOrEmpty($clsName)) { $clsName } else { $curClass }
                        foreach ($prop in @($node.PSObject.Properties)) {
                            if ($prop.Name -in @('StrictSourceUnit','Methods')) { continue }
                            Visit-PhpEmptyIndexNode $prop.Value 'read' $false $nextClass
                        }
                        if ($node.PSObject.Properties['Methods']) {
                            foreach ($m in @($node.Methods)) {
                                if ($null -eq $m) { continue }
                                if ($m.PSObject.Properties['Params']) { Visit-PhpParamDefaults $m.Params $nextClass }
                                $mRetByRef = ($m.PSObject.Properties['ReturnByRef'] -and [bool]$m.ReturnByRef)
                                if ($m.PSObject.Properties['Body'] -and $null -ne $m.Body) {
                                    Visit-PhpEmptyIndexNode $m.Body 'read' $mRetByRef $nextClass
                                }
                            }
                        }
                        return
                    }
                    default {
                        foreach ($prop in @($node.PSObject.Properties)) {
                            if ($prop.Name -ceq 'StrictSourceUnit') { continue }
                            Visit-PhpEmptyIndexNode $prop.Value 'read' $inRetByRef $curClass
                        }
                        return
                    }
                }
            }

            foreach ($root in @($roots)) {
                Visit-PhpEmptyIndexNode $root 'read' $false ''
                if ($null -ne $root -and $root -is [pscustomobject] -and $root.PSObject.Properties['Kind'] -and $root.Kind -ceq 'functiondef' -and $root.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$root.Name)) {
                    $knownFuncs[[string]$root.Name] = if ($root.PSObject.Properties['Params']) { $root.Params } else { @() }
                }
            }
        }
        function Complete-PhpSourceUnit($roots) {
            $nodes=Get-PhpSyntaxNodes $roots;$events=[Collections.Generic.List[object]]::new()
            $returnTypeOrder=[Collections.Generic.Dictionary[long,long]]::new()
            foreach($node in $nodes) {
                if($node.PSObject.Properties['ReturnTypePosition']-and$null-ne$node.ReturnTypePosition) {
                    # zend_compile_params compiles return type before iterating
                    # parameters, despite its later textual position.
                    $returnTypeOrder[[long]$node.ReturnTypePosition]=[long]$node.CompilerPosition
                }
            }
            foreach($annotation in $state.ParameterTypeCompileEvents) {
                $position=[long]$annotation.Position
                if($returnTypeOrder.ContainsKey($position)){$position=$returnTypeOrder[$position]}
                Add-PhpOrderedCompileEvent $events $position 0 'type_annotation' $annotation
            }
            foreach($node in $nodes) {
                if($node.PSObject.Properties['Kind']-and$node.Kind-ceq'strict_declare') {
                    Add-PhpOrderedCompileEvent $events $node.DeclarePosition 0 'strict_declare' $node
                }
                if($node.PSObject.Properties['Params']) {
                    Prepare-PhpEffectiveParameterTypes $node
                    foreach($parameter in $node.Params) {
                        if([string]::IsNullOrEmpty([string]$parameter.TypeName)-and$null-eq$parameter.Default-and-not[bool]$parameter.Promoted){continue}
                        Add-PhpOrderedCompileEvent $events $parameter.CompilerPosition 10 'parameter' $parameter $node
                    }
                }
                if($node.PSObject.Properties['Properties']) {
                    foreach($property in $node.Properties) {
                        if($null-ne$property.Default){Add-PhpOrderedCompileEvent $events $property.CompilerPosition 20 'property_default' $property}
                    }
                }
                if($node.PSObject.Properties['ReturnType']-and-not[string]::IsNullOrEmpty([string]$node.ReturnType)) {
                    $returns=Get-PhpOwnReturnNodes $node.Body
                    $returnType=ConvertTo-PhpAsciiLower ([string]$node.ReturnType)
                    if($null-ne$node.Expr-and$returnType-cne'never') {
                        $returns=@([pscustomobject]@{Expr=$node.Expr;Line=$node.DefinitionLine;CompilerPosition=$node.CompilerEndPosition})
                    }
                    foreach($returned in $returns) {Add-PhpOrderedCompileEvent $events $returned.CompilerPosition 30 'return' $returned $node}
                }
            }
            $events.Sort([Comparison[object]]{
                param($left,$right)
                $result=([long]$left.Position).CompareTo([long]$right.Position)
                if($result-eq0){$result=([int]$left.Priority).CompareTo([int]$right.Priority)}
                if($result-eq0){$result=([int]$left.Sequence).CompareTo([int]$right.Sequence)}
                return $result
            })
            foreach($event in $events) {
                switch($event.Kind) {
                    'type_annotation' {Assert-PhpTypeDeclaration $event.Value.Text $event.Value.Line $event.Value.ClassName $event.Value.ClassParent $event.Value.IsTrait $event.Value.IsInterface;break}
                    'strict_declare' {Test-PhpDeclareNode $event.Value;break}
                    'parameter' {Test-PhpOrderedParameterDefault $event.Owner $event.Value;break}
                    'property_default' {Test-PhpOrderedPropertyDefault $event.Value;break}
                    'return' {Test-PhpOrderedDeclaredReturn $event.Owner $event.Value;break}
                }
            }
            Assert-PhpStaticScopeUnique $roots
            Assert-PhpContinueTargetingSwitch $roots ([Collections.Generic.List[string]]::new())
            Assert-PhpGlobalsRestrictions $nodes
            Assert-PhpMagicMethodReturnTypes $nodes
            Assert-PhpGeneratorReturnTypes $nodes
            Assert-PhpGlobalFunctionScopeTypes $nodes
            Assert-PhpEmptyIndexUsage $roots
            Validate-PhpGotoInRoots $roots
            $unit=New-PhpSourceUnit ([bool]$state.CompiledStrictTypes) $state.ScriptName
            foreach($node in $nodes){
                if(-not$node.PSObject.Properties['StrictSourceUnit']){$node.PSObject.Properties.Add([System.Management.Automation.PSNoteProperty]::new('StrictSourceUnit',$unit))}
                if($node.PSObject.Properties['StrictTypes'] -and $node.PSObject.Properties['Args'] -and $node.PSObject.Properties['File']){$node.StrictTypes=[bool]$state.CompiledStrictTypes}
            }
            $state.ActiveSourceUnit=$unit
        }
        function Assert-PhpMagicMethodReturnTypes($nodes) {
            if ($state.ParsingInternalPrelude) { return }
            foreach ($tNode in $nodes) {
                if ($null -eq $tNode -or $tNode -isnot [pscustomobject] -or -not $tNode.PSObject.Properties['Kind']) { continue }
                if ($tNode.Kind -notin @('classdef','traitdef','enumdef','interfacedef')) { continue }
                $ownerDisp = Format-PhpClassDisplayName ([string]$tNode.Name)
                foreach ($m in @($tNode.Methods)) {
                    if ($null -eq $m -or -not $m.PSObject.Properties['ReturnType'] -or [string]::IsNullOrEmpty([string]$m.ReturnType)) { continue }
                    $mLow = ConvertTo-PhpAsciiLower ([string]$m.Name)
                    $retRaw = ([string]$m.ReturnType).Trim()
                    $retLow = ConvertTo-PhpAsciiLower $retRaw
                    $mLine = if ($m.PSObject.Properties['DefinitionLine'] -and $null -ne $m.DefinitionLine) { [long]$m.DefinitionLine } else { [long]1 }
                    if ($retLow -ceq 'never' -and $mLow -notin @('__construct','__destruct')) { continue }
                    switch ($mLow) {
                        { $_ -in @('__construct','__destruct') } {
                            Throw-PhpStrictCompileError ('Method ' + $ownerDisp + '::' + $m.Name + '() cannot declare a return type') $mLine
                        }
                        { $_ -in @('__clone','__set','__unset','__unserialize','__wakeup') } {
                            if ($retLow -cne 'void') {
                                Throw-PhpStrictCompileError ($ownerDisp + '::' + $m.Name + '(): Return type must be void when declared') $mLine
                            }
                        }
                        '__isset' {
                            if ($retLow -notin @('bool','boolean','true','false')) {
                                Throw-PhpStrictCompileError ($ownerDisp + '::' + $m.Name + '(): Return type must be bool when declared') $mLine
                            }
                        }
                        '__tostring' {
                            if ($retLow -cne 'string') {
                                Throw-PhpStrictCompileError ($ownerDisp + '::' + $m.Name + '(): Return type must be string when declared') $mLine
                            }
                        }
                        '__debuginfo' {
                            if ($retLow -notin @('array','?array','array|null','null|array','null')) {
                                Throw-PhpStrictCompileError ($ownerDisp + '::' + $m.Name + '(): Return type must be ?array when declared') $mLine
                            }
                        }
                        { $_ -in @('__serialize','__sleep') } {
                            if ($retLow -cne 'array') {
                                Throw-PhpStrictCompileError ($ownerDisp + '::' + $m.Name + '(): Return type must be array when declared') $mLine
                            }
                        }
                        '__set_state' {
                            $badObjRet = $false
                            if ($retRaw.StartsWith('?')) { $badObjRet = $true }
                            if (-not $badObjRet) {
                                foreach ($arm in $retLow.Split([char]'|')) {
                                    $a = $arm.Trim().Trim('(',')').TrimStart([char]92)
                                    if ($a.Contains('&')) {
                                        foreach ($sub in $a.Split([char]'&')) {
                                            $sa = $sub.Trim().Trim('(',')').TrimStart([char]92)
                                            if ($sa -in @('int','integer','float','double','string','bool','boolean','true','false','array','null','void','never','mixed','callable','iterable')) { $badObjRet = $true; break }
                                        }
                                    } elseif ($a -in @('int','integer','float','double','string','bool','boolean','true','false','array','null','void','never','mixed','callable','iterable')) {
                                        $badObjRet = $true
                                    }
                                    if ($badObjRet) { break }
                                }
                            }
                            if ($badObjRet) {
                                Throw-PhpStrictCompileError ($ownerDisp + '::' + $m.Name + '(): Return type must be object when declared') $mLine
                            }
                        }
                    }
                }
            }
        }
        function Test-PhpMagicParamTypeCompatible([string]$rawType, [string]$expectedType) {
            if ([string]::IsNullOrWhiteSpace($rawType)) { return $true }
            $clean = $rawType.Trim()
            if ($clean.StartsWith('?')) { $clean = $clean.Substring(1) }
            $expLow = $expectedType.ToLowerInvariant()
            foreach ($arm in $clean.Split([char]'|')) {
                $a = $arm.Trim().Trim('(',')').TrimStart([char]92).ToLowerInvariant()
                if ($a.Contains('&')) { continue }
                if ($a -ceq $expLow -or $a -ceq 'mixed' -or ($expLow -ceq 'array' -and $a -ceq 'iterable')) {
                    return $true
                }
            }
            return $false
        }
        function Assert-PhpMagicMethodSignature([string]$ownerName, $method, [bool]$isStatic, [string]$visibility) {
            if ($state.ParsingInternalPrelude) { return }
            $mLower = ConvertTo-PhpAsciiLower ([string]$method.Name)
            $dispOwner = Format-PhpClassDisplayName $ownerName
            $mLine = [long]$method.DefinitionLine
            if ($mLower -in @('__clone','__destruct','__tostring','__sleep','__wakeup','__serialize','__debuginfo') -and $method.Params.Count -gt 0) {
                Throw-PhpStrictCompileError ('Method ' + $dispOwner + '::' + $method.Name + '() cannot take arguments') $mLine
            }
            if ($mLower -in @('__get','__isset','__unset','__unserialize','__set_state') -and ($method.Params.Count -ne 1 -or [bool]$method.Params[0].Variadic)) {
                Throw-PhpStrictCompileError ('Method ' + $dispOwner + '::' + $method.Name + '() must take exactly 1 argument') $mLine
            }
            if ($mLower -in @('__set','__call','__callstatic') -and ($method.Params.Count -ne 2 -or [bool]$method.Params[0].Variadic -or [bool]$method.Params[1].Variadic)) {
                Throw-PhpStrictCompileError ('Method ' + $dispOwner + '::' + $method.Name + '() must take exactly 2 arguments') $mLine
            }
            if ($mLower -in @('__callstatic','__set_state') -and -not $isStatic) {
                Throw-PhpStrictCompileError ('Method ' + $dispOwner + '::' + $method.Name + '() must be static') $mLine
            }
            if ($mLower -in @('__get','__set','__isset','__unset','__call','__tostring','__clone','__destruct','__construct','__sleep','__wakeup','__serialize','__unserialize','__debuginfo','__invoke') -and $isStatic) {
                Throw-PhpStrictCompileError ('Method ' + $dispOwner + '::' + $method.Name + '() cannot be static') $mLine
            }
            if ($mLower -in @('__get','__set','__isset','__unset','__call','__callstatic','__unserialize','__set_state')) {
                foreach ($mp in $method.Params) {
                    if ([bool]$mp.ByRef) {
                        Throw-PhpStrictCompileError ('Method ' + $dispOwner + '::' + $method.Name + '() cannot take arguments by reference') $mLine
                    }
                }
            }
            if ($mLower -in @('__get','__set','__isset','__unset','__call','__callstatic','__tostring','__sleep','__wakeup','__serialize','__unserialize','__debuginfo','__invoke','__set_state') -and $visibility -cne 'public') {
                [void]$state.LiteralWarnings.Add([pscustomobject]@{
                    Level = [long]2
                    Message = ('The magic method ' + $dispOwner + '::' + $method.Name + '() must have public visibility')
                    Line = $mLine
                })
            }
            if ($mLower -in @('__get','__isset','__unset','__set','__call','__callstatic')) {
                $p0 = $method.Params[0]
                if (-not (Test-PhpMagicParamTypeCompatible ([string]$p0.TypeName) 'string')) {
                    Throw-PhpStrictCompileError ($dispOwner + '::' + $method.Name + '(): Parameter #1 ($' + $p0.Name + ') must be of type string when declared') $mLine
                }
            }
            if ($mLower -in @('__call','__callstatic')) {
                $p1 = $method.Params[1]
                if (-not (Test-PhpMagicParamTypeCompatible ([string]$p1.TypeName) 'array')) {
                    Throw-PhpStrictCompileError ($dispOwner + '::' + $method.Name + '(): Parameter #2 ($' + $p1.Name + ') must be of type array when declared') $mLine
                }
            }
            if ($mLower -in @('__unserialize','__set_state')) {
                $p0 = $method.Params[0]
                if (-not (Test-PhpMagicParamTypeCompatible ([string]$p0.TypeName) 'array')) {
                    Throw-PhpStrictCompileError ($dispOwner + '::' + $method.Name + '(): Parameter #1 ($' + $p0.Name + ') must be of type array when declared') $mLine
                }
            }
        }
        function Assert-PhpGeneratorReturnTypes($nodes) {
            if ($state.ParsingInternalPrelude) { return }
            $genSupertypes = @('generator','iterator','traversable','iterable','object','mixed')
            foreach ($fnNode in $nodes) {
                if ($null -eq $fnNode -or $fnNode -isnot [pscustomobject] -or -not $fnNode.PSObject.Properties['Kind']) { continue }
                if ($fnNode.Kind -notin @('functiondef','closure')) { continue }
                if (-not ($fnNode.PSObject.Properties['IsGenerator'] -and [bool]$fnNode.IsGenerator)) { continue }
                if ($fnNode.PSObject.Properties['ReturnByRef'] -and [bool]$fnNode.ReturnByRef) {
                    $yfStack = [Collections.Generic.Stack[object]]::new()
                    if ($null -ne $fnNode.Body) { $yfStack.Push($fnNode.Body) }
                    if ($null -ne $fnNode.Expr) { $yfStack.Push($fnNode.Expr) }
                    while ($yfStack.Count -gt 0) {
                        $yc = $yfStack.Pop()
                        if ($null -eq $yc -or $yc -is [string] -or $yc -is [ValueType] -or $yc -is [AllPhp.ByteValues.PhpBytes]) { continue }
                        if ($yc -is [Collections.IList]) { foreach ($yi in $yc) { $yfStack.Push($yi) }; continue }
                        if ($yc -isnot [pscustomobject]) { continue }
                        if ($yc.PSObject.Properties['Kind']) {
                            $yk = [string]$yc.Kind
                            if ($yk -ceq 'yield_from') {
                                $yfLine = if ($yc.PSObject.Properties['Line'] -and $null -ne $yc.Line) { [long]$yc.Line } else { [long]$fnNode.DefinitionLine }
                                Throw-PhpStrictCompileError 'Cannot use "yield from" inside a by-reference generator' $yfLine
                            }
                            if ($yk -in @('functiondef','closure','classdef','traitdef','interfacedef','enumdef')) { continue }
                        }
                        foreach ($yp in $yc.PSObject.Properties) {
                            if ($yp.Name -in @('StrictSourceUnit','Attributes','Params')) { continue }
                            $yfStack.Push($yp.Value)
                        }
                    }
                }
                if (-not ($fnNode.PSObject.Properties['ReturnType']) -or [string]::IsNullOrEmpty([string]$fnNode.ReturnType)) { continue }
                $rStr = ([string]$fnNode.ReturnType).Trim()
                $bodyR = if ($rStr.StartsWith('?')) { $rStr.Substring(1) } else { $rStr }
                $okSuper = $false
                foreach ($arm in $bodyR.Split([char]'|')) {
                    $aTrim = $arm.Trim()
                    if ($aTrim.StartsWith('(') -and $aTrim.EndsWith(')')) { $aTrim = $aTrim.Substring(1, $aTrim.Length - 2).Trim() }
                    $allPartsOk = $true
                    foreach ($sub in $aTrim.Split([char]'&')) {
                        $sLow = ConvertTo-PhpAsciiLower ($sub.Trim().Trim('(',')').TrimStart([char]92))
                        if ($sLow -notin $genSupertypes) { $allPartsOk = $false; break }
                    }
                    if ($allPartsOk) { $okSuper = $true; break }
                }
                if (-not $okSuper) {
                    $fnLine = if ($fnNode.PSObject.Properties['DefinitionLine'] -and $null -ne $fnNode.DefinitionLine) { [long]$fnNode.DefinitionLine } else { [long]1 }
                    Throw-PhpStrictCompileError ('Generator return type must be a supertype of Generator, ' + (Get-PhpDeclaredTypeDisplay $rStr) + ' given') $fnLine
                }
            }
        }
        function Assert-PhpGlobalFunctionScopeTypes($nodes) {
            if ($state.ParsingInternalPrelude) { return }
            $classMethodIds = [System.Collections.Generic.HashSet[int]]::new()
            foreach ($tNode in $nodes) {
                if ($null -eq $tNode -or $tNode -isnot [pscustomobject] -or -not $tNode.PSObject.Properties['Kind']) { continue }
                if ($tNode.Kind -in @('classdef','traitdef','enumdef','interfacedef')) {
                    foreach ($m in @($tNode.Methods)) {
                        if ($null -ne $m) { [void]$classMethodIds.Add([System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($m)) }
                    }
                }
            }
            foreach ($fnNode in $nodes) {
                if ($null -eq $fnNode -or $fnNode -isnot [pscustomobject] -or -not $fnNode.PSObject.Properties['Kind']) { continue }
                if ($fnNode.Kind -cne 'functiondef') { continue }
                if ($classMethodIds.Contains([System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($fnNode))) { continue }
                $checkTypes = [System.Collections.Generic.List[object]]::new()
                $fnLine = if ($fnNode.PSObject.Properties['DefinitionLine'] -and $null -ne $fnNode.DefinitionLine) { [long]$fnNode.DefinitionLine } else { [long]1 }
                foreach ($p in @($fnNode.Params)) {
                    if ($null -ne $p -and $p.PSObject.Properties['TypeName'] -and -not [string]::IsNullOrEmpty([string]$p.TypeName)) {
                        $pLn = if ($p.PSObject.Properties['DefinitionLine'] -and $null -ne $p.DefinitionLine) { [long]$p.DefinitionLine } else { $fnLine }
                        [void]$checkTypes.Add([pscustomobject]@{ TypeText=[string]$p.TypeName; Line=$pLn })
                    }
                }
                if ($fnNode.PSObject.Properties['ReturnType'] -and -not [string]::IsNullOrEmpty([string]$fnNode.ReturnType)) {
                    [void]$checkTypes.Add([pscustomobject]@{ TypeText=[string]$fnNode.ReturnType; Line=$fnLine })
                }
                foreach ($ct in $checkTypes) {
                    foreach ($tok in ($ct.TypeText -split '[\?\s\|&\(\)]+')) {
                        $tLow = ConvertTo-PhpAsciiLower ($tok.TrimStart([char]92))
                        if ($tLow -ceq 'self') {
                            Throw-PhpStrictCompileError 'Cannot use "self" when no class scope is active' $ct.Line
                        } elseif ($tLow -ceq 'parent') {
                            Throw-PhpStrictCompileError 'Cannot use "parent" when no class scope is active' $ct.Line
                        } elseif ($tLow -ceq 'static') {
                            Throw-PhpStrictCompileError 'Cannot use "static" when no class scope is active' $ct.Line
                        }
                    }
                }
            }
        }
        function Assert-PhpGlobalsDestructNode($arrNode, [long]$line) {
            if ($null -eq $arrNode -or -not $arrNode.PSObject.Properties['Kind']) { return }
            if ($arrNode.Kind -ceq 'array') {
                foreach ($item in @($arrNode.Entries)) {
                    if ($item.PSObject.Properties['Skipped'] -and [bool]$item.Skipped) { continue }
                    $v = $item.Value
                    if ($null -ne $v -and $v.PSObject.Properties['Kind']) {
                        if ($v.Kind -ceq 'variable' -and $v.Name -ceq 'GLOBALS') {
                            if ($item.PSObject.Properties['ByReference'] -and [bool]$item.ByReference) {
                                Throw-PhpStrictCompileError 'Cannot assign reference to non referenceable value' $line
                            }
                            Throw-PhpStrictCompileError '$GLOBALS can only be modified using the $GLOBALS[$name] = $value syntax' $line
                        } elseif ($v.Kind -ceq 'array') {
                            Assert-PhpGlobalsDestructNode $v $line
                        }
                    }
                }
            } elseif ($arrNode.Kind -ceq 'variable' -and $arrNode.Name -ceq 'GLOBALS') {
                Throw-PhpStrictCompileError '$GLOBALS can only be modified using the $GLOBALS[$name] = $value syntax' $line
            }
        }
        function Assert-PhpGlobalsRestrictions($nodes) {
            foreach ($node in $nodes) {
                if ($null -eq $node -or -not ($node -is [pscustomobject]) -or -not $node.PSObject.Properties['Kind']) { continue }
                $ln = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line -and [long]$node.Line -gt 0) { [long]$node.Line } else { [long]1 }
                switch ($node.Kind) {
                    { $_ -in @('assign','assign_expr') } {
                        $t = $node.Target
                        if ($null -ne $t -and $t.PSObject.Properties['Kind']) {
                            if ($t.Kind -ceq 'variable' -and $t.Name -ceq 'GLOBALS') {
                                Throw-PhpStrictCompileError '$GLOBALS can only be modified using the $GLOBALS[$name] = $value syntax' $ln
                            } elseif ($t.Kind -ceq 'index' -and $null -ne $t.Base -and $t.Base.Kind -ceq 'variable' -and $t.Base.Name -ceq 'GLOBALS' -and $null -eq $t.Key) {
                                Throw-PhpStrictCompileError 'Cannot append to $GLOBALS' $ln
                            } elseif ($t.Kind -ceq 'array') {
                                Assert-PhpGlobalsDestructNode $t $ln
                            }
                        }
                    }
                    'assign_ref' {
                        if ($null -ne $node.Target -and $node.Target.Kind -ceq 'variable' -and $node.Target.Name -ceq 'GLOBALS') {
                            Throw-PhpStrictCompileError '$GLOBALS can only be modified using the $GLOBALS[$name] = $value syntax' $ln
                        }
                        if ($null -ne $node.Source -and $node.Source.Kind -ceq 'variable' -and $node.Source.Name -ceq 'GLOBALS') {
                            Throw-PhpStrictCompileError 'Cannot acquire reference to $GLOBALS' $ln
                        }
                    }
                    'foreach' {
                        if ($node.ValueName -ceq 'GLOBALS' -or $node.KeyName -ceq 'GLOBALS') {
                            Throw-PhpStrictCompileError '$GLOBALS can only be modified using the $GLOBALS[$name] = $value syntax' $ln
                        }
                        if ($null -ne $node.ValueTarget) { Assert-PhpGlobalsDestructNode $node.ValueTarget $ln }
                        if ($null -ne $node.KeyTarget) { Assert-PhpGlobalsDestructNode $node.KeyTarget $ln }
                    }
                    'call' {
                        if ($node.PSObject.Properties['Name'] -and [string]$node.Name -ieq 'unset') {
                            foreach ($ua in @($node.Args)) {
                                if ($null -ne $ua -and $ua.PSObject.Properties['Kind']) {
                                    if ($ua.Kind -ceq 'variable' -and $ua.Name -ceq 'GLOBALS') {
                                        Throw-PhpStrictCompileError '$GLOBALS can only be modified using the $GLOBALS[$name] = $value syntax' $ln
                                    } elseif ($ua.Kind -ceq 'index' -and $null -eq $ua.Key -and $null -ne $ua.Base -and $ua.Base.Kind -ceq 'variable' -and $ua.Base.Name -ceq 'GLOBALS') {
                                        Throw-PhpStrictCompileError 'Cannot use [] for unsetting' $ln
                                    }
                                }
                            }
                        }
                    }
                    'update' {
                        if ($null -ne $node.Target -and $node.Target.Kind -ceq 'variable' -and $node.Target.Name -ceq 'GLOBALS') {
                            Throw-PhpStrictCompileError '$GLOBALS can only be modified using the $GLOBALS[$name] = $value syntax' $ln
                        }
                    }
                }
            }
        }
        function Get-PhpStaticDefaultCategory($expression) {
            if($expression.Kind-ceq'literal') {
                $value=$expression.Value
                if($null-eq$value){return 'null'}
                if($value-is[long]){return 'int'}
                if($value-is[double]){return 'float'}
                if($value-is[bool]){if($value){return 'true'};return 'false'}
                if($value-is[string]-or$value-is[AllPhp.ByteValues.PhpBytes]){return 'string'}
            }
            if($expression.Kind-ceq'double_string'-and(Test-PhpDirectiveStringLiteral $expression.Raw)){return 'string'}
            if($expression.Kind-ceq'array'){return 'array'}
            # Constant expressions/names require the interpreter's separate
            # constant-expression implementation, never eager execution here.
            return ''
        }
        function Test-PhpStaticCategoryFits([string]$category,[string]$typeName,[bool]$parameter) {
            if([string]::IsNullOrEmpty($typeName)-or[string]::IsNullOrEmpty($category)){return $true}
            # PHP's deprecated implicit nullable parameter declaration remains
            # distinct from an ordinary property with a null initializer.
            if($parameter-and$category-ceq'null'){return $true}
            if($typeName.StartsWith('?')){if($category-ceq'null'){return $true};$typeName=$typeName.Substring(1)}
            foreach($variant in $typeName.Split([char]'|')) {
                $atom=ConvertTo-PhpAsciiLower $variant
                if($atom-ceq'mixed'-or$atom-ceq$category){return $true}
                if($atom-ceq'float'-and$category-ceq'int'){return $true}
                if($atom-ceq'bool'-and$category-in@('true','false')){return $true}
                if($atom-ceq'iterable'-and$category-ceq'array'){return $true}
            }
            return $false
        }
        function Get-PhpOwnReturnNodes($root) {
            $pending=[Collections.Generic.Stack[object]]::new();$returns=[Collections.Generic.List[object]]::new()
            if($null-ne$root){$pending.Push($root)}
            while($pending.Count) {
                $node=$pending.Pop()
                if($null-eq$node-or$node-is[string]-or$node-is[ValueType]-or$node-is[AllPhp.ByteValues.PhpBytes]){continue}
                if($node-is[Collections.IList]){for($i=$node.Count-1;$i-ge0;$i--){$pending.Push($node[$i])};continue}
                if($node-isnot[pscustomobject]){continue}
                if($node.PSObject.Properties['Params']){continue}
                if($node.PSObject.Properties['Kind']-and$node.Kind-ceq'return'){[void]$returns.Add($node);continue}
                $properties=@($node.PSObject.Properties)
                for($i=$properties.Count-1;$i-ge0;$i--){if($properties[$i].Name-cne'StrictSourceUnit'){$pending.Push($properties[$i].Value)}}
            }
            return ,($returns.ToArray())
        }
        function Test-PhpCompiledTypeDeclarations($node) {
            if($node.PSObject.Properties['Params']) {
                foreach($parameter in $node.Params) {
                    if($null-eq$parameter.Default){continue}
                    $category=Get-PhpStaticDefaultCategory $parameter.Default
                    if(-not(Test-PhpStaticCategoryFits $category ([string]$parameter.TypeName) $true)) {
                        $shown=if($category-in@('true','false')){'bool'}else{$category}
                        Throw-PhpStrictCompileError ('Cannot use '+$shown+' as default value for parameter $'+$parameter.Name+' of type '+$parameter.TypeName) ([long]$parameter.DefinitionLine)
                    }
                }
            }
            if($node.PSObject.Properties['Properties']) {
                foreach($property in $node.Properties) {
                    if($null-eq$property.Default){continue}
                    $category=Get-PhpStaticDefaultCategory $property.Default
                    if(-not(Test-PhpStaticCategoryFits $category ([string]$property.TypeName) $false)) {
                        if($category-ceq'null') {
                            $dispType=Get-PhpDeclaredTypeDisplay ([string]$property.TypeName)
                            $nullableSuggestion=if($dispType.Contains('|')-or$dispType.Contains('&')){$dispType+'|null'}else{'?'+$dispType}
                            Throw-PhpStrictCompileError ('Default value for property of type '+$dispType+' may not be null. Use the nullable type '+$nullableSuggestion+' to allow null default value') ([long]$property.DefinitionLine)
                        }
                        $shown=if($category-in@('true','false')){'bool'}else{$category}
                        Throw-PhpStrictCompileError ('Cannot use '+$shown+' as default value for property '+$property.Owner+'::$'+$property.Name+' of type '+$property.TypeName) ([long]$property.DefinitionLine)
                    }
                }
            }
            if($node.PSObject.Properties['ReturnType']-and-not[string]::IsNullOrEmpty([string]$node.ReturnType)) {
                $returnType=ConvertTo-PhpAsciiLower ([string]$node.ReturnType)
                $declarationKind=if($node.PSObject.Properties['Owner']-and-not[string]::IsNullOrEmpty([string]$node.Owner)){'method'}else{'function'}
                $returns=Get-PhpOwnReturnNodes $node.Body
                # zend_compile_func_decl_ex does not wrap a never arrow's
                # expression in RETURN: a throwing/exiting expression is valid.
                if($null-ne$node.Expr-and$returnType-cne'never'){$returns=@([pscustomobject]@{Expr=$node.Expr;Line=$node.DefinitionLine})}
                foreach($returned in $returns) {
                    if($returnType-ceq'never'){Throw-PhpStrictCompileError ('A never-returning '+$declarationKind+' must not return') ([long]$returned.Line)}
                    if($returnType-ceq'void'-and$null-ne$returned.Expr) {
                        $message='A void '+$declarationKind+' must not return a value'
                        if($returned.Expr.Kind-ceq'literal'-and$null-eq$returned.Expr.Value){$message+=' (did you mean "return;" instead of "return null;"?)'}
                        Throw-PhpStrictCompileError $message ([long]$returned.Line)
                    }
                    if($returnType-cne'void'-and$null-eq$returned.Expr -and -not ($node.PSObject.Properties['IsGenerator'] -and [bool]$node.IsGenerator)) {
                        $message='A '+$declarationKind+' with return type must return a value'
                        if($returnType.StartsWith('?')-or$returnType.Split([char]'|')-contains'null'-or$returnType-ceq'mixed'){$message+=' (did you mean "return null;" instead of "return;"?)'}
                        Throw-PhpStrictCompileError $message ([long]$returned.Line)
                    }
                }
            }
        }
        function Get-PhpTypedDisplayName($definition) {
            $name=[string]$definition.Name
            # Read-Primary uses this reserved marker for closures and arrows.
            if([string]::IsNullOrEmpty($name)-or$name-ceq'(closure)') {
                $unit=Get-PhpDefinitionUnit $definition;$line=1
                if($definition.PSObject.Properties['DefinitionLine']){$line=$definition.DefinitionLine}
                $cLabel = '{closure:'+$unit.SourcePath+':'+$line+'}'
                if ($null -ne $state.ActiveClosureStack -and $state.ActiveClosureStack.Count -gt 0) {
                    $curClos = $state.ActiveClosureStack[$state.ActiveClosureStack.Count - 1]
                    if ($null -ne $curClos -and $curClos.PSObject.Properties['ClassContext'] -and -not [string]::IsNullOrEmpty([string]$curClos.ClassContext)) {
                        return ((Format-PhpClassDisplayName ([string]$curClos.ClassContext)) + '::' + $cLabel)
                    }
                }
                return $cLabel
            }
            if($definition.PSObject.Properties['TypedDisplayName']){
                $td=[string]$definition.TypedDisplayName
                $nulIdx=$td.IndexOf([char]0)
                if($nulIdx-ge0) {
                    $sepIdx=$td.IndexOf('::',$nulIdx)
                    if($sepIdx-ge0){return ($td.Substring(0,$nulIdx)+$td.Substring($sepIdx))}
                    return (Format-PhpClassDisplayName $td)
                }
                return $td
            }
            if($definition.PSObject.Properties['Owner']-and-not[string]::IsNullOrEmpty([string]$definition.Owner)){return ((Format-PhpClassDisplayName ([string]$definition.Owner))+'::'+$name)}
            return $name
        }
        function New-PhpTypedContext($definition,[string]$role,[int]$number=0,[string]$parameter='',$policy=$null) {
            return [pscustomobject]@{Display=(Get-PhpTypedDisplayName $definition);Role=$role;Number=$number;Parameter=$parameter;Policy=$policy;Definition=$definition}
        }
        function Validate-PhpGotoScope($stmtList) {
            $labels = [System.Collections.Generic.Dictionary[string,object]]::new([System.StringComparer]::Ordinal)
            $gotos = [System.Collections.Generic.List[object]]::new()
            $script:gotoScopeNextId = 1
            $walkGoto = {
                param($node, [int[]]$loopPath, [int[]]$finPath, [int]$innerLoopDepth = 0)
                if ($null -eq $node) { return ([System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)) }
                if ($node -is [System.Collections.IList]) {
                    $agg = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                    foreach ($el in $node) {
                        $sub = & $walkGoto $el $loopPath $finPath $innerLoopDepth
                        foreach ($s in $sub) { [void]$agg.Add($s) }
                    }
                    return $agg
                }
                if ($node -isnot [pscustomobject] -or -not $node.PSObject.Properties['Kind']) {
                    return ([System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal))
                }
                $own = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                switch ($node.Kind) {
                    'label' {
                        $lName = [string]$node.Name
                        $lLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line) { [long]$node.Line } else { [long]1 }
                        if ($labels.ContainsKey($lName)) {
                            Throw-PhpStrictCompileError ("Label '" + $lName + "' already defined") $lLine
                        }
                        $labels[$lName] = [pscustomobject]@{ Name=$lName; Line=$lLine; LoopPath=$loopPath; FinPath=$finPath }
                        [void]$own.Add($lName)
                    }
                    'goto' {
                        $gLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line) { [long]$node.Line } else { [long]1 }
                        [void]$gotos.Add([pscustomobject]@{ Label=[string]$node.Label; Line=$gLine; LoopPath=$loopPath; FinPath=$finPath })
                    }
                    'loopcontrol' {
                        if ($finPath.Count -gt 0) {
                            $lcLv = if ($node.PSObject.Properties['Levels'] -and $null -ne $node.Levels) { [long]$node.Levels } else { [long]1 }
                            if ($lcLv -gt $innerLoopDepth) {
                                $lcErrLine = if ($node.PSObject.Properties['Line'] -and $null -ne $node.Line) { [long]$node.Line } else { [long]1 }
                                Throw-PhpStrictCompileError 'jump out of a finally block is disallowed' $lcErrLine
                            }
                        }
                    }
                    { $_ -in @('block','strict_declare') } {
                        $sub = & $walkGoto $node.Body $loopPath $finPath $innerLoopDepth
                        foreach ($s in $sub) { [void]$own.Add($s) }
                    }
                    'if' {
                        $s1 = & $walkGoto $node.Yes $loopPath $finPath $innerLoopDepth
                        foreach ($s in $s1) { [void]$own.Add($s) }
                        if ($null -ne $node.No) {
                            $s2 = & $walkGoto $node.No $loopPath $finPath $innerLoopDepth
                            foreach ($s in $s2) { [void]$own.Add($s) }
                        }
                    }
                    { $_ -in @('while','do','for','foreach') } {
                        $myId = $script:gotoScopeNextId++
                        $nextLoop = @($loopPath + $myId)
                        $sub = & $walkGoto $node.Body $nextLoop $finPath ($innerLoopDepth + 1)
                        foreach ($s in $sub) { [void]$own.Add($s) }
                    }
                    'switch' {
                        $myId = $script:gotoScopeNextId++
                        $nextLoop = @($loopPath + $myId)
                        foreach ($cs in @($node.Cases)) {
                            $sub = & $walkGoto $cs.Body $nextLoop $finPath ($innerLoopDepth + 1)
                            foreach ($s in $sub) { [void]$own.Add($s) }
                            $cs | Add-Member -NotePropertyName ContainsLabels -NotePropertyValue $sub -Force
                        }
                    }
                    'try' {
                        $sBody = & $walkGoto $node.Body $loopPath $finPath $innerLoopDepth
                        foreach ($s in $sBody) { [void]$own.Add($s) }
                        foreach ($ct in @($node.Catches)) {
                            $sCt = & $walkGoto $ct.Body $loopPath $finPath $innerLoopDepth
                            foreach ($s in $sCt) { [void]$own.Add($s) }
                        }
                        if ($null -ne $node.Finally) {
                            $finId = $script:gotoScopeNextId++
                            $nextFin = @($finPath + $finId)
                            $sFin = & $walkGoto $node.Finally $loopPath $nextFin 0
                            foreach ($s in $sFin) { [void]$own.Add($s) }
                        }
                    }
                    'functiondef' {
                        if ($null -ne $node.Body) { Validate-PhpGotoScope @($node.Body) }
                    }
                    { $_ -in @('classdef','traitdef','enumdef') } {
                        foreach ($m in @($node.Methods)) {
                            if ($null -ne $m.Body) { Validate-PhpGotoScope @($m.Body) }
                        }
                        if ($node.PSObject.Properties['Properties']) {
                            foreach ($pr in @($node.Properties)) {
                                if ($pr.PSObject.Properties['GetHook'] -and $null -ne $pr.GetHook -and $null -ne $pr.GetHook.Body) { Validate-PhpGotoScope @($pr.GetHook.Body) }
                                if ($pr.PSObject.Properties['SetHook'] -and $null -ne $pr.SetHook -and $null -ne $pr.SetHook.Body) { Validate-PhpGotoScope @($pr.SetHook.Body) }
                            }
                        }
                    }
                }
                # Also scan expressions inside statements for nested closures / anonymous classes
                foreach ($prop in $node.PSObject.Properties) {
                    if ($prop.Name -in @('Body','Yes','No','Cases','Catches','Finally','StrictSourceUnit','ContainsLabels')) { continue }
                    $v = $prop.Value
                    if ($null -eq $v) { continue }
                    $exprNodes = Get-PhpSyntaxNodes @($v)
                    foreach ($en in $exprNodes) {
                        if ($en.PSObject.Properties['Kind']) {
                            if ($en.Kind -ceq 'closure' -and $null -ne $en.Body) { Validate-PhpGotoScope @($en.Body) }
                            elseif ($en.Kind -ceq 'classdef') {
                                foreach ($am in @($en.Methods)) { if ($null -ne $am.Body) { Validate-PhpGotoScope @($am.Body) } }
                            }
                        }
                    }
                }
                if ($own.Count -gt 0) {
                    $node | Add-Member -NotePropertyName ContainsLabels -NotePropertyValue $own -Force
                }
                return $own
            }
            [void](& $walkGoto $stmtList @() @() 0)
            foreach ($gt in $gotos) {
                if (-not $labels.ContainsKey($gt.Label)) {
                    Throw-PhpStrictCompileError ("'goto' to undefined label '" + $gt.Label + "'") $gt.Line
                }
                $tgt = $labels[$gt.Label]
                foreach ($fid in $tgt.FinPath) {
                    if ($gt.FinPath -notcontains $fid) {
                        Throw-PhpStrictCompileError 'jump into a finally block is disallowed' $gt.Line
                    }
                }
                foreach ($fid in $gt.FinPath) {
                    if ($tgt.FinPath -notcontains $fid) {
                        Throw-PhpStrictCompileError 'jump out of a finally block is disallowed' $gt.Line
                    }
                }
                foreach ($lid in $tgt.LoopPath) {
                    if ($gt.LoopPath -notcontains $lid) {
                        Throw-PhpStrictCompileError "'goto' into loop or switch statement is disallowed" $gt.Line
                    }
                }
            }
        }
        function Validate-PhpGotoInRoots($roots) {
            if ($state.ParsingInternalPrelude) { return }
            Validate-PhpGotoScope $roots
        }
        function Test-PhpStmtHasLabel($stmt, [string]$label) {
            if ($null -eq $stmt -or [string]::IsNullOrEmpty($label)) { return $false }
            if ($stmt.PSObject.Properties['Kind'] -and $stmt.Kind -ceq 'label' -and $stmt.Name -ceq $label) { return $true }
            if ($stmt.PSObject.Properties['ContainsLabels'] -and $null -ne $stmt.ContainsLabels) {
                return $stmt.ContainsLabels.Contains($label)
            }
            return $false
        }
        function Get-PhpDeclaredTypeDisplay([string]$typeName) {
            if ([string]::IsNullOrEmpty($typeName)) { return $typeName }
            $nullablePrefix = $typeName.StartsWith('?')
            $body = if ($nullablePrefix) { $typeName.Substring(1) } else { $typeName }
            if ($body.Contains('|')) {
                $arms = $body.Split([char]'|')
                $objArms = [System.Collections.Generic.List[string]]::new()
                $builtinSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                foreach ($arm in $arms) {
                    $trimmed = $arm.Trim()
                    if ($trimmed.StartsWith('(') -and $trimmed.EndsWith(')')) {
                        [void]$objArms.Add($trimmed)
                    } elseif ($trimmed.Contains('&')) {
                        [void]$objArms.Add('(' + $trimmed + ')')
                    } else {
                        $low = ConvertTo-PhpAsciiLower $trimmed
                        if ($low -ceq 'iterable') {
                            [void]$objArms.Add('Traversable')
                            [void]$builtinSet.Add('array')
                        } elseif ($low -in @('object','callable','array','string','int','float','bool','true','false','null')) {
                            [void]$builtinSet.Add($low)
                        } else {
                            $norm = if ($low -in @('self','parent','static','mixed','void','never')) { $low } else { $trimmed }
                            [void]$objArms.Add($norm)
                        }
                    }
                }
                if ($nullablePrefix) { [void]$builtinSet.Add('null') }
                if ($builtinSet.Contains('true') -and $builtinSet.Contains('false')) {
                    [void]$builtinSet.Remove('true'); [void]$builtinSet.Remove('false'); [void]$builtinSet.Add('bool')
                }
                $ordered = [System.Collections.Generic.List[string]]::new()
                foreach ($oa in $objArms) { [void]$ordered.Add($oa) }
                foreach ($bName in @('object','callable','array','string','int','float','bool','true','false','null')) {
                    if ($builtinSet.Contains($bName)) { [void]$ordered.Add($bName) }
                }
                return ($ordered -join '|')
            }
            if ($body -ieq 'iterable') {
                return $(if ($nullablePrefix) { 'Traversable|array|null' } else { 'Traversable|array' })
            }
            $builder=[Text.StringBuilder]::new();$position=0
            foreach($match in [Text.RegularExpressions.Regex]::Matches($typeName,'[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff\\]*')) {
                [void]$builder.Append($typeName.Substring($position,$match.Index-$position))
                $atom=ConvertTo-PhpAsciiLower $match.Value
                if($atom-cnotin@('int','float','string','bool','array','object','callable','iterable','mixed','null','true','false','void','never','self','parent','static')){$atom=$match.Value}
                [void]$builder.Append($atom);$position=$match.Index+$match.Length
            }
            [void]$builder.Append($typeName.Substring($position));return $builder.ToString()
        }
        function New-PhpPropertyTypedContext($declared) {
            return [pscustomobject]@{Display=((Format-PhpClassDisplayName ([string]$declared.Owner))+'::$'+[string]$declared.Name);Role='property';Policy=$null}
        }
        function Get-PhpStrictUnionActualType($value) {
            # Zend's generated enum/exit union argument errors distinguish the
            # singleton boolean types. User scalar declarations report bool.
            if($value-is[bool]){if($value){return 'true'};return 'false'}
            if($null-eq$value){return 'null'}
            return (Get-PhpBuiltinTypeName $value)
        }
        function Throw-PhpBuiltinStrictTypeError($value,[string]$function,[int]$number,[string]$parameter,[string]$typeName) {
            Throw-PhpError 'TypeError' ($function+'(): Argument #'+$number+' ($'+$parameter+') must be of type '+$typeName+', '+(Get-PhpBuiltinTypeName $value)+' given')
        }
        function ConvertTo-PhpBuiltinFloat($value,[string]$function,[int]$number,[string]$parameter) {
            if(Is-PhpRefCell $value){$value=$value.Value}
            if($value-is[double]){return $value}
            if($value-is[long]){return [double]$value}
            if((Get-PhpBuiltinCallPolicy).ArgumentStrict){Throw-PhpBuiltinStrictTypeError $value $function $number $parameter 'float'}
            if($null-eq$value){Write-PhpDiagnostic 8192 ($function+'(): Passing null to parameter #'+$number+' ($'+$parameter+') of type float is deprecated');return [double]0}
            if($value-is[bool]){if($value){return [double]1};return [double]0}
            if(Is-PhpStringValue $value){$parsed=ConvertFrom-PhpNumericString $value $false;if($null-ne$parsed){return [double]$parsed}}
            Throw-PhpBuiltinStrictTypeError $value $function $number $parameter 'float'
        }
        function ConvertTo-PhpBuiltinNumber($value,[string]$function,[int]$number,[string]$parameter) {
            if(Is-PhpRefCell $value){$value=$value.Value}
            if(Is-PhpNum $value){return $value}
            if((Get-PhpBuiltinCallPolicy).ArgumentStrict){Throw-PhpBuiltinStrictTypeError $value $function $number $parameter 'int|float'}
            if($null-eq$value){Write-PhpDiagnostic 8192 ($function+'(): Passing null to parameter #'+$number+' ($'+$parameter+') of type int|float is deprecated');return [long]0}
            if($value-is[bool]){if($value){return [long]1};return [long]0}
            if(Is-PhpStringValue $value){$parsed=ConvertFrom-PhpNumericString $value $false;if($null-ne$parsed){return $parsed}}
            Throw-PhpBuiltinStrictTypeError $value $function $number $parameter 'int|float'
        }
        function ConvertTo-PhpBuiltinBoolean($value,[string]$function,[int]$number,[string]$parameter) {
            if(Is-PhpRefCell $value){$value=$value.Value}
            if($value-is[bool]){return $value}
            if((Get-PhpBuiltinCallPolicy).ArgumentStrict){Throw-PhpBuiltinStrictTypeError $value $function $number $parameter 'bool'}
            if($null-eq$value){Write-PhpDiagnostic 8192 ($function+'(): Passing null to parameter #'+$number+' ($'+$parameter+') of type bool is deprecated');return $false}
            if((Is-PhpNum $value)-or(Is-PhpStringValue $value)){return [bool](Is-Truthy $value)}
            Throw-PhpBuiltinStrictTypeError $value $function $number $parameter 'bool'
        }
        function Throw-PhpDeclaredTypeError($value,[string]$typeName,[string]$location,$context=$null) {
            if($null-ne$context -and $context.Role-ceq'return' -and $null-ne$context.Definition -and $context.Definition.PSObject.Properties['TypedDisplayName'] -and ([string]$context.Definition.TypedDisplayName).EndsWith('::get')) {
                $location='property '+([string]$context.Definition.Name)
            }
            $legacy='ALL PHP: Type mismatch at '+$location+' (expected '+$typeName+')'
            if($null-eq$context){Throw-PhpError 'TypeError' $legacy $legacy}
            $ownerClsForDisp = ''
            if ($null -ne $context.Definition -and $context.Definition.PSObject.Properties['Owner']) {
                $ownerClsForDisp = [string]$context.Definition.Owner
            } elseif (-not [string]::IsNullOrEmpty([string]$state.ClassContext)) {
                $ownerClsForDisp = [string]$state.ClassContext
            }
            $inTrStaticChk = ($state.ContainsKey('InTraitStaticTypeCheck') -and [bool]$state['InTraitStaticTypeCheck'])
            if (-not $inTrStaticChk -and ($ownerClsForDisp.Length -gt 0 -or $context.Role -ceq 'return')) {
                $staticClsForDisp = ''
                if ($context.Role -ceq 'return') {
                    $calledNow = if ($state.ContainsKey('CalledClass')) { [string]$state['CalledClass'] } else { '' }
                    if ($calledNow.Length -gt 0) { $staticClsForDisp = $calledNow }
                    elseif ($ownerClsForDisp.Length -gt 0) { $staticClsForDisp = $ownerClsForDisp }
                }
                $resolvedDispType = [regex]::Replace($typeName, '(?<![A-Za-z0-9_\\])(self|parent|static)(?![A-Za-z0-9_\\])', {
                    param($m)
                    $kw = $m.Value.ToLowerInvariant()
                    if ($kw -ceq 'self' -and $ownerClsForDisp.Length -gt 0) { return (Format-PhpClassDisplayName $ownerClsForDisp) }
                    if ($kw -ceq 'parent' -and $ownerClsForDisp.Length -gt 0 -and $state.Classes.ContainsKey($ownerClsForDisp) -and $null -ne $state.Classes[$ownerClsForDisp].Parent) {
                        return (Format-PhpClassDisplayName ([string]$state.Classes[$ownerClsForDisp].Parent))
                    }
                    if ($kw -ceq 'static' -and $context.Role -ceq 'return' -and $staticClsForDisp.Length -gt 0) {
                        return (Format-PhpClassDisplayName $staticClsForDisp)
                    }
                    return $m.Value
                }, [Text.RegularExpressions.RegexOptions]::IgnoreCase)
                $typeName = Get-PhpDeclaredTypeDisplay $resolvedDispType
            } else {
                $typeName=Get-PhpDeclaredTypeDisplay $typeName
            }
            $actual=Get-PhpBuiltinTypeName $value
            if ($value -is [bool]) {
                $actual = if ($value) { 'true' } else { 'false' }
            }
            if($context.Role-ceq'return'){$message=$context.Display+'(): Return value must be of type '+$typeName+', '+$actual+' returned'}
            elseif($context.Role-ceq'property'){$message='Cannot assign '+$actual+' to property '+$context.Display+' of type '+$typeName}
            elseif($context.Role-ceq'property_ref'){$message='Cannot assign '+$actual+' to reference held by property '+$context.Display+' of type '+$typeName}
            elseif($context.Role-ceq'property_auto_array'){$message='Cannot auto-initialize an array inside property '+$context.Display+' of type '+$typeName}
            elseif($context.Role-ceq'property_ref_auto_array'){$message='Cannot auto-initialize an array inside a reference held by property '+$context.Display+' of type '+$typeName}
            elseif($context.Role-ceq'unset_prop_get'){$message='Value of type '+$actual+' returned from '+$context.GetterDisplay+'() must be compatible with unset property '+$context.Display+' of type '+$typeName}
            elseif($context.Role-ceq'class_const'){$message='Cannot assign '+$actual+' to class constant '+$context.Display+' of type '+$typeName}
            else {
                $argDispName = $context.Display
                if ($null -ne $context.Definition -and $context.Definition.PSObject.Properties['Owner'] -and ([string]$context.Definition.Owner).IndexOf([char]0) -ge 0) {
                    $argDispName = Format-PhpClassDisplayName ([string]$context.Definition.Owner)
                }
                $parameterLabel=if([string]::IsNullOrEmpty([string]$context.Parameter)){''}else{' ($'+$context.Parameter+')'}
                $dispTypeName = $typeName
                if ($argDispName -like 'BcMath\Number::*' -and $dispTypeName -ceq 'BcMath\Number|string|int') {
                    $dispTypeName = 'int, string, or BcMath\Number'
                }
                $message=$argDispName+'(): Argument #'+$context.Number+$parameterLabel+' must be of type '+$dispTypeName+', '+$actual+' given'
                $defUnit = if ($null -ne $context.Definition) { Get-PhpDefinitionUnit $context.Definition } else { $null }
                $isInternalDef = ($null -ne $defUnit -and [object]::ReferenceEquals($defUnit, $state.InternalSourceUnit))
                if(-not $isInternalDef -and $null-ne$context.Policy-and$context.Policy.Kind-cne'InternalCallback'){$message+=', called in '+$context.Policy.CallerPath+' on line '+$context.Policy.CallerLine}
                if($isCli -and -not $isInternalDef -and ($context.Role -ceq 'argument' -or $context.Role -ceq 'parameter') -and
                   $null -ne $context.Definition -and
                   $context.Definition.PSObject.Properties['DefinitionLine'] -and
                   $null -ne $context.Definition.DefinitionLine) {
                    $defPath = if ($null -ne $defUnit -and -not [string]::IsNullOrEmpty([string]$defUnit.SourcePath)) { [string]$defUnit.SourcePath } else { [string]$state.ScriptName }
                    $defLine = [long]$context.Definition.DefinitionLine
                    Ensure-PhpPrelude
                    $errObj = Invoke-PhpExpr ([pscustomobject]@{
                        Kind='new'; Name='TypeError'
                        Args=@([pscustomobject]@{ Kind='literal'; Value=$message })
                    })
                    $errObj.Props['file'] = To-PhpBytes $defPath
                    $errObj.Props['line'] = [long]$defLine
                    $errObj | Add-Member -NotePropertyName DefinedSite -NotePropertyValue $true -Force
                    Throw-PhpObject $errObj $legacy
                }
            }
            Throw-PhpError 'TypeError' $message $legacy
        }

        $state = @{
                SourceUnitArtifacts=[Collections.Generic.Dictionary[object,object]]::new()
                SourceFilesList=[Collections.Generic.List[string]]::new()
                SourceFilesSet=[Collections.Generic.HashSet[string]]::new($(if([IO.Path]::PathSeparator-ceq';'){[StringComparer]::OrdinalIgnoreCase}else{[StringComparer]::Ordinal}))
                SourceCompileDiagnostic=$null
                LoadedUnitBody=$false
                InternalSourceUnit=(New-PhpSourceUnit $false '(internal)')
                ActiveSourceUnit=$null
                BuiltinCallPolicy=$null
                CompiledStrictTypes=$false
                StrictDirectivePrefix=$null
                ForeachIterators=[Collections.Generic.List[object]]::new()
                ReferenceOwnerFrames=[Collections.Generic.List[object]]::new()
                ReferenceTemporaryRoots=[Collections.Generic.List[object]]::new()
                ForeachTempRootCount=0
            Tokens = [System.Collections.Generic.List[string]]::new()
            Pos = 0
            Vars = [System.Collections.Generic.Dictionary[string,object]]::new(
                [System.StringComparer]::Ordinal)
            Functions = [System.Collections.Generic.Dictionary[string,object]]::new(
                [AllPhp.ValidTextSymbols.Comparers]::Ascii)
            Classes = [System.Collections.Generic.Dictionary[string,object]]::new(
                [AllPhp.ValidTextSymbols.Comparers]::Ascii)
            Interfaces = [System.Collections.Generic.Dictionary[string,object]]::new(
                [AllPhp.ValidTextSymbols.Comparers]::Ascii)
            Traits = [System.Collections.Generic.Dictionary[string,object]]::new(
                [AllPhp.ValidTextSymbols.Comparers]::Ascii)
            Flow = @{ Returned = $false; Value = $null; LoopControl=$null; LoopDepth=0 }
            CallDepth = 0
            Steps = 0
            JsonError = 0
            JsonErrorMessage = 'No error'
            MagicGetActive = [System.Collections.Generic.HashSet[string]]::new(
                [System.StringComparer]::Ordinal)
            MagicSetActive = [System.Collections.Generic.HashSet[string]]::new(
                [System.StringComparer]::Ordinal)
            MagicUnsetActive = [System.Collections.Generic.HashSet[string]]::new(
                [System.StringComparer]::Ordinal)
            MagicIssetActive = [System.Collections.Generic.HashSet[string]]::new(
                [System.StringComparer]::Ordinal)
            TokenDocs = [System.Collections.Generic.Dictionary[int,string]]::new()
            PropertyHookActive = [System.Collections.Generic.HashSet[string]]::new(
                [System.StringComparer]::Ordinal)
            Globals = $null
                GlobalBindings = [System.Collections.Generic.HashSet[string]]::new(
                    [System.StringComparer]::Ordinal)
                StaticBindings = [System.Collections.Generic.HashSet[string]]::new(
                    [System.StringComparer]::Ordinal)
                FunctionStatics = [System.Collections.Generic.Dictionary[string,object]]::new(
                    [System.StringComparer]::Ordinal)
                CurrentCallable = $null
                ReturnByRef = $false
                ClassContext = $null
                UnlinkedClasses = [System.Collections.Generic.Dictionary[string,object]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                DelayedVarianceObligations = [System.Collections.Generic.List[object]]::new()
                TraitContext = ''
                CurrentFunctionName = ''
                CurrentMethodName = ''
                CurrentPropertyName = ''
                ParseClassName = ''
                ParseClassParent = $null
                ParseClassIsTrait = $false
                PreValidatedCallableCall = $false
                ParseHookPropName = ''
                ParseHookKind = ''
                InAssertArgDepth = [int]0
                OutputBuffers = [System.Collections.Generic.List[object]]::new()
                InObHandler = $false
                ObDeactivated = $false
                ObImplicitFlush = $false
                ObActiveCaller = ''
                ObHandlerSideOutput = $false
                Vt100State = @{ 1 = $false; 2 = $false; 3 = $false }
                AnonymousClassSeq = 0
                MaxSteps = if ($isCli -and ($CliContext.Keys -contains 'MaxSteps') -and [long]$CliContext['MaxSteps'] -gt 0) { [long]$CliContext['MaxSteps'] } else { [long]::MaxValue }
                MemoryBytes = [long]393216
                PeakMemoryBytes = [long]393216
                PendingOomBytes = [long]0
                PendingOomLine = [long]0
                MemoryLimitBytes = [long]134217728
                ExecStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
                MaxExecSeconds = [long]0
                StreamWrappers = [System.Collections.Generic.Dictionary[string,string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                GcEnabled = $true
                GcCollected = [long]0
                GcRuns = [long]0
                LastAutoReclaimAlloc = [long]0
                GcCycleThreshold = [long]10000
                GcRootBufferCount = [long]0
                GcPossibleRoots = [System.Collections.Generic.List[object]]::new()
                GcPossibleRootSet = [System.Collections.Generic.HashSet[int]]::new()
                TrackedArrays = [System.Collections.Generic.Dictionary[int,object]]::new()
                GcRunning = $false
                GcProtected = $false
                GcFull = $false
                GcThreshold = [long]10001
                GcBufferSize = [long]16384
                GcCollectorTime = [double]0.0
                GcDestructorTime = [double]0.0
                GcFreeTime = [double]0.0
                AppStopwatch = [System.Diagnostics.Stopwatch]::StartNew()
                HasDestructibleTracked = $false
                TickInterval = [long]0
                TickCounter = [long]0
                TickFunctions = [System.Collections.Generic.List[object]]::new()
                InTickFunction = $false
                ActiveClosureStack = [System.Collections.Generic.List[object]]::new()
                LastCallNoDiscard = $null
                TokenLines = [System.Collections.Generic.List[int]]::new()
                Line = 0
                ScriptName = 'Command line code'
                CallStack = [System.Collections.Generic.List[object]]::new()
                ThrownObjects = @{}
                ThrownSeq = 0
                PreludeLoaded = $false
                ObjectSeq = 0
                DumpStack = [System.Collections.Generic.List[object]]::new()
                Constants = [System.Collections.Generic.Dictionary[string,object]]::new(
                    [AllPhp.ValidTextSymbols.Comparers]::Constant)
                ConstantAttributes = [System.Collections.Generic.Dictionary[string,object]]::new(
                    [AllPhp.ValidTextSymbols.Comparers]::Constant)
                QuietDepth = 0
                SilenceDepth = 0
                ErrorReporting = [long]30719
                EmptyStringSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
                ErrorHandler = $null
                ErrorHandlerMask = [long]-1
                ErrorHandlerStack = [System.Collections.Generic.List[object]]::new()
                InErrorHandler = $false
                ExceptionHandler = $null
                ExceptionHandlerStack = [System.Collections.Generic.List[object]]::new()
                ExceptionHandlerModSeq = [long]0
                LastError = $null
                StdinBytes = [byte[]]@()
                StdinPos = [long]0
                Cwd = ''
                InitialEnvCwd = ''
                OpenBasedirEntries = $null
                OpenBasedirDisplay = ''
                OpenBasedirDynamicDot = $false
                ResourceSeq = [long]4
                Ini = @{ 'zend.assertions' = '1'; 'assert.exception' = '1'; 'assert.warning' = '1'; 'assert.bail' = '0'; 'assert.active' = '1'; 'memory_limit' = '128M'; 'max_execution_time' = '0'; 'zend.enable_gc' = '1'; 'zend.exception_string_param_max_len' = '15'; 'include_path' = '.;C:\php\pear'; 'error_log' = ''; 'bcmath.scale' = '0' }
                Timezone = 'UTC'
                Locale = 'C'
                LocaleNumeric = 'C'
                ActiveBuiltinFrame = $null
                NextCallbackInternalFrame = $false
                ShutdownFunctions = [System.Collections.Generic.List[object]]::new()
                ShutdownRan = $false
                LiveObjects = [System.Collections.Generic.List[object]]::new()
                Autoloaders = [System.Collections.Generic.List[object]]::new()
                AutoloadInProgress = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
                AutoloadExtensions = '.inc,.php'
                TrackedObjects = [System.Collections.Generic.List[object]]::new()
                FreeObjectIds = [System.Collections.Generic.Stack[long]]::new()
                NullsafeChainDepth = 0
                WeakRefSingletons = [System.Collections.Generic.Dictionary[int,object]]::new()
                ActiveWeakMaps = [System.Collections.Generic.List[object]]::new()
                InReclaim = $false
                DestructorsRan = $false
                Prng = $null
                ClassAliases = [System.Collections.Generic.Dictionary[string,string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
                NamespaceFallbacks = [System.Collections.Generic.Dictionary[int,string]]::new()
                NamespaceLeadingSlash = [System.Collections.Generic.HashSet[int]]::new()
                InlineHtml = [System.Collections.Generic.Dictionary[string,string]]::new([StringComparer]::Ordinal)
                DocStrings = [System.Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
                LiteralWarnings = [System.Collections.Generic.List[object]]::new()
                ParsingInternalPrelude = $false
                GeneratorReplayMute = 0
                ActiveGenerator = $null
                ActiveYieldFromChain = $null
                GeneratorYieldSeq = 0
                ActiveFiber = $null
                ActiveFibers = [System.Collections.Generic.List[object]]::new()
        }

        $state.Globals = $state.Vars

        # Optional, preloaded ALL-owned native ABI context. Its host owns Start/End.
        # No stock PHP runtime is called, and no native failure is retried elsewhere.

        function Test-PhpRegisteredPublicFunction([string]$name) {
            # Same public boundary as function_exists: the old implementation helper is not
            # a public builtin. The separate private-helper candidate removes its registry entry.
            if ($name -ine '__all_throwable_string' -and $phpBuiltinNames.Contains($name)) { return $true }
            return (Test-PhpNativeFunction $name)
        }
        function Throw-PhpRegisteredFunctionRedeclaration($declaration) {
            $message = 'Cannot redeclare function ' + $declaration.Name + '()'
            if (-not $isCli) { throw ('ALL PHP: ' + $message) }
            $line = if ($null -ne $declaration.Line) { [long]$declaration.Line } else { [long]$state.Line }
            Write-PhpBytes (To-PhpBytes ('Fatal error: ' + $message + ' in ' + $state.ScriptName +
                ' on line ' + $line + "`nStack trace:`n" + (Format-PhpStackTrace) + "`n")) $true
            $CliContext['ExitCode'] = [long]255
            $CliContext['Terminated'] = $true
            $CliContext['TerminationReason'] = 'function_redeclaration'
            # This engine fatal is not a catchable PHP Throwable and skips PHP finally.
            # The existing private control signal still runs host-side cleanup.
            $signal = [System.Exception]::new('ALL PHP: private function redeclaration fatal')
            $signal.Data['AllPhpCliExit'] = $cliExitToken
            throw $signal
        }
        function Throw-PhpUserFunctionRedeclaration($declaration) {
            $prevInfo = ''
            $lowerFn = ConvertTo-PhpAsciiLower ([string]$declaration.Name)
            if ($state.Functions.ContainsKey($lowerFn)) {
                $prevDecl = $state.Functions[$lowerFn]
                if ($null -ne $prevDecl -and $prevDecl.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$prevDecl.SourcePath) -and $prevDecl.PSObject.Properties['DefinitionLine'] -and $null -ne $prevDecl.DefinitionLine) {
                    $prevInfo = ' (previously declared in ' + [string]$prevDecl.SourcePath + ':' + $prevDecl.DefinitionLine + ')'
                }
            }
            $message = 'Cannot redeclare function ' + $declaration.Name + '()' + $prevInfo
            if (-not $isCli) { throw "ALL PHP: Function already declared '$($declaration.Name)'" }
            $line = if ($null -ne $declaration.Line) { [long]$declaration.Line } elseif ($declaration.PSObject.Properties['DefinitionLine'] -and $null -ne $declaration.DefinitionLine) { [long]$declaration.DefinitionLine } else { [long]$state.Line }
            Write-PhpBytes (To-PhpBytes ('Fatal error: ' + $message + ' in ' + $state.ScriptName + ' on line ' + $line + "`n")) $true
            $CliContext['ExitCode'] = [long]255
            $CliContext['Terminated'] = $true
            $CliContext['TerminationReason'] = 'function_redeclaration'
            $signal = [System.Exception]::new('ALL PHP: private function redeclaration fatal')
            $signal.Data['AllPhpCliExit'] = $cliExitToken
            throw $signal
        }
        function Throw-PhpTypeRedeclaration([string]$typeName, [long]$errLine) {
            $prevObj = $null
            $prevKind = 'class'
            if ($state.Classes.ContainsKey($typeName)) {
                $prevObj = $state.Classes[$typeName]
                if ($prevObj.PSObject.Properties['Enum'] -and [bool]$prevObj.Enum) { $prevKind = 'enum' }
            } elseif ($state.Interfaces.ContainsKey($typeName)) {
                $prevObj = $state.Interfaces[$typeName]
                $prevKind = 'interface'
            } elseif ($state.Traits.ContainsKey($typeName)) {
                $prevObj = $state.Traits[$typeName]
                $prevKind = 'trait'
            }
            $prevLoc = ''
            if ($null -ne $prevObj -and
                $prevObj.PSObject.Properties['SourcePath'] -and -not [string]::IsNullOrEmpty([string]$prevObj.SourcePath) -and
                $prevObj.PSObject.Properties['Line'] -and $null -ne $prevObj.Line -and [long]$prevObj.Line -gt 0) {
                $prevLoc = ' (previously declared in ' + [string]$prevObj.SourcePath + ':' + [long]$prevObj.Line + ')'
            }
            $dispTypeName = if ($null -ne $prevObj -and $prevObj.PSObject.Properties['Name'] -and -not [string]::IsNullOrEmpty([string]$prevObj.Name)) { [string]$prevObj.Name } else { $typeName }
            Throw-PhpStrictCompileError ('Cannot redeclare ' + $prevKind + ' ' + (Format-PhpClassDisplayName $dispTypeName) + $prevLoc) $errLine ("ALL PHP: Type already declared '$typeName'")
        }
        function Assert-PhpNotIncompleteObject($obj, [string]$action = 'modify a property on') {
            if ((Is-PhpObject $obj) -and $obj.Class -ieq '__PHP_Incomplete_Class') {
                $incName = if ($obj.Props.Contains('__PHP_Incomplete_Class_Name')) { To-PhpText $obj.Props['__PHP_Incomplete_Class_Name'] } else { 'unknown' }
                Throw-PhpError 'Error' ('The script tried to ' + $action + ' an incomplete object. Please ensure that the class definition "' + $incName + '" of the object you are trying to operate on was loaded _before_ unserialize() gets called or provide an autoloader to load the class definition') 'ALL PHP: Incomplete object modification'
            }
        }

        function Get-PhpNativeName([string]$name) {
            if ($name.StartsWith([string][char]92)) { return $name.Substring(1) }
            return $name
        }
        function Test-PhpNativeFunction([string]$name) {
            if ($null -eq $NativeContext) { return $false }
            return [bool]$NativeContext.HasFunction((Get-PhpNativeName $name))
        }
        function Throw-PhpNativeUnsupported([string]$reason) {
            $signal = [System.InvalidOperationException]::new('ALL PHP Native Unsupported: ' + $reason)
            $signal.Data['AllPhpNativeUnsupported'] = $true
            throw $signal
        }
        function Throw-PhpNativeUnsupportedBytes($reason) {
            $rawReason=To-PhpBytes $reason
            $hostReason=$null
            if ($rawReason.TryDecodeUtf8([ref]$hostReason)) {
                Throw-PhpNativeUnsupported $hostReason
            }
            # This ASCII carrier is host metadata, not the PHP diagnostic.
            # The complete raw message remains available without replacement.
            $signal=[System.InvalidOperationException]::new('ALL PHP Native Unsupported: raw native message retained in exception data')
            $signal.Data['AllPhpNativeUnsupported']=$true
            $signal.Data['AllPhpNativeUnsupportedBytes']=$rawReason
            throw $signal
        }
        function Invoke-PhpNativeFunction([string]$name, $values) {
            if ($null -ne $state.ErrorHandler -and -not $NativeContext.SynchronousCallbacksEnabled) {
                Throw-PhpNativeUnsupported 'native calls with an installed PHP error handler require synchronous callbacks'
            }
            $nativeName=Get-PhpNativeName $name
            $nativeUsesBytes=($null -ne $NativeContext.PSObject.Methods['InvokeScalarBytes'])
            foreach ($item in @($values)) {
                if ($null -ne $item -and $item.PSObject.Properties['PhpType'] -and
                    $item.PhpType -ceq 'named_argument') {
                    Throw-PhpNativeUnsupported 'named native arguments are not implemented'
                }
            }
            $nativeValues=[System.Collections.Generic.List[object]]::new()
            try {
                foreach ($item in @($values)) {
                    # Convert only actual PHP strings. Arrays/objects/references
                    # retain their explicit pre-existing native boundary guards.
                    if (Is-PhpStringValue $item) {
                        if ($nativeUsesBytes) { [void]$nativeValues.Add((To-PhpBytes $item)) }
                        else { [void]$nativeValues.Add((Get-PhpHostText $item)) }
                    } else { [void]$nativeValues.Add($item) }
                }
                $nativeArguments=$nativeValues.ToArray()
                # API choice is made before native execution. No catch branch
                # calls an alternative native/runtime implementation.
                if ($nativeUsesBytes) {
                    $nativeResult=$NativeContext.InvokeScalarBytes($nativeName,$nativeArguments,([bool](Get-PhpBuiltinCallPolicy).ArgumentStrict))
                } else {
                    $nativeResult=$NativeContext.InvokeScalar($nativeName,$nativeArguments,([bool](Get-PhpBuiltinCallPolicy).ArgumentStrict))
                }
            } catch {
                if (($isCli -and (Test-PhpCliExit $_)) -or ((Test-PhpGeneratorYield $_) -or (Test-PhpGeneratorYieldFrom $_))) { throw }
                $callbackThrowable=Get-PhpThrown $_
                if ($null -ne $callbackThrowable) { Throw-PhpObject $callbackThrowable }
                Throw-PhpNativeUnsupported ('scalar boundary: ' + $_.Exception.Message)
            }
            if ($null -ne $nativeResult.Output -and $nativeResult.Output.Length -gt 0) {
                if (Is-PhpBytes $nativeResult.Output) { Write-PhpBytes $nativeResult.Output }
                else { Write-PhpBytes ([AllPhp.ByteValues.PhpBytes]::FromBytes([byte[]]$nativeResult.Output)) }
            }
            foreach ($event in $nativeResult.DiagnosticEvents) {
                if (-not $event.Delivered) { Write-PhpDiagnostic ([long]$event.Level) $event.Message }
            }
            if (-not $nativeResult.Ok) {
                if ($nativeResult.Status -lt 0 -or $nativeResult.ErrorClass -ceq 'ALLNativeUnsupported') {
                    Throw-PhpNativeUnsupportedBytes $nativeResult.ErrorMessage
                }
                Throw-PhpError ([string]$nativeResult.ErrorClass) $nativeResult.ErrorMessage
            }
            return (ConvertTo-PhpOwnedValue $nativeResult.Value)
        }

        if ($isCli -and ($CliContext.Keys -contains 'SourcePath') -and
            -not [string]::IsNullOrEmpty([string]$CliContext['SourcePath'])) {
            $state.ScriptName = [string]$CliContext['SourcePath']
        }
        # Unforgeable within PHP: exit is a host control signal, never Throwable.
        $generatorYieldToken = [object]::new()
        function Test-PhpGeneratorYield($errorRecord) {
            $ex = $errorRecord.Exception
            while ($null -ne $ex) {
                if ($ex.Data.Contains('AllPhpGeneratorYield') -and
                    [object]::ReferenceEquals($ex.Data['AllPhpGeneratorYield'], $generatorYieldToken)) { return $true }
                $ex = $ex.InnerException
            }
            return $false
        }
        $cliExitToken = [object]::new()
        function Test-PhpCliExit($errorRecord) {
            $ex = $errorRecord.Exception
            while ($null -ne $ex) {
                if ($ex.Data.Contains('AllPhpCliExit') -and
                    [object]::ReferenceEquals($ex.Data['AllPhpCliExit'], $cliExitToken)) { return $true }
                $ex = $ex.InnerException
            }
            return $false
        }
        $fiberForceCloseToken = [object]::new()
        function Test-PhpFiberForceClose($errorRecord) {
            if ($null -eq $errorRecord) { return $false }
            $ex = $errorRecord.Exception
            while ($null -ne $ex) {
                if ($ex.Data.Contains('AllPhpFiberForceClose') -and
                    [object]::ReferenceEquals($ex.Data['AllPhpFiberForceClose'], $fiberForceCloseToken)) { return $true }
                $ex = $ex.InnerException
            }
            return $false
        }
        $generatorForceCloseToken = [object]::new()
        function Test-PhpGeneratorForceClose($errorRecord) {
            if ($null -eq $errorRecord) { return $false }
            $ex = $errorRecord.Exception
            while ($null -ne $ex) {
                if ($ex.Data.Contains('AllPhpGeneratorForceClose') -and
                    [object]::ReferenceEquals($ex.Data['AllPhpGeneratorForceClose'], $generatorForceCloseToken)) { return $true }
                $ex = $ex.InnerException
            }
            return $false
        }
        $generatorYieldFromToken = [object]::new()
        function Test-PhpGeneratorYieldFrom($errorRecord) {
            if ($null -eq $errorRecord) { return $false }
            $ex = $errorRecord.Exception
            while ($null -ne $ex) {
                if ($ex.Data.Contains('AllPhpGeneratorYieldFrom') -and
                    [object]::ReferenceEquals($ex.Data['AllPhpGeneratorYieldFrom'], $generatorYieldFromToken)) { return $true }
                $ex = $ex.InnerException
            }
            return $false
        }
        function Link-PhpExceptionPrevious($replacement, $original) {
            if ($null -eq $replacement -or $null -eq $original) { return }
            if ([object]::ReferenceEquals($replacement, $original)) { return }
            $seenRep = [System.Collections.Generic.HashSet[int]]::new()
            $tail = $replacement
            [void]$seenRep.Add([System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($tail))
            while ($true) {
                $next = Get-PhpThrowablePrivateProp $tail 'previous'
                if (-not (Is-PhpObject $next)) { break }
                if ([object]::ReferenceEquals($next, $original)) { return }
                $nh = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($next)
                if (-not $seenRep.Add($nh)) { return }
                $tail = $next
            }
            $curOrig = $original
            $seenOrig = [System.Collections.Generic.HashSet[int]]::new()
            while (Is-PhpObject $curOrig) {
                $oh = [System.Runtime.CompilerServices.RuntimeHelpers]::GetHashCode($curOrig)
                if ($seenRep.Contains($oh)) { return }
                if (-not $seenOrig.Add($oh)) { break }
                $curOrig = Get-PhpThrowablePrivateProp $curOrig 'previous'
            }
            Set-PhpThrowablePrivateProp $tail 'previous' $original
        }


        # Predefined constants. PHP_EOL is CRLF because the compatibility target is PHP on Windows.
        if ($null -eq $script:ALLPhpConstantsCacheV11) {
            $cachedConstants = [System.Collections.Generic.Dictionary[string,object]]::new(
                [AllPhp.ValidTextSymbols.Comparers]::Constant)
            $cachedConstants['PHP_EOL'] = "`r`n"
            $cachedConstants['PHP_INT_MAX'] = [long]::MaxValue
            $cachedConstants['PHP_INT_MIN'] = [long]::MinValue
            $cachedConstants['PHP_INT_SIZE'] = [long]8
            $cachedConstants['PHP_FLOAT_EPSILON'] = [double]2.220446049250313E-16
            $cachedConstants['PHP_FLOAT_MAX'] = [double]::MaxValue
            $cachedConstants['PHP_FLOAT_MIN'] = [double]2.2250738585072014E-308
            $cachedConstants['PHP_FLOAT_DIG'] = [long]15
            $cachedConstants['INF'] = [double]::PositiveInfinity
            $cachedConstants['NAN'] = [double]::NaN
            $cachedConstants['M_PI'] = [Math]::PI
            $cachedConstants['M_E'] = [Math]::E
            $cachedConstants['E_ERROR'] = [long]1
            $cachedConstants['E_WARNING'] = [long]2
            $cachedConstants['E_PARSE'] = [long]4
            $cachedConstants['E_NOTICE'] = [long]8
            $cachedConstants['E_CORE_ERROR'] = [long]16
            $cachedConstants['E_CORE_WARNING'] = [long]32
            $cachedConstants['E_COMPILE_ERROR'] = [long]64
            $cachedConstants['E_COMPILE_WARNING'] = [long]128
            $cachedConstants['E_USER_ERROR'] = [long]256
            $cachedConstants['E_USER_WARNING'] = [long]512
            $cachedConstants['E_USER_NOTICE'] = [long]1024
            $cachedConstants['E_RECOVERABLE_ERROR'] = [long]4096
            $cachedConstants['E_DEPRECATED'] = [long]8192
            $cachedConstants['E_USER_DEPRECATED'] = [long]16384
            $cachedConstants['E_STRICT'] = [long]2048
            $cachedConstants['E_ALL'] = [long]30719
            $cachedConstants['FILE_USE_INCLUDE_PATH'] = [long]1
            $cachedConstants['FILE_IGNORE_NEW_LINES'] = [long]2
            $cachedConstants['FILE_SKIP_EMPTY_LINES'] = [long]4
            $cachedConstants['FILE_APPEND'] = [long]8
            $cachedConstants['LOCK_EX'] = [long]2
            $cachedConstants['PSFS_PASS_ON'] = [long]2
            $cachedConstants['PSFS_FEED_ME'] = [long]1
            $cachedConstants['PSFS_ERR_FATAL'] = [long]0
            $cachedConstants['STREAM_FILTER_READ'] = [long]1
            $cachedConstants['STREAM_FILTER_WRITE'] = [long]2
            $cachedConstants['STREAM_FILTER_ALL'] = [long]3
            $cachedConstants['STREAM_URL_STAT_LINK'] = [long]1
            $cachedConstants['STREAM_URL_STAT_QUIET'] = [long]2
            $cachedConstants['MT_RAND_MT19937'] = [long]0
            $cachedConstants['MT_RAND_PHP'] = [long]1
            # ext/filter constants (PHP 8.5.12)
            $cachedConstants['INPUT_POST'] = [long]0
            $cachedConstants['INPUT_GET'] = [long]1
            $cachedConstants['INPUT_COOKIE'] = [long]2
            $cachedConstants['INPUT_ENV'] = [long]4
            $cachedConstants['INPUT_SERVER'] = [long]5
            $cachedConstants['FILTER_FLAG_NONE'] = [long]0
            $cachedConstants['FILTER_REQUIRE_SCALAR'] = [long]33554432
            $cachedConstants['FILTER_REQUIRE_ARRAY'] = [long]16777216
            $cachedConstants['FILTER_FORCE_ARRAY'] = [long]67108864
            $cachedConstants['FILTER_NULL_ON_FAILURE'] = [long]134217728
            $cachedConstants['FILTER_THROW_ON_FAILURE'] = [long]268435456
            $cachedConstants['FILTER_VALIDATE_INT'] = [long]257
            $cachedConstants['FILTER_VALIDATE_BOOLEAN'] = [long]258
            $cachedConstants['FILTER_VALIDATE_BOOL'] = [long]258
            $cachedConstants['FILTER_VALIDATE_FLOAT'] = [long]259
            $cachedConstants['FILTER_VALIDATE_REGEXP'] = [long]272
            $cachedConstants['FILTER_VALIDATE_DOMAIN'] = [long]277
            $cachedConstants['FILTER_VALIDATE_URL'] = [long]273
            $cachedConstants['FILTER_VALIDATE_EMAIL'] = [long]274
            $cachedConstants['FILTER_VALIDATE_IP'] = [long]275
            $cachedConstants['FILTER_VALIDATE_MAC'] = [long]276
            $cachedConstants['FILTER_DEFAULT'] = [long]516
            $cachedConstants['FILTER_UNSAFE_RAW'] = [long]516
            $cachedConstants['FILTER_SANITIZE_STRING'] = [long]513
            $cachedConstants['FILTER_SANITIZE_STRIPPED'] = [long]513
            $cachedConstants['FILTER_SANITIZE_ENCODED'] = [long]514
            $cachedConstants['FILTER_SANITIZE_SPECIAL_CHARS'] = [long]515
            $cachedConstants['FILTER_SANITIZE_FULL_SPECIAL_CHARS'] = [long]522
            $cachedConstants['FILTER_SANITIZE_EMAIL'] = [long]517
            $cachedConstants['FILTER_SANITIZE_URL'] = [long]518
            $cachedConstants['FILTER_SANITIZE_NUMBER_INT'] = [long]519
            $cachedConstants['FILTER_SANITIZE_NUMBER_FLOAT'] = [long]520
            $cachedConstants['FILTER_SANITIZE_ADD_SLASHES'] = [long]523
            $cachedConstants['FILTER_CALLBACK'] = [long]1024
            $cachedConstants['FILTER_FLAG_ALLOW_OCTAL'] = [long]1
            $cachedConstants['FILTER_FLAG_ALLOW_HEX'] = [long]2
            $cachedConstants['FILTER_FLAG_STRIP_LOW'] = [long]4
            $cachedConstants['FILTER_FLAG_STRIP_HIGH'] = [long]8
            $cachedConstants['FILTER_FLAG_STRIP_BACKTICK'] = [long]512
            $cachedConstants['FILTER_FLAG_ENCODE_LOW'] = [long]16
            $cachedConstants['FILTER_FLAG_ENCODE_HIGH'] = [long]32
            $cachedConstants['FILTER_FLAG_ENCODE_AMP'] = [long]64
            $cachedConstants['FILTER_FLAG_NO_ENCODE_QUOTES'] = [long]128
            $cachedConstants['FILTER_FLAG_EMPTY_STRING_NULL'] = [long]256
            $cachedConstants['FILTER_FLAG_ALLOW_FRACTION'] = [long]4096
            $cachedConstants['FILTER_FLAG_ALLOW_THOUSAND'] = [long]8192
            $cachedConstants['FILTER_FLAG_ALLOW_SCIENTIFIC'] = [long]16384
            $cachedConstants['FILTER_FLAG_PATH_REQUIRED'] = [long]262144
            $cachedConstants['FILTER_FLAG_QUERY_REQUIRED'] = [long]524288
            $cachedConstants['FILTER_FLAG_IPV4'] = [long]1048576
            $cachedConstants['FILTER_FLAG_IPV6'] = [long]2097152
            $cachedConstants['FILTER_FLAG_NO_RES_RANGE'] = [long]4194304
            $cachedConstants['FILTER_FLAG_NO_PRIV_RANGE'] = [long]8388608
            $cachedConstants['FILTER_FLAG_GLOBAL_RANGE'] = [long]536870912
            $cachedConstants['FILTER_FLAG_HOSTNAME'] = [long]1048576
            $cachedConstants['FILTER_FLAG_EMAIL_UNICODE'] = [long]1048576
            $cachedConstants['ICONV_IMPL'] = '"libiconv"'
            $cachedConstants['ICONV_VERSION'] = '1.19'
            $cachedConstants['ICONV_MIME_DECODE_STRICT'] = [long]1
            $cachedConstants['ICONV_MIME_DECODE_CONTINUE_ON_ERROR'] = [long]2
            $cachedConstants['LIBXML_VERSION'] = [long]21109
            $cachedConstants['LIBXML_DOTTED_VERSION'] = '2.11.9'
            $cachedConstants['LIBXML_LOADED_VERSION'] = '21109'
            $cachedConstants['LIBXML_RECOVER'] = [long]1
            $cachedConstants['LIBXML_NOENT'] = [long]2
            $cachedConstants['LIBXML_DTDLOAD'] = [long]4
            $cachedConstants['LIBXML_DTDATTR'] = [long]8
            $cachedConstants['LIBXML_DTDVALID'] = [long]16
            $cachedConstants['LIBXML_NOERROR'] = [long]32
            $cachedConstants['LIBXML_NOWARNING'] = [long]64
            $cachedConstants['LIBXML_PEDANTIC'] = [long]128
            $cachedConstants['LIBXML_NOBLANKS'] = [long]256
            $cachedConstants['LIBXML_XINCLUDE'] = [long]1024
            $cachedConstants['LIBXML_NONET'] = [long]2048
            $cachedConstants['LIBXML_NSCLEAN'] = [long]8192
            $cachedConstants['LIBXML_NOCDATA'] = [long]16384
            $cachedConstants['LIBXML_COMPACT'] = [long]65536
            $cachedConstants['LIBXML_PARSEHUGE'] = [long]524288
            $cachedConstants['LIBXML_BIGLINES'] = [long]4194304
            $cachedConstants['LIBXML_NOXMLDECL'] = [long]2
            $cachedConstants['LIBXML_NOEMPTYTAG'] = [long]4
            $cachedConstants['LIBXML_SCHEMA_CREATE'] = [long]1
            $cachedConstants['LIBXML_HTML_NOIMPLIED'] = [long]8192
            $cachedConstants['LIBXML_HTML_NODEFDTD'] = [long]4
            $cachedConstants['LIBXML_ERR_NONE'] = [long]0
            $cachedConstants['LIBXML_ERR_WARNING'] = [long]1
            $cachedConstants['LIBXML_ERR_ERROR'] = [long]2
            $cachedConstants['LIBXML_ERR_FATAL'] = [long]3
            $cachedConstants['SQLITE3_ASSOC'] = [long]1
            $cachedConstants['SQLITE3_NUM'] = [long]2
            $cachedConstants['SQLITE3_BOTH'] = [long]3
            $cachedConstants['SQLITE3_INTEGER'] = [long]1
            $cachedConstants['SQLITE3_FLOAT'] = [long]2
            $cachedConstants['SQLITE3_TEXT'] = [long]3
            $cachedConstants['SQLITE3_BLOB'] = [long]4
            $cachedConstants['SQLITE3_NULL'] = [long]5
            $cachedConstants['SQLITE3_OPEN_READONLY'] = [long]1
            $cachedConstants['SQLITE3_OPEN_READWRITE'] = [long]2
            $cachedConstants['SQLITE3_OPEN_CREATE'] = [long]4
            $cachedConstants['SQLITE3_DETERMINISTIC'] = [long]2048
            $cachedConstants['XML_ERROR_NONE'] = [long]0
            $cachedConstants['XML_ERROR_NO_MEMORY'] = [long]1
            $cachedConstants['XML_ERROR_SYNTAX'] = [long]2
            $cachedConstants['XML_ERROR_NO_ELEMENTS'] = [long]3
            $cachedConstants['XML_ERROR_INVALID_TOKEN'] = [long]4
            $cachedConstants['XML_ERROR_UNCLOSED_TOKEN'] = [long]5
            $cachedConstants['XML_ERROR_PARTIAL_CHAR'] = [long]6
            $cachedConstants['XML_ERROR_TAG_MISMATCH'] = [long]7
            $cachedConstants['XML_ERROR_DUPLICATE_ATTRIBUTE'] = [long]8
            $cachedConstants['XML_ERROR_JUNK_AFTER_DOC_ELEMENT'] = [long]9
            $cachedConstants['XML_ERROR_PARAM_ENTITY_REF'] = [long]10
            $cachedConstants['XML_ERROR_UNDEFINED_ENTITY'] = [long]11
            $cachedConstants['XML_ERROR_RECURSIVE_ENTITY_REF'] = [long]12
            $cachedConstants['XML_ERROR_ASYNC_ENTITY'] = [long]13
            $cachedConstants['XML_ERROR_BAD_CHAR_REF'] = [long]14
            $cachedConstants['XML_ERROR_BINARY_ENTITY_REF'] = [long]15
            $cachedConstants['XML_ERROR_ATTRIBUTE_EXTERNAL_ENTITY_REF'] = [long]16
            $cachedConstants['XML_ERROR_MISPLACED_XML_PI'] = [long]17
            $cachedConstants['XML_ERROR_UNKNOWN_ENCODING'] = [long]18
            $cachedConstants['XML_ERROR_INCORRECT_ENCODING'] = [long]19
            $cachedConstants['XML_ERROR_UNCLOSED_CDATA_SECTION'] = [long]20
            $cachedConstants['XML_ERROR_EXTERNAL_ENTITY_HANDLING'] = [long]21
            $cachedConstants['XML_OPTION_CASE_FOLDING'] = [long]1
            $cachedConstants['XML_OPTION_TARGET_ENCODING'] = [long]2
            $cachedConstants['XML_OPTION_SKIP_TAGSTART'] = [long]3
            $cachedConstants['XML_OPTION_SKIP_WHITE'] = [long]4
            $cachedConstants['XML_OPTION_PARSE_HUGE'] = [long]5
            $cachedConstants['XML_SAX_IMPL'] = 'libxml'
            $cachedConstants['INFO_GENERAL'] = [long]1
            $cachedConstants['INFO_CREDITS'] = [long]2
            $cachedConstants['INFO_CONFIGURATION'] = [long]4
            $cachedConstants['INFO_MODULES'] = [long]8
            $cachedConstants['INFO_ENVIRONMENT'] = [long]16
            $cachedConstants['INFO_VARIABLES'] = [long]32
            $cachedConstants['INFO_LICENSE'] = [long]64
            $cachedConstants['INFO_ALL'] = [long]-1
            $cachedConstants['FORCE_GZIP'] = [long]31
            $cachedConstants['FORCE_DEFLATE'] = [long]15
            $cachedConstants['ZLIB_ENCODING_RAW'] = [long]-15
            $cachedConstants['ZLIB_ENCODING_GZIP'] = [long]31
            $cachedConstants['ZLIB_ENCODING_DEFLATE'] = [long]15
            $cachedConstants['ZLIB_NO_FLUSH'] = [long]0
            $cachedConstants['ZLIB_PARTIAL_FLUSH'] = [long]1
            $cachedConstants['ZLIB_SYNC_FLUSH'] = [long]2
            $cachedConstants['ZLIB_FULL_FLUSH'] = [long]3
            $cachedConstants['ZLIB_BLOCK'] = [long]5
            $cachedConstants['ZLIB_FINISH'] = [long]4
            $cachedConstants['ZLIB_FILTERED'] = [long]1
            $cachedConstants['ZLIB_HUFFMAN_ONLY'] = [long]2
            $cachedConstants['ZLIB_RLE'] = [long]3
            $cachedConstants['ZLIB_FIXED'] = [long]4
            $cachedConstants['ZLIB_DEFAULT_STRATEGY'] = [long]0
            $cachedConstants['ZLIB_VERSION'] = '1.3.2'
            $cachedConstants['ZLIB_VERNUM'] = [long]4896
            $cachedConstants['ZLIB_OK'] = [long]0
            $cachedConstants['ZLIB_STREAM_END'] = [long]1
            $cachedConstants['ZLIB_NEED_DICT'] = [long]2
            $cachedConstants['ZLIB_ERRNO'] = [long]-1
            $cachedConstants['ZLIB_STREAM_ERROR'] = [long]-2
            $cachedConstants['ZLIB_DATA_ERROR'] = [long]-3
            $cachedConstants['ZLIB_MEM_ERROR'] = [long]-4
            $cachedConstants['ZLIB_BUF_ERROR'] = [long]-5
            $cachedConstants['ZLIB_VERSION_ERROR'] = [long]-6
            # ext/gmp constants (PHP 8.5.12)
            $cachedConstants['GMP_ROUND_ZERO'] = [long]0
            $cachedConstants['GMP_ROUND_PLUSINF'] = [long]1
            $cachedConstants['GMP_ROUND_MINUSINF'] = [long]2
            $cachedConstants['GMP_MPIR_VERSION'] = '3.0.0'
            $cachedConstants['GMP_VERSION'] = '6.0.0'
            $cachedConstants['GMP_MSW_FIRST'] = [long]1
            $cachedConstants['GMP_LSW_FIRST'] = [long]2
            $cachedConstants['GMP_LITTLE_ENDIAN'] = [long]4
            $cachedConstants['GMP_BIG_ENDIAN'] = [long]8
            $cachedConstants['GMP_NATIVE_ENDIAN'] = [long]16
            # The compatibility target (see docs/COMPAT_TARGET.md).
            $cachedConstants['PHP_VERSION'] = '8.5.12'
            $cachedConstants['PHP_BUILD_DATE'] = 'Oct 26 2026 09:50:37'
            $cachedConstants['PHP_MAJOR_VERSION'] = [long]8
            $cachedConstants['PHP_MINOR_VERSION'] = [long]5
            $cachedConstants['PHP_RELEASE_VERSION'] = [long]12
            $cachedConstants['PHP_VERSION_ID'] = [long]80512
            $cachedConstants['PHP_OS'] = 'WINNT'
            $cachedConstants['PHP_OS_FAMILY'] = 'Windows'
            $cachedConstants['PHP_WINDOWS_VERSION_MAJOR'] = [long][Environment]::OSVersion.Version.Major
            $cachedConstants['PHP_WINDOWS_VERSION_MINOR'] = [long][Environment]::OSVersion.Version.Minor
            $cachedConstants['PHP_WINDOWS_VERSION_BUILD'] = [long][Environment]::OSVersion.Version.Build
            $cachedConstants['DIRECTORY_SEPARATOR'] = '\'
            $cachedConstants['PATH_SEPARATOR'] = ';'
            $cachedConstants['PHP_MAXPATHLEN'] = if ([IO.Path]::PathSeparator -ceq ';') { [long]2048 } else { [long]4096 }
            $cachedConstants['PHP_SAPI'] = 'cli'
            $cachedConstants['SEEK_SET'] = [long]0
            $cachedConstants['SEEK_CUR'] = [long]1
            $cachedConstants['SEEK_END'] = [long]2
            $cachedConstants['GLOB_ERR'] = [long]1
            $cachedConstants['GLOB_MARK'] = [long]2
            $cachedConstants['GLOB_NOSORT'] = [long]4
            $cachedConstants['GLOB_NOCHECK'] = [long]16
            $cachedConstants['GLOB_NOESCAPE'] = [long]64
            $cachedConstants['GLOB_BRACE'] = [long]1024
            $cachedConstants['GLOB_ONLYDIR'] = [long]8192
            $cachedConstants['STR_PAD_RIGHT'] = [long]1
            $cachedConstants['STR_PAD_LEFT'] = [long]0
            $cachedConstants['STR_PAD_BOTH'] = [long]2
            $cachedConstants['ARRAY_FILTER_USE_KEY'] = [long]2
            $cachedConstants['ARRAY_FILTER_USE_BOTH'] = [long]1
            $cachedConstants['CASE_LOWER'] = [long]0
            $cachedConstants['CASE_UPPER'] = [long]1
            $cachedConstants['SORT_REGULAR'] = [long]0
            $cachedConstants['SORT_NUMERIC'] = [long]1
            $cachedConstants['SORT_STRING'] = [long]2
            $cachedConstants['SORT_DESC'] = [long]3
            $cachedConstants['SORT_ASC'] = [long]4
            $cachedConstants['SORT_LOCALE_STRING'] = [long]5
            $cachedConstants['SORT_NATURAL'] = [long]6
            $cachedConstants['SORT_FLAG_CASE'] = [long]8
            $cachedConstants['ENT_COMPAT'] = [long]2
            $cachedConstants['ENT_QUOTES'] = [long]3
            $cachedConstants['ENT_NOQUOTES'] = [long]0
            $cachedConstants['ENT_IGNORE'] = [long]4
            $cachedConstants['ENT_SUBSTITUTE'] = [long]8
            $cachedConstants['ENT_DISALLOWED'] = [long]128
            $cachedConstants['ENT_HTML401'] = [long]0
            $cachedConstants['ENT_XML1'] = [long]16
            $cachedConstants['ENT_XHTML'] = [long]32
            $cachedConstants['ENT_HTML5'] = [long]48
            $cachedConstants['PREG_PATTERN_ORDER'] = [long]1
            $cachedConstants['PREG_SET_ORDER'] = [long]2
            $cachedConstants['PREG_OFFSET_CAPTURE'] = [long]256
            $cachedConstants['PREG_UNMATCHED_AS_NULL'] = [long]512
            $cachedConstants['PREG_SPLIT_NO_EMPTY'] = [long]1
            $cachedConstants['PREG_SPLIT_DELIM_CAPTURE'] = [long]2
            $cachedConstants['PREG_SPLIT_OFFSET_CAPTURE'] = [long]4
            $cachedConstants['PREG_GREP_INVERT'] = [long]1
            $cachedConstants['PREG_NO_ERROR'] = [long]0
            $cachedConstants['PREG_INTERNAL_ERROR'] = [long]1
            $cachedConstants['PREG_BACKTRACK_LIMIT_ERROR'] = [long]2
            $cachedConstants['PREG_RECURSION_LIMIT_ERROR'] = [long]3
            $cachedConstants['PREG_BAD_UTF8_ERROR'] = [long]4
            $cachedConstants['PREG_BAD_UTF8_OFFSET_ERROR'] = [long]5
            $cachedConstants['PREG_JIT_STACKLIMIT_ERROR'] = [long]6
            $cachedConstants['PCRE_VERSION'] = (To-PhpBytes '10.44 2024-06-07')
            $cachedConstants['PCRE_VERSION_MAJOR'] = [long]10
            $cachedConstants['PCRE_VERSION_MINOR'] = [long]44
            $cachedConstants['PCRE_JIT_SUPPORT'] = $true
            $cachedConstants['PHP_OUTPUT_HANDLER_START'] = [long]1
            $cachedConstants['PHP_OUTPUT_HANDLER_WRITE'] = [long]0
            $cachedConstants['PHP_OUTPUT_HANDLER_CLEAN'] = [long]2
            $cachedConstants['PHP_OUTPUT_HANDLER_FLUSH'] = [long]4
            $cachedConstants['PHP_OUTPUT_HANDLER_FINAL'] = [long]8
            $cachedConstants['PHP_OUTPUT_HANDLER_CONT'] = [long]0
            $cachedConstants['PHP_OUTPUT_HANDLER_END'] = [long]8
            $cachedConstants['PHP_OUTPUT_HANDLER_CLEANABLE'] = [long]16
            $cachedConstants['PHP_OUTPUT_HANDLER_FLUSHABLE'] = [long]32
            $cachedConstants['PHP_OUTPUT_HANDLER_REMOVABLE'] = [long]64
            $cachedConstants['PHP_OUTPUT_HANDLER_STDFLAGS'] = [long]112
            $cachedConstants['PHP_OUTPUT_HANDLER_STARTED'] = [long]4096
            $cachedConstants['PHP_OUTPUT_HANDLER_DISABLED'] = [long]8192
            $cachedConstants['PHP_OUTPUT_HANDLER_PROCESSED'] = [long]16384
            $cachedConstants['DEBUG_BACKTRACE_PROVIDE_OBJECT'] = [long]1
            $cachedConstants['DEBUG_BACKTRACE_IGNORE_ARGS'] = [long]2
            $cachedConstants['LC_ALL'] = [long]0
            $cachedConstants['LC_COLLATE'] = [long]1
            $cachedConstants['LC_CTYPE'] = [long]2
            $cachedConstants['LC_MONETARY'] = [long]3
            $cachedConstants['LC_NUMERIC'] = [long]4
            $cachedConstants['LC_TIME'] = [long]5
            $cachedConstants['LC_MESSAGES'] = [long]6
            $cachedConstants['JSON_HEX_TAG'] = [long]1
            $cachedConstants['JSON_HEX_AMP'] = [long]2
            $cachedConstants['JSON_HEX_APOS'] = [long]4
            $cachedConstants['JSON_HEX_QUOT'] = [long]8
            $cachedConstants['JSON_FORCE_OBJECT'] = [long]16
            $cachedConstants['JSON_NUMERIC_CHECK'] = [long]32
            $cachedConstants['JSON_UNESCAPED_SLASHES'] = [long]64
            $cachedConstants['JSON_PRETTY_PRINT'] = [long]128
            $cachedConstants['JSON_UNESCAPED_UNICODE'] = [long]256
            $cachedConstants['JSON_PARTIAL_OUTPUT_ON_ERROR'] = [long]512
            $cachedConstants['JSON_PRESERVE_ZERO_FRACTION'] = [long]1024
            $cachedConstants['JSON_UNESCAPED_LINE_TERMINATORS'] = [long]2048
            $cachedConstants['JSON_OBJECT_AS_ARRAY'] = [long]1
            $cachedConstants['JSON_BIGINT_AS_STRING'] = [long]2
            $cachedConstants['JSON_INVALID_UTF8_IGNORE'] = [long]1048576
            $cachedConstants['JSON_INVALID_UTF8_SUBSTITUTE'] = [long]2097152
            $cachedConstants['JSON_ERROR_NONE'] = [long]0
            $cachedConstants['JSON_ERROR_DEPTH'] = [long]1
            $cachedConstants['JSON_ERROR_STATE_MISMATCH'] = [long]2
            $cachedConstants['JSON_ERROR_CTRL_CHAR'] = [long]3
            $cachedConstants['JSON_ERROR_SYNTAX'] = [long]4
            $cachedConstants['JSON_ERROR_UTF8'] = [long]5
            $cachedConstants['JSON_ERROR_RECURSION'] = [long]6
            $cachedConstants['JSON_ERROR_INF_OR_NAN'] = [long]7
            $cachedConstants['JSON_ERROR_UNSUPPORTED_TYPE'] = [long]8
            $cachedConstants['JSON_ERROR_INVALID_PROPERTY_NAME'] = [long]9
            $cachedConstants['JSON_ERROR_UTF16'] = [long]10
            $cachedConstants['JSON_ERROR_NON_BACKED_ENUM'] = [long]11
            $cachedConstants['JSON_THROW_ON_ERROR'] = [long]4194304
            $cachedConstants['INI_SCANNER_NORMAL'] = [long]0
            $cachedConstants['INI_SCANNER_RAW'] = [long]1
            $cachedConstants['INI_SCANNER_TYPED'] = [long]2
            $cachedConstants['INI_USER'] = [long]1
            $cachedConstants['INI_PERDIR'] = [long]2
            $cachedConstants['INI_SYSTEM'] = [long]4
            $cachedConstants['INI_ALL'] = [long]7
            $cachedConstants['ASSERT_ACTIVE'] = [long]1
            $cachedConstants['ASSERT_CALLBACK'] = [long]2
            $cachedConstants['ASSERT_BAIL'] = [long]3
            $cachedConstants['CAL_GREGORIAN'] = [long]0
            $cachedConstants['CAL_JULIAN'] = [long]1
            $cachedConstants['CAL_JEWISH'] = [long]2
            $cachedConstants['CAL_FRENCH'] = [long]3
            $cachedConstants['CAL_NUM_CALS'] = [long]4
            $cachedConstants['CAL_DOW_DAYNO'] = [long]0
            $cachedConstants['CAL_DOW_LONG'] = [long]1
            $cachedConstants['CAL_DOW_SHORT'] = [long]2
            $cachedConstants['CAL_MONTH_GREGORIAN_SHORT'] = [long]0
            $cachedConstants['CAL_MONTH_GREGORIAN_LONG'] = [long]1
            $cachedConstants['CAL_MONTH_JULIAN_SHORT'] = [long]2
            $cachedConstants['CAL_MONTH_JULIAN_LONG'] = [long]3
            $cachedConstants['CAL_MONTH_JEWISH'] = [long]4
            $cachedConstants['CAL_MONTH_FRENCH'] = [long]5
            $cachedConstants['CAL_EASTER_DEFAULT'] = [long]0
            $cachedConstants['CAL_EASTER_ROMAN'] = [long]1
            $cachedConstants['CAL_EASTER_ALWAYS_GREGORIAN'] = [long]2
            $cachedConstants['CAL_EASTER_ALWAYS_JULIAN'] = [long]3
            $cachedConstants['CAL_JEWISH_ADD_ALAFIM_GERESH'] = [long]2
            $cachedConstants['CAL_JEWISH_ADD_ALAFIM'] = [long]4
            $cachedConstants['CAL_JEWISH_ADD_GERESHAYIM'] = [long]8
            $cachedConstants['ASSERT_WARNING'] = [long]4
            $cachedConstants['ASSERT_QUIET_EVAL'] = [long]5
            $cachedConstants['ASSERT_EXCEPTION'] = [long]6
            $cachedConstants['TOKEN_PARSE'] = [long]1
            $cachedConstants['T_LNUMBER'] = [long]260
            $cachedConstants['T_DNUMBER'] = [long]261
            $cachedConstants['T_STRING'] = [long]262
            $cachedConstants['T_NAME_FULLY_QUALIFIED'] = [long]263
            $cachedConstants['T_NAME_RELATIVE'] = [long]264
            $cachedConstants['T_NAME_QUALIFIED'] = [long]265
            $cachedConstants['T_VARIABLE'] = [long]266
            $cachedConstants['T_INLINE_HTML'] = [long]267
            $cachedConstants['T_ENCAPSED_AND_WHITESPACE'] = [long]268
            $cachedConstants['T_CONSTANT_ENCAPSED_STRING'] = [long]269
            $cachedConstants['T_STRING_VARNAME'] = [long]270
            $cachedConstants['T_NUM_STRING'] = [long]271
            $cachedConstants['T_INCLUDE'] = [long]272
            $cachedConstants['T_INCLUDE_ONCE'] = [long]273
            $cachedConstants['T_EVAL'] = [long]274
            $cachedConstants['T_REQUIRE'] = [long]275
            $cachedConstants['T_REQUIRE_ONCE'] = [long]276
            $cachedConstants['T_LOGICAL_OR'] = [long]277
            $cachedConstants['T_LOGICAL_XOR'] = [long]278
            $cachedConstants['T_LOGICAL_AND'] = [long]279
            $cachedConstants['T_PRINT'] = [long]280
            $cachedConstants['T_YIELD'] = [long]281
            $cachedConstants['T_YIELD_FROM'] = [long]282
            $cachedConstants['T_INSTANCEOF'] = [long]283
            $cachedConstants['T_NEW'] = [long]284
            $cachedConstants['T_CLONE'] = [long]285
            $cachedConstants['T_EXIT'] = [long]286
            $cachedConstants['T_IF'] = [long]287
            $cachedConstants['T_ELSEIF'] = [long]288
            $cachedConstants['T_ELSE'] = [long]289
            $cachedConstants['T_ENDIF'] = [long]290
            $cachedConstants['T_ECHO'] = [long]291
            $cachedConstants['T_DO'] = [long]292
            $cachedConstants['T_WHILE'] = [long]293
            $cachedConstants['T_ENDWHILE'] = [long]294
            $cachedConstants['T_FOR'] = [long]295
            $cachedConstants['T_ENDFOR'] = [long]296
            $cachedConstants['T_FOREACH'] = [long]297
            $cachedConstants['T_ENDFOREACH'] = [long]298
            $cachedConstants['T_DECLARE'] = [long]299
            $cachedConstants['T_ENDDECLARE'] = [long]300
            $cachedConstants['T_AS'] = [long]301
            $cachedConstants['T_SWITCH'] = [long]302
            $cachedConstants['T_ENDSWITCH'] = [long]303
            $cachedConstants['T_CASE'] = [long]304
            $cachedConstants['T_DEFAULT'] = [long]305
            $cachedConstants['T_MATCH'] = [long]306
            $cachedConstants['T_BREAK'] = [long]307
            $cachedConstants['T_CONTINUE'] = [long]308
            $cachedConstants['T_GOTO'] = [long]309
            $cachedConstants['T_FUNCTION'] = [long]310
            $cachedConstants['T_FN'] = [long]311
            $cachedConstants['T_CONST'] = [long]312
            $cachedConstants['T_RETURN'] = [long]313
            $cachedConstants['T_TRY'] = [long]314
            $cachedConstants['T_CATCH'] = [long]315
            $cachedConstants['T_FINALLY'] = [long]316
            $cachedConstants['T_THROW'] = [long]317
            $cachedConstants['T_USE'] = [long]318
            $cachedConstants['T_INSTEADOF'] = [long]319
            $cachedConstants['T_GLOBAL'] = [long]320
            $cachedConstants['T_STATIC'] = [long]321
            $cachedConstants['T_ABSTRACT'] = [long]322
            $cachedConstants['T_FINAL'] = [long]323
            $cachedConstants['T_PRIVATE'] = [long]324
            $cachedConstants['T_PROTECTED'] = [long]325
            $cachedConstants['T_PUBLIC'] = [long]326
            $cachedConstants['T_PRIVATE_SET'] = [long]327
            $cachedConstants['T_PROTECTED_SET'] = [long]328
            $cachedConstants['T_PUBLIC_SET'] = [long]329
            $cachedConstants['T_READONLY'] = [long]330
            $cachedConstants['T_VAR'] = [long]331
            $cachedConstants['T_UNSET'] = [long]332
            $cachedConstants['T_ISSET'] = [long]333
            $cachedConstants['T_EMPTY'] = [long]334
            $cachedConstants['T_HALT_COMPILER'] = [long]335
            $cachedConstants['T_CLASS'] = [long]336
            $cachedConstants['T_TRAIT'] = [long]337
            $cachedConstants['T_INTERFACE'] = [long]338
            $cachedConstants['T_ENUM'] = [long]339
            $cachedConstants['T_EXTENDS'] = [long]340
            $cachedConstants['T_IMPLEMENTS'] = [long]341
            $cachedConstants['T_NAMESPACE'] = [long]342
            $cachedConstants['T_LIST'] = [long]343
            $cachedConstants['T_ARRAY'] = [long]344
            $cachedConstants['T_CALLABLE'] = [long]345
            $cachedConstants['T_LINE'] = [long]346
            $cachedConstants['T_FILE'] = [long]347
            $cachedConstants['T_DIR'] = [long]348
            $cachedConstants['T_CLASS_C'] = [long]349
            $cachedConstants['T_TRAIT_C'] = [long]350
            $cachedConstants['T_METHOD_C'] = [long]351
            $cachedConstants['T_FUNC_C'] = [long]352
            $cachedConstants['T_PROPERTY_C'] = [long]353
            $cachedConstants['T_NS_C'] = [long]354
            $cachedConstants['T_ATTRIBUTE'] = [long]355
            $cachedConstants['T_PLUS_EQUAL'] = [long]356
            $cachedConstants['T_MINUS_EQUAL'] = [long]357
            $cachedConstants['T_MUL_EQUAL'] = [long]358
            $cachedConstants['T_DIV_EQUAL'] = [long]359
            $cachedConstants['T_CONCAT_EQUAL'] = [long]360
            $cachedConstants['T_MOD_EQUAL'] = [long]361
            $cachedConstants['T_AND_EQUAL'] = [long]362
            $cachedConstants['T_OR_EQUAL'] = [long]363
            $cachedConstants['T_XOR_EQUAL'] = [long]364
            $cachedConstants['T_SL_EQUAL'] = [long]365
            $cachedConstants['T_SR_EQUAL'] = [long]366
            $cachedConstants['T_COALESCE_EQUAL'] = [long]367
            $cachedConstants['T_BOOLEAN_OR'] = [long]368
            $cachedConstants['T_BOOLEAN_AND'] = [long]369
            $cachedConstants['T_IS_EQUAL'] = [long]370
            $cachedConstants['T_IS_NOT_EQUAL'] = [long]371
            $cachedConstants['T_IS_IDENTICAL'] = [long]372
            $cachedConstants['T_IS_NOT_IDENTICAL'] = [long]373
            $cachedConstants['T_IS_SMALLER_OR_EQUAL'] = [long]374
            $cachedConstants['T_IS_GREATER_OR_EQUAL'] = [long]375
            $cachedConstants['T_SPACESHIP'] = [long]376
            $cachedConstants['T_SL'] = [long]377
            $cachedConstants['T_SR'] = [long]378
            $cachedConstants['T_INC'] = [long]379
            $cachedConstants['T_DEC'] = [long]380
            $cachedConstants['T_INT_CAST'] = [long]381
            $cachedConstants['T_DOUBLE_CAST'] = [long]382
            $cachedConstants['T_STRING_CAST'] = [long]383
            $cachedConstants['T_ARRAY_CAST'] = [long]384
            $cachedConstants['T_OBJECT_CAST'] = [long]385
            $cachedConstants['T_BOOL_CAST'] = [long]386
            $cachedConstants['T_UNSET_CAST'] = [long]387
            $cachedConstants['T_VOID_CAST'] = [long]388
            $cachedConstants['T_OBJECT_OPERATOR'] = [long]389
            $cachedConstants['T_NULLSAFE_OBJECT_OPERATOR'] = [long]390
            $cachedConstants['T_DOUBLE_ARROW'] = [long]391
            $cachedConstants['T_COMMENT'] = [long]392
            $cachedConstants['T_DOC_COMMENT'] = [long]393
            $cachedConstants['T_OPEN_TAG'] = [long]394
            $cachedConstants['T_OPEN_TAG_WITH_ECHO'] = [long]395
            $cachedConstants['T_CLOSE_TAG'] = [long]396
            $cachedConstants['T_WHITESPACE'] = [long]397
            $cachedConstants['T_START_HEREDOC'] = [long]398
            $cachedConstants['T_END_HEREDOC'] = [long]399
            $cachedConstants['T_DOLLAR_OPEN_CURLY_BRACES'] = [long]400
            $cachedConstants['T_CURLY_OPEN'] = [long]401
            $cachedConstants['T_PAAMAYIM_NEKUDOTAYIM'] = [long]402
            $cachedConstants['T_DOUBLE_COLON'] = [long]402
            $cachedConstants['T_NS_SEPARATOR'] = [long]403
            $cachedConstants['T_ELLIPSIS'] = [long]404
            $cachedConstants['T_COALESCE'] = [long]405
            $cachedConstants['T_POW'] = [long]406
            $cachedConstants['T_POW_EQUAL'] = [long]407
            $cachedConstants['T_PIPE'] = [long]408
            $cachedConstants['T_AMPERSAND_FOLLOWED_BY_VAR_OR_VARARG'] = [long]409
            $cachedConstants['T_AMPERSAND_NOT_FOLLOWED_BY_VAR_OR_VARARG'] = [long]410
            $cachedConstants['T_BAD_CHARACTER'] = [long]411
            $cachedConstants['HASH_HMAC'] = [long]1
            $cachedConstants['PHP_SESSION_DISABLED'] = [long]0
            $cachedConstants['PHP_SESSION_NONE'] = [long]1
            $cachedConstants['PHP_SESSION_ACTIVE'] = [long]2
            $cachedConstants['PATHINFO_DIRNAME'] = [long]1
            $cachedConstants['PATHINFO_BASENAME'] = [long]2
            $cachedConstants['PATHINFO_EXTENSION'] = [long]4
            $cachedConstants['PATHINFO_FILENAME'] = [long]8
            $cachedConstants['PATHINFO_ALL'] = [long]15
            $cachedConstants['READLINE_LIB'] = 'readline'
            $cachedConstants['MB_CASE_UPPER'] = [long]0
            $cachedConstants['MB_CASE_LOWER'] = [long]1
            $cachedConstants['MB_CASE_TITLE'] = [long]2
            $cachedConstants['MB_CASE_FOLD'] = [long]3
            $cachedConstants['MB_CASE_UPPER_SIMPLE'] = [long]4
            $cachedConstants['MB_CASE_LOWER_SIMPLE'] = [long]5
            $cachedConstants['MB_CASE_TITLE_SIMPLE'] = [long]6
            $cachedConstants['MB_CASE_FOLD_SIMPLE'] = [long]7
            $cachedConstants['MB_ONIGURUMA_VERSION'] = '6.9.9'
            $cachedConstants['EXIF_USE_MBSTRING'] = [long]1
            $cachedConstants['IMAGETYPE_GIF'] = [long]1
            $cachedConstants['IMAGETYPE_JPEG'] = [long]2
            $cachedConstants['IMAGETYPE_PNG'] = [long]3
            $cachedConstants['IMAGETYPE_SWF'] = [long]4
            $cachedConstants['IMAGETYPE_PSD'] = [long]5
            $cachedConstants['IMAGETYPE_BMP'] = [long]6
            $cachedConstants['IMAGETYPE_TIFF_II'] = [long]7
            $cachedConstants['IMAGETYPE_TIFF_MM'] = [long]8
            $cachedConstants['IMAGETYPE_JPC'] = [long]9
            $cachedConstants['IMAGETYPE_JPEG2000'] = [long]9
            $cachedConstants['IMAGETYPE_JP2'] = [long]10
            $cachedConstants['IMAGETYPE_JPX'] = [long]11
            $cachedConstants['IMAGETYPE_JB2'] = [long]12
            $cachedConstants['IMAGETYPE_SWC'] = [long]13
            $cachedConstants['IMAGETYPE_IFF'] = [long]14
            $cachedConstants['IMAGETYPE_WBMP'] = [long]15
            $cachedConstants['IMAGETYPE_XBM'] = [long]16
            $cachedConstants['IMAGETYPE_ICO'] = [long]17
            $cachedConstants['IMAGETYPE_WEBP'] = [long]18
            $cachedConstants['IMAGETYPE_AVIF'] = [long]19
            $cachedConstants['IMAGETYPE_HEIF'] = [long]20
            $cachedConstants['FILEINFO_NONE'] = [long]0
            $cachedConstants['FILEINFO_SYMLINK'] = [long]2
            $cachedConstants['FILEINFO_COMPRESS'] = [long]4
            $cachedConstants['FILEINFO_DEVICES'] = [long]8
            $cachedConstants['FILEINFO_MIME_TYPE'] = [long]16
            $cachedConstants['FILEINFO_CONTINUE'] = [long]32
            $cachedConstants['FILEINFO_PRESERVE_ATIME'] = [long]128
            $cachedConstants['FILEINFO_RAW'] = [long]256
            $cachedConstants['FILEINFO_MIME_ENCODING'] = [long]1024
            $cachedConstants['FILEINFO_MIME'] = [long]1040
            $cachedConstants['FILEINFO_APPLE'] = [long]2048
            $cachedConstants['MSG_IPC_NOWAIT'] = [long]1
            $cachedConstants['MSG_EAGAIN'] = [long]11
            $cachedConstants['MSG_ENOMSG'] = [long]42
            $cachedConstants['MSG_NOERROR'] = [long]2
            $cachedConstants['MSG_EXCEPT'] = [long]4
            $cachedConstants['FILEINFO_EXTENSION'] = [long]16777216
            $cachedConstants['POSIX_F_OK'] = [long]0
            $cachedConstants['POSIX_X_OK'] = [long]1
            $cachedConstants['POSIX_W_OK'] = [long]2
            $cachedConstants['POSIX_R_OK'] = [long]4
            $cachedConstants['POSIX_S_IFREG'] = [long]32768
            $cachedConstants['POSIX_S_IFCHR'] = [long]8192
            $cachedConstants['POSIX_S_IFBLK'] = [long]24576
            $cachedConstants['POSIX_S_IFIFO'] = [long]4096
            $cachedConstants['POSIX_S_IFSOCK'] = [long]49152
            $cachedConstants['POSIX_RLIMIT_CPU'] = [long]0
            $cachedConstants['POSIX_RLIMIT_FSIZE'] = [long]1
            $cachedConstants['POSIX_RLIMIT_DATA'] = [long]2
            $cachedConstants['POSIX_RLIMIT_STACK'] = [long]3
            $cachedConstants['POSIX_RLIMIT_CORE'] = [long]4
            $cachedConstants['POSIX_RLIMIT_RSS'] = [long]5
            $cachedConstants['POSIX_RLIMIT_NPROC'] = [long]6
            $cachedConstants['POSIX_RLIMIT_NOFILE'] = [long]7
            $cachedConstants['POSIX_RLIMIT_MEMLOCK'] = [long]8
            $cachedConstants['POSIX_RLIMIT_AS'] = [long]9
            $cachedConstants['POSIX_RLIMIT_LOCKS'] = [long]10
            $cachedConstants['POSIX_RLIMIT_SIGPENDING'] = [long]11
            $cachedConstants['POSIX_RLIMIT_MSGQUEUE'] = [long]12
            $cachedConstants['POSIX_RLIMIT_NICE'] = [long]13
            $cachedConstants['POSIX_RLIMIT_RTPRIO'] = [long]14
            $cachedConstants['POSIX_RLIMIT_INFINITY'] = [long]-1
            $cachedConstants['POSIX_SC_ARG_MAX'] = [long]0
            $cachedConstants['POSIX_SC_CLK_TCK'] = [long]2
            $cachedConstants['POSIX_SC_OPEN_MAX'] = [long]4
            $cachedConstants['POSIX_SC_PAGESIZE'] = [long]30
            $cachedConstants['POSIX_SC_NPROCESSORS_CONF'] = [long]83
            $cachedConstants['POSIX_SC_NPROCESSORS_ONLN'] = [long]84
            $cachedConstants['POSIX_PC_LINK_MAX'] = [long]0
            $cachedConstants['POSIX_PC_MAX_CANON'] = [long]1
            $cachedConstants['POSIX_PC_MAX_INPUT'] = [long]2
            $cachedConstants['POSIX_PC_NAME_MAX'] = [long]3
            $cachedConstants['POSIX_PC_PATH_MAX'] = [long]4
            $cachedConstants['POSIX_PC_PIPE_BUF'] = [long]5
            $cachedConstants['POSIX_PC_CHOWN_RESTRICTED'] = [long]6
            $cachedConstants['POSIX_PC_NO_TRUNC'] = [long]7
            $cachedConstants['POSIX_PC_VDISABLE'] = [long]8
            $cachedConstants['POSIX_PC_SYMLINK_MAX'] = [long]19
            # ext/sockets & stream_socket constants (Windows PHP 8.5.12)
            $cachedConstants['AF_UNIX'] = [long]1
            $cachedConstants['AF_INET'] = [long]2
            $cachedConstants['AF_INET6'] = [long]23
            $cachedConstants['SOCK_STREAM'] = [long]1
            $cachedConstants['SOCK_DGRAM'] = [long]2
            $cachedConstants['SOCK_RAW'] = [long]3
            $cachedConstants['SOCK_SEQPACKET'] = [long]5
            $cachedConstants['SOCK_RDM'] = [long]4
            $cachedConstants['MSG_OOB'] = [long]1
            $cachedConstants['MSG_WAITALL'] = [long]8
            $cachedConstants['MSG_CTRUNC'] = [long]512
            $cachedConstants['MSG_TRUNC'] = [long]256
            $cachedConstants['MSG_PEEK'] = [long]2
            $cachedConstants['MSG_DONTROUTE'] = [long]4
            $cachedConstants['MSG_ERRQUEUE'] = [long]4096
            $cachedConstants['SO_DEBUG'] = [long]1
            $cachedConstants['SO_REUSEADDR'] = [long]4
            $cachedConstants['SO_KEEPALIVE'] = [long]8
            $cachedConstants['SO_DONTROUTE'] = [long]16
            $cachedConstants['SO_LINGER'] = [long]128
            $cachedConstants['SO_BROADCAST'] = [long]32
            $cachedConstants['SO_OOBINLINE'] = [long]256
            $cachedConstants['SO_SNDBUF'] = [long]4097
            $cachedConstants['SO_RCVBUF'] = [long]4098
            $cachedConstants['SO_SNDLOWAT'] = [long]4099
            $cachedConstants['SO_RCVLOWAT'] = [long]4100
            $cachedConstants['SO_SNDTIMEO'] = [long]4101
            $cachedConstants['SO_RCVTIMEO'] = [long]4102
            $cachedConstants['SO_TYPE'] = [long]4104
            $cachedConstants['SO_ERROR'] = [long]4103
            $cachedConstants['SOL_SOCKET'] = [long]65535
            $cachedConstants['SOMAXCONN'] = [long]2147483647
            $cachedConstants['SO_EXCLUSIVEADDRUSE'] = [long]-5
            $cachedConstants['TCP_NODELAY'] = [long]1
            $cachedConstants['TCP_KEEPALIVE'] = [long]3
            $cachedConstants['TCP_KEEPIDLE'] = [long]3
            $cachedConstants['TCP_KEEPINTVL'] = [long]17
            $cachedConstants['TCP_KEEPCNT'] = [long]16
            $cachedConstants['PHP_NORMAL_READ'] = [long]1
            $cachedConstants['PHP_BINARY_READ'] = [long]2
            $cachedConstants['MCAST_JOIN_GROUP'] = [long]41
            $cachedConstants['MCAST_LEAVE_GROUP'] = [long]42
            $cachedConstants['MCAST_BLOCK_SOURCE'] = [long]43
            $cachedConstants['MCAST_UNBLOCK_SOURCE'] = [long]44
            $cachedConstants['MCAST_JOIN_SOURCE_GROUP'] = [long]45
            $cachedConstants['MCAST_LEAVE_SOURCE_GROUP'] = [long]46
            $cachedConstants['IP_MULTICAST_IF'] = [long]9
            $cachedConstants['IP_MULTICAST_TTL'] = [long]10
            $cachedConstants['IP_MULTICAST_LOOP'] = [long]11
            $cachedConstants['IPV6_MULTICAST_IF'] = [long]9
            $cachedConstants['IPV6_MULTICAST_HOPS'] = [long]10
            $cachedConstants['IPV6_MULTICAST_LOOP'] = [long]11
            $cachedConstants['IPV6_V6ONLY'] = [long]27
            $cachedConstants['IPPROTO_IP'] = [long]0
            $cachedConstants['IPPROTO_IPV6'] = [long]41
            $cachedConstants['SOL_TCP'] = [long]6
            $cachedConstants['SOL_UDP'] = [long]17
            $cachedConstants['IPPROTO_ICMP'] = [long]1
            $cachedConstants['IPPROTO_ICMPV6'] = [long]58
            $cachedConstants['IPV6_UNICAST_HOPS'] = [long]4
            $cachedConstants['AI_PASSIVE'] = [long]1
            $cachedConstants['AI_CANONNAME'] = [long]2
            $cachedConstants['AI_NUMERICHOST'] = [long]4
            $cachedConstants['AI_V4MAPPED'] = [long]2048
            $cachedConstants['AI_ALL'] = [long]256
            $cachedConstants['AI_ADDRCONFIG'] = [long]1024
            $cachedConstants['AI_NUMERICSERV'] = [long]8
            $cachedConstants['IPV6_RECVPKTINFO'] = [long]19
            $cachedConstants['IPV6_PKTINFO'] = [long]19
            $cachedConstants['IPV6_RECVHOPLIMIT'] = [long]21
            $cachedConstants['IPV6_HOPLIMIT'] = [long]21
            $cachedConstants['IPV6_RECVTCLASS'] = [long]40
            $cachedConstants['IPV6_TCLASS'] = [long]39
            $cachedConstants['IP_MTU_DISCOVER'] = [long]71
            $cachedConstants['SHUT_RD'] = [long]0
            $cachedConstants['SHUT_WR'] = [long]1
            $cachedConstants['SHUT_RDWR'] = [long]2
            $cachedConstants['SOCKET_EPERM'] = [long]1
            $cachedConstants['SOCKET_ENOENT'] = [long]2
            $cachedConstants['SOCKET_EINTR'] = [long]10004
            $cachedConstants['SOCKET_EIO'] = [long]5
            $cachedConstants['SOCKET_ENXIO'] = [long]6
            $cachedConstants['SOCKET_E2BIG'] = [long]7
            $cachedConstants['SOCKET_EBADF'] = [long]10009
            $cachedConstants['SOCKET_EAGAIN'] = [long]10035
            $cachedConstants['SOCKET_ENOMEM'] = [long]12
            $cachedConstants['SOCKET_EACCES'] = [long]10013
            $cachedConstants['SOCKET_EFAULT'] = [long]10014
            $cachedConstants['SOCKET_EBUSY'] = [long]16
            $cachedConstants['SOCKET_EEXIST'] = [long]17
            $cachedConstants['SOCKET_EXDEV'] = [long]18
            $cachedConstants['SOCKET_ENODEV'] = [long]19
            $cachedConstants['SOCKET_ENOTDIR'] = [long]20
            $cachedConstants['SOCKET_EISDIR'] = [long]21
            $cachedConstants['SOCKET_EINVAL'] = [long]10022
            $cachedConstants['SOCKET_ENFILE'] = [long]23
            $cachedConstants['SOCKET_EMFILE'] = [long]10024
            $cachedConstants['SOCKET_ENOTTY'] = [long]25
            $cachedConstants['SOCKET_ENOSPC'] = [long]28
            $cachedConstants['SOCKET_ESPIPE'] = [long]29
            $cachedConstants['SOCKET_EROFS'] = [long]30
            $cachedConstants['SOCKET_EMLINK'] = [long]31
            $cachedConstants['SOCKET_EPIPE'] = [long]32
            $cachedConstants['SOCKET_ENAMETOOLONG'] = [long]10063
            $cachedConstants['SOCKET_ENOLCK'] = [long]39
            $cachedConstants['SOCKET_ENOSYS'] = [long]40
            $cachedConstants['SOCKET_ENOTEMPTY'] = [long]10066
            $cachedConstants['SOCKET_ELOOP'] = [long]10062
            $cachedConstants['SOCKET_EWOULDBLOCK'] = [long]10035
            $cachedConstants['SOCKET_ENOMSG'] = [long]122
            $cachedConstants['SOCKET_EIDRM'] = [long]111
            $cachedConstants['SOCKET_ENOSTR'] = [long]125
            $cachedConstants['SOCKET_ENODATA'] = [long]120
            $cachedConstants['SOCKET_ETIME'] = [long]137
            $cachedConstants['SOCKET_ENOSR'] = [long]124
            $cachedConstants['SOCKET_EREMOTE'] = [long]10071
            $cachedConstants['SOCKET_ENOLINK'] = [long]121
            $cachedConstants['SOCKET_EPROTO'] = [long]134
            $cachedConstants['SOCKET_EBADMSG'] = [long]104
            $cachedConstants['SOCKET_EUSERS'] = [long]10068
            $cachedConstants['SOCKET_ENOTSOCK'] = [long]10038
            $cachedConstants['SOCKET_EDESTADDRREQ'] = [long]10039
            $cachedConstants['SOCKET_EMSGSIZE'] = [long]10040
            $cachedConstants['SOCKET_EPROTOTYPE'] = [long]10041
            $cachedConstants['SOCKET_ENOPROTOOPT'] = [long]10042
            $cachedConstants['SOCKET_EPROTONOSUPPORT'] = [long]10043
            $cachedConstants['SOCKET_ESOCKTNOSUPPORT'] = [long]10044
            $cachedConstants['SOCKET_EOPNOTSUPP'] = [long]10045
            $cachedConstants['SOCKET_EPFNOSUPPORT'] = [long]10046
            $cachedConstants['SOCKET_EAFNOSUPPORT'] = [long]10047
            $cachedConstants['SOCKET_EADDRINUSE'] = [long]10048
            $cachedConstants['SOCKET_EADDRNOTAVAIL'] = [long]10049
            $cachedConstants['SOCKET_ENETDOWN'] = [long]10050
            $cachedConstants['SOCKET_ENETUNREACH'] = [long]10051
            $cachedConstants['SOCKET_ENETRESET'] = [long]10052
            $cachedConstants['SOCKET_ECONNABORTED'] = [long]10053
            $cachedConstants['SOCKET_ECONNRESET'] = [long]10054
            $cachedConstants['SOCKET_ENOBUFS'] = [long]10055
            $cachedConstants['SOCKET_EISCONN'] = [long]10056
            $cachedConstants['SOCKET_ENOTCONN'] = [long]10057
            $cachedConstants['SOCKET_ESHUTDOWN'] = [long]10058
            $cachedConstants['SOCKET_ETOOMANYREFS'] = [long]10059
            $cachedConstants['SOCKET_ETIMEDOUT'] = [long]10060
            $cachedConstants['SOCKET_ECONNREFUSED'] = [long]10061
            $cachedConstants['SOCKET_EHOSTDOWN'] = [long]10064
            $cachedConstants['SOCKET_EHOSTUNREACH'] = [long]10065
            $cachedConstants['SOCKET_EALREADY'] = [long]10037
            $cachedConstants['SOCKET_EINPROGRESS'] = [long]10036
            $cachedConstants['SOCKET_EDQUOT'] = [long]10069
            $cachedConstants['SOCKET_ESTALE'] = [long]10070
            $cachedConstants['SOCKET_EDISCON'] = [long]10101
            $cachedConstants['SOCKET_SYSNOTREADY'] = [long]10091
            $cachedConstants['SOCKET_VERNOTSUPPORTED'] = [long]10092
            $cachedConstants['SOCKET_NOTINITIALISED'] = [long]10093
            $cachedConstants['SOCKET_HOST_NOT_FOUND'] = [long]11001
            $cachedConstants['SOCKET_TRY_AGAIN'] = [long]11002
            $cachedConstants['SOCKET_NO_RECOVERY'] = [long]11003
            $cachedConstants['SOCKET_NO_DATA'] = [long]11004
            $cachedConstants['SOCKET_NO_ADDRESS'] = [long]11004
            $cachedConstants['STREAM_SERVER_BIND'] = [long]4
            $cachedConstants['STREAM_SERVER_LISTEN'] = [long]8
            $cachedConstants['STREAM_PF_INET'] = [long]2
            $cachedConstants['STREAM_PF_INET6'] = [long]23
            $cachedConstants['STREAM_PF_UNIX'] = [long]1
            $cachedConstants['STREAM_SOCK_STREAM'] = [long]1
            $cachedConstants['STREAM_SOCK_DGRAM'] = [long]2
            $cachedConstants['STREAM_SOCK_RAW'] = [long]3
            $cachedConstants['STREAM_SOCK_SEQPACKET'] = [long]5
            $cachedConstants['STREAM_SOCK_RDM'] = [long]4
            $cachedConstants['STREAM_IPPROTO_IP'] = [long]0
            $cachedConstants['STREAM_IPPROTO_TCP'] = [long]6
            $cachedConstants['STREAM_IPPROTO_UDP'] = [long]17
            $cachedConstants['STREAM_IPPROTO_ICMP'] = [long]1
            $cachedConstants['STREAM_IPPROTO_RAW'] = [long]255
            # ext/tidy constants (Windows PHP 8.5.12 - 161 constants)
            $cachedConstants['TIDY_NODETYPE_ROOT'] = [long]0
            $cachedConstants['TIDY_NODETYPE_DOCTYPE'] = [long]1
            $cachedConstants['TIDY_NODETYPE_COMMENT'] = [long]2
            $cachedConstants['TIDY_NODETYPE_PROCINS'] = [long]3
            $cachedConstants['TIDY_NODETYPE_TEXT'] = [long]4
            $cachedConstants['TIDY_NODETYPE_START'] = [long]5
            $cachedConstants['TIDY_NODETYPE_END'] = [long]6
            $cachedConstants['TIDY_NODETYPE_STARTEND'] = [long]7
            $cachedConstants['TIDY_NODETYPE_CDATA'] = [long]8
            $cachedConstants['TIDY_NODETYPE_SECTION'] = [long]9
            $cachedConstants['TIDY_NODETYPE_ASP'] = [long]10
            $cachedConstants['TIDY_NODETYPE_JSTE'] = [long]11
            $cachedConstants['TIDY_NODETYPE_PHP'] = [long]12
            $cachedConstants['TIDY_NODETYPE_XMLDECL'] = [long]13
            $cachedConstants['TIDY_TAG_UNKNOWN'] = [long]0
            $cachedConstants['TIDY_TAG_A'] = [long]1
            $cachedConstants['TIDY_TAG_ABBR'] = [long]2
            $cachedConstants['TIDY_TAG_ACRONYM'] = [long]3
            $cachedConstants['TIDY_TAG_ADDRESS'] = [long]4
            $cachedConstants['TIDY_TAG_ALIGN'] = [long]5
            $cachedConstants['TIDY_TAG_APPLET'] = [long]6
            $cachedConstants['TIDY_TAG_AREA'] = [long]7
            $cachedConstants['TIDY_TAG_B'] = [long]8
            $cachedConstants['TIDY_TAG_BASE'] = [long]9
            $cachedConstants['TIDY_TAG_BASEFONT'] = [long]10
            $cachedConstants['TIDY_TAG_BDO'] = [long]11
            $cachedConstants['TIDY_TAG_BGSOUND'] = [long]12
            $cachedConstants['TIDY_TAG_BIG'] = [long]13
            $cachedConstants['TIDY_TAG_BLINK'] = [long]14
            $cachedConstants['TIDY_TAG_BLOCKQUOTE'] = [long]15
            $cachedConstants['TIDY_TAG_BODY'] = [long]16
            $cachedConstants['TIDY_TAG_BR'] = [long]17
            $cachedConstants['TIDY_TAG_BUTTON'] = [long]18
            $cachedConstants['TIDY_TAG_CAPTION'] = [long]19
            $cachedConstants['TIDY_TAG_CENTER'] = [long]20
            $cachedConstants['TIDY_TAG_CITE'] = [long]21
            $cachedConstants['TIDY_TAG_CODE'] = [long]22
            $cachedConstants['TIDY_TAG_COL'] = [long]23
            $cachedConstants['TIDY_TAG_COLGROUP'] = [long]24
            $cachedConstants['TIDY_TAG_COMMENT'] = [long]25
            $cachedConstants['TIDY_TAG_DD'] = [long]26
            $cachedConstants['TIDY_TAG_DEL'] = [long]27
            $cachedConstants['TIDY_TAG_DFN'] = [long]28
            $cachedConstants['TIDY_TAG_DIR'] = [long]29
            $cachedConstants['TIDY_TAG_DIV'] = [long]30
            $cachedConstants['TIDY_TAG_DL'] = [long]31
            $cachedConstants['TIDY_TAG_DT'] = [long]32
            $cachedConstants['TIDY_TAG_EM'] = [long]33
            $cachedConstants['TIDY_TAG_EMBED'] = [long]34
            $cachedConstants['TIDY_TAG_FIELDSET'] = [long]35
            $cachedConstants['TIDY_TAG_FONT'] = [long]36
            $cachedConstants['TIDY_TAG_FORM'] = [long]37
            $cachedConstants['TIDY_TAG_FRAME'] = [long]38
            $cachedConstants['TIDY_TAG_FRAMESET'] = [long]39
            $cachedConstants['TIDY_TAG_H1'] = [long]40
            $cachedConstants['TIDY_TAG_H2'] = [long]41
            $cachedConstants['TIDY_TAG_H3'] = [long]42
            $cachedConstants['TIDY_TAG_H4'] = [long]43
            $cachedConstants['TIDY_TAG_H5'] = [long]44
            $cachedConstants['TIDY_TAG_H6'] = [long]45
            $cachedConstants['TIDY_TAG_HEAD'] = [long]46
            $cachedConstants['TIDY_TAG_HR'] = [long]47
            $cachedConstants['TIDY_TAG_HTML'] = [long]48
            $cachedConstants['TIDY_TAG_I'] = [long]49
            $cachedConstants['TIDY_TAG_IFRAME'] = [long]50
            $cachedConstants['TIDY_TAG_ILAYER'] = [long]51
            $cachedConstants['TIDY_TAG_IMG'] = [long]52
            $cachedConstants['TIDY_TAG_INPUT'] = [long]53
            $cachedConstants['TIDY_TAG_INS'] = [long]54
            $cachedConstants['TIDY_TAG_ISINDEX'] = [long]55
            $cachedConstants['TIDY_TAG_KBD'] = [long]56
            $cachedConstants['TIDY_TAG_KEYGEN'] = [long]57
            $cachedConstants['TIDY_TAG_LABEL'] = [long]58
            $cachedConstants['TIDY_TAG_LAYER'] = [long]59
            $cachedConstants['TIDY_TAG_LEGEND'] = [long]60
            $cachedConstants['TIDY_TAG_LI'] = [long]61
            $cachedConstants['TIDY_TAG_LINK'] = [long]62
            $cachedConstants['TIDY_TAG_LISTING'] = [long]63
            $cachedConstants['TIDY_TAG_MAP'] = [long]64
            $cachedConstants['TIDY_TAG_MARQUEE'] = [long]66
            $cachedConstants['TIDY_TAG_MENU'] = [long]67
            $cachedConstants['TIDY_TAG_META'] = [long]68
            $cachedConstants['TIDY_TAG_MULTICOL'] = [long]69
            $cachedConstants['TIDY_TAG_NOBR'] = [long]70
            $cachedConstants['TIDY_TAG_NOEMBED'] = [long]71
            $cachedConstants['TIDY_TAG_NOFRAMES'] = [long]72
            $cachedConstants['TIDY_TAG_NOLAYER'] = [long]73
            $cachedConstants['TIDY_TAG_NOSAVE'] = [long]74
            $cachedConstants['TIDY_TAG_NOSCRIPT'] = [long]75
            $cachedConstants['TIDY_TAG_OBJECT'] = [long]76
            $cachedConstants['TIDY_TAG_OL'] = [long]77
            $cachedConstants['TIDY_TAG_OPTGROUP'] = [long]78
            $cachedConstants['TIDY_TAG_OPTION'] = [long]79
            $cachedConstants['TIDY_TAG_P'] = [long]80
            $cachedConstants['TIDY_TAG_PARAM'] = [long]81
            $cachedConstants['TIDY_TAG_PLAINTEXT'] = [long]83
            $cachedConstants['TIDY_TAG_PRE'] = [long]84
            $cachedConstants['TIDY_TAG_Q'] = [long]85
            $cachedConstants['TIDY_TAG_RB'] = [long]86
            $cachedConstants['TIDY_TAG_RBC'] = [long]87
            $cachedConstants['TIDY_TAG_RP'] = [long]88
            $cachedConstants['TIDY_TAG_RT'] = [long]89
            $cachedConstants['TIDY_TAG_RTC'] = [long]90
            $cachedConstants['TIDY_TAG_RUBY'] = [long]91
            $cachedConstants['TIDY_TAG_S'] = [long]92
            $cachedConstants['TIDY_TAG_SAMP'] = [long]93
            $cachedConstants['TIDY_TAG_SCRIPT'] = [long]94
            $cachedConstants['TIDY_TAG_SELECT'] = [long]95
            $cachedConstants['TIDY_TAG_SERVER'] = [long]96
            $cachedConstants['TIDY_TAG_SERVLET'] = [long]97
            $cachedConstants['TIDY_TAG_SMALL'] = [long]98
            $cachedConstants['TIDY_TAG_SPACER'] = [long]99
            $cachedConstants['TIDY_TAG_SPAN'] = [long]100
            $cachedConstants['TIDY_TAG_STRIKE'] = [long]101
            $cachedConstants['TIDY_TAG_STRONG'] = [long]102
            $cachedConstants['TIDY_TAG_STYLE'] = [long]103
            $cachedConstants['TIDY_TAG_SUB'] = [long]104
            $cachedConstants['TIDY_TAG_SUP'] = [long]105
            $cachedConstants['TIDY_TAG_TABLE'] = [long]107
            $cachedConstants['TIDY_TAG_TBODY'] = [long]108
            $cachedConstants['TIDY_TAG_TD'] = [long]109
            $cachedConstants['TIDY_TAG_TEXTAREA'] = [long]110
            $cachedConstants['TIDY_TAG_TFOOT'] = [long]111
            $cachedConstants['TIDY_TAG_TH'] = [long]112
            $cachedConstants['TIDY_TAG_THEAD'] = [long]113
            $cachedConstants['TIDY_TAG_TITLE'] = [long]114
            $cachedConstants['TIDY_TAG_TR'] = [long]115
            $cachedConstants['TIDY_TAG_TT'] = [long]116
            $cachedConstants['TIDY_TAG_U'] = [long]117
            $cachedConstants['TIDY_TAG_UL'] = [long]118
            $cachedConstants['TIDY_TAG_VAR'] = [long]119
            $cachedConstants['TIDY_TAG_WBR'] = [long]120
            $cachedConstants['TIDY_TAG_XMP'] = [long]121
            $cachedConstants['TIDY_TAG_ARTICLE'] = [long]123
            $cachedConstants['TIDY_TAG_ASIDE'] = [long]124
            $cachedConstants['TIDY_TAG_AUDIO'] = [long]125
            $cachedConstants['TIDY_TAG_BDI'] = [long]126
            $cachedConstants['TIDY_TAG_CANVAS'] = [long]127
            $cachedConstants['TIDY_TAG_COMMAND'] = [long]128
            $cachedConstants['TIDY_TAG_DATALIST'] = [long]130
            $cachedConstants['TIDY_TAG_DETAILS'] = [long]131
            $cachedConstants['TIDY_TAG_DIALOG'] = [long]132
            $cachedConstants['TIDY_TAG_FIGCAPTION'] = [long]133
            $cachedConstants['TIDY_TAG_FIGURE'] = [long]134
            $cachedConstants['TIDY_TAG_FOOTER'] = [long]135
            $cachedConstants['TIDY_TAG_HEADER'] = [long]136
            $cachedConstants['TIDY_TAG_HGROUP'] = [long]137
            $cachedConstants['TIDY_TAG_MAIN'] = [long]138
            $cachedConstants['TIDY_TAG_MARK'] = [long]139
            $cachedConstants['TIDY_TAG_MENUITEM'] = [long]140
            $cachedConstants['TIDY_TAG_METER'] = [long]141
            $cachedConstants['TIDY_TAG_NAV'] = [long]142
            $cachedConstants['TIDY_TAG_OUTPUT'] = [long]143
            $cachedConstants['TIDY_TAG_PROGRESS'] = [long]144
            $cachedConstants['TIDY_TAG_SECTION'] = [long]145
            $cachedConstants['TIDY_TAG_SOURCE'] = [long]146
            $cachedConstants['TIDY_TAG_SUMMARY'] = [long]147
            $cachedConstants['TIDY_TAG_TEMPLATE'] = [long]148
            $cachedConstants['TIDY_TAG_TIME'] = [long]149
            $cachedConstants['TIDY_TAG_TRACK'] = [long]150
            $cachedConstants['TIDY_TAG_VIDEO'] = [long]151
            # ext/enchant constants (Windows PHP 8.5.12 - libenchant 2.8.21)
            $cachedConstants['ENCHANT_MYSPELL'] = [long]1
            $cachedConstants['ENCHANT_ISPELL'] = [long]2
            $cachedConstants['LIBENCHANT_VERSION'] = To-PhpBytes '2.8.21'
            # ext/gd constants (89 constants)
            $cachedConstants['IMG_AVIF'] = [long]256
            $cachedConstants['IMG_GIF'] = [long]1
            $cachedConstants['IMG_JPG'] = [long]2
            $cachedConstants['IMG_JPEG'] = [long]2
            $cachedConstants['IMG_PNG'] = [long]4
            $cachedConstants['IMG_WBMP'] = [long]8
            $cachedConstants['IMG_XPM'] = [long]16
            $cachedConstants['IMG_WEBP'] = [long]32
            $cachedConstants['IMG_BMP'] = [long]64
            $cachedConstants['IMG_TGA'] = [long]128
            $cachedConstants['IMG_WEBP_LOSSLESS'] = [long]101
            $cachedConstants['IMG_COLOR_TILED'] = [long]-5
            $cachedConstants['IMG_COLOR_STYLED'] = [long]-2
            $cachedConstants['IMG_COLOR_BRUSHED'] = [long]-3
            $cachedConstants['IMG_COLOR_STYLEDBRUSHED'] = [long]-4
            $cachedConstants['IMG_COLOR_TRANSPARENT'] = [long]-6
            $cachedConstants['IMG_ARC_ROUNDED'] = [long]0
            $cachedConstants['IMG_ARC_PIE'] = [long]0
            $cachedConstants['IMG_ARC_CHORD'] = [long]1
            $cachedConstants['IMG_ARC_NOFILL'] = [long]2
            $cachedConstants['IMG_ARC_EDGED'] = [long]4
            $cachedConstants['IMG_GD2_RAW'] = [long]1
            $cachedConstants['IMG_GD2_COMPRESSED'] = [long]2
            $cachedConstants['IMG_FLIP_HORIZONTAL'] = [long]1
            $cachedConstants['IMG_FLIP_VERTICAL'] = [long]2
            $cachedConstants['IMG_FLIP_BOTH'] = [long]3
            $cachedConstants['IMG_EFFECT_REPLACE'] = [long]0
            $cachedConstants['IMG_EFFECT_ALPHABLEND'] = [long]1
            $cachedConstants['IMG_EFFECT_NORMAL'] = [long]2
            $cachedConstants['IMG_EFFECT_OVERLAY'] = [long]3
            $cachedConstants['IMG_EFFECT_MULTIPLY'] = [long]4
            $cachedConstants['IMG_CROP_DEFAULT'] = [long]0
            $cachedConstants['IMG_CROP_TRANSPARENT'] = [long]1
            $cachedConstants['IMG_CROP_BLACK'] = [long]2
            $cachedConstants['IMG_CROP_WHITE'] = [long]3
            $cachedConstants['IMG_CROP_SIDES'] = [long]4
            $cachedConstants['IMG_CROP_THRESHOLD'] = [long]5
            $cachedConstants['IMG_BELL'] = [long]1
            $cachedConstants['IMG_BESSEL'] = [long]2
            $cachedConstants['IMG_BILINEAR_FIXED'] = [long]3
            $cachedConstants['IMG_BICUBIC'] = [long]4
            $cachedConstants['IMG_BICUBIC_FIXED'] = [long]5
            $cachedConstants['IMG_BLACKMAN'] = [long]6
            $cachedConstants['IMG_BOX'] = [long]7
            $cachedConstants['IMG_BSPLINE'] = [long]8
            $cachedConstants['IMG_CATMULLROM'] = [long]9
            $cachedConstants['IMG_GAUSSIAN'] = [long]10
            $cachedConstants['IMG_GENERALIZED_CUBIC'] = [long]11
            $cachedConstants['IMG_HERMITE'] = [long]12
            $cachedConstants['IMG_HAMMING'] = [long]13
            $cachedConstants['IMG_HANNING'] = [long]14
            $cachedConstants['IMG_MITCHELL'] = [long]15
            $cachedConstants['IMG_POWER'] = [long]17
            $cachedConstants['IMG_QUADRATIC'] = [long]18
            $cachedConstants['IMG_SINC'] = [long]19
            $cachedConstants['IMG_NEAREST_NEIGHBOUR'] = [long]16
            $cachedConstants['IMG_WEIGHTED4'] = [long]21
            $cachedConstants['IMG_TRIANGLE'] = [long]20
            $cachedConstants['IMG_AFFINE_TRANSLATE'] = [long]0
            $cachedConstants['IMG_AFFINE_SCALE'] = [long]1
            $cachedConstants['IMG_AFFINE_ROTATE'] = [long]2
            $cachedConstants['IMG_AFFINE_SHEAR_HORIZONTAL'] = [long]3
            $cachedConstants['IMG_AFFINE_SHEAR_VERTICAL'] = [long]4
            $cachedConstants['GD_BUNDLED'] = [long]1
            $cachedConstants['IMG_FILTER_NEGATE'] = [long]0
            $cachedConstants['IMG_FILTER_GRAYSCALE'] = [long]1
            $cachedConstants['IMG_FILTER_BRIGHTNESS'] = [long]2
            $cachedConstants['IMG_FILTER_CONTRAST'] = [long]3
            $cachedConstants['IMG_FILTER_COLORIZE'] = [long]4
            $cachedConstants['IMG_FILTER_EDGEDETECT'] = [long]5
            $cachedConstants['IMG_FILTER_GAUSSIAN_BLUR'] = [long]7
            $cachedConstants['IMG_FILTER_SELECTIVE_BLUR'] = [long]8
            $cachedConstants['IMG_FILTER_EMBOSS'] = [long]6
            $cachedConstants['IMG_FILTER_MEAN_REMOVAL'] = [long]9
            $cachedConstants['IMG_FILTER_SMOOTH'] = [long]10
            $cachedConstants['IMG_FILTER_PIXELATE'] = [long]11
            $cachedConstants['IMG_FILTER_SCATTER'] = [long]12
            $cachedConstants['GD_VERSION'] = To-PhpBytes '2.0.35'
            $cachedConstants['GD_MAJOR_VERSION'] = [long]2
            $cachedConstants['GD_MINOR_VERSION'] = [long]0
            $cachedConstants['GD_RELEASE_VERSION'] = [long]35
            $cachedConstants['GD_EXTRA_VERSION'] = To-PhpBytes ''
            $cachedConstants['PNG_NO_FILTER'] = [long]0
            $cachedConstants['PNG_FILTER_NONE'] = [long]8
            $cachedConstants['PNG_FILTER_SUB'] = [long]16
            $cachedConstants['PNG_FILTER_UP'] = [long]32
            $cachedConstants['PNG_FILTER_AVG'] = [long]64
            $cachedConstants['PNG_FILTER_PAETH'] = [long]128
            $cachedConstants['PNG_ALL_FILTERS'] = [long]248
            # ext/curl & UPLOAD_ERR_* constants
            $cachedConstants['CURL_FNMATCHFUNC_FAIL'] = [long]2
            $cachedConstants['CURL_FNMATCHFUNC_MATCH'] = [long]0
            $cachedConstants['CURL_FNMATCHFUNC_NOMATCH'] = [long]1
            $cachedConstants['CURL_HTTP_VERSION_1_0'] = [long]1
            $cachedConstants['CURL_HTTP_VERSION_1_1'] = [long]2
            $cachedConstants['CURL_HTTP_VERSION_2'] = [long]3
            $cachedConstants['CURL_HTTP_VERSION_2_0'] = [long]3
            $cachedConstants['CURL_HTTP_VERSION_2_PRIOR_KNOWLEDGE'] = [long]5
            $cachedConstants['CURL_HTTP_VERSION_2TLS'] = [long]4
            $cachedConstants['CURL_HTTP_VERSION_3'] = [long]30
            $cachedConstants['CURL_HTTP_VERSION_3ONLY'] = [long]31
            $cachedConstants['CURL_HTTP_VERSION_NONE'] = [long]0
            $cachedConstants['CURL_IPRESOLVE_V4'] = [long]1
            $cachedConstants['CURL_IPRESOLVE_V6'] = [long]2
            $cachedConstants['CURL_IPRESOLVE_WHATEVER'] = [long]0
            $cachedConstants['CURL_LOCK_DATA_CONNECT'] = [long]5
            $cachedConstants['CURL_LOCK_DATA_COOKIE'] = [long]2
            $cachedConstants['CURL_LOCK_DATA_DNS'] = [long]3
            $cachedConstants['CURL_LOCK_DATA_PSL'] = [long]6
            $cachedConstants['CURL_LOCK_DATA_SSL_SESSION'] = [long]4
            $cachedConstants['CURL_MAX_READ_SIZE'] = [long]10485760
            $cachedConstants['CURL_NETRC_IGNORED'] = [long]0
            $cachedConstants['CURL_NETRC_OPTIONAL'] = [long]1
            $cachedConstants['CURL_NETRC_REQUIRED'] = [long]2
            $cachedConstants['CURL_PREREQFUNC_ABORT'] = [long]1
            $cachedConstants['CURL_PREREQFUNC_OK'] = [long]0
            $cachedConstants['CURL_PUSH_DENY'] = [long]1
            $cachedConstants['CURL_PUSH_OK'] = [long]0
            $cachedConstants['CURL_READFUNC_PAUSE'] = [long]268435457
            $cachedConstants['CURL_REDIR_POST_301'] = [long]1
            $cachedConstants['CURL_REDIR_POST_302'] = [long]2
            $cachedConstants['CURL_REDIR_POST_303'] = [long]4
            $cachedConstants['CURL_REDIR_POST_ALL'] = [long]7
            $cachedConstants['CURL_RTSPREQ_ANNOUNCE'] = [long]3
            $cachedConstants['CURL_RTSPREQ_DESCRIBE'] = [long]2
            $cachedConstants['CURL_RTSPREQ_GET_PARAMETER'] = [long]8
            $cachedConstants['CURL_RTSPREQ_OPTIONS'] = [long]1
            $cachedConstants['CURL_RTSPREQ_PAUSE'] = [long]6
            $cachedConstants['CURL_RTSPREQ_PLAY'] = [long]5
            $cachedConstants['CURL_RTSPREQ_RECEIVE'] = [long]11
            $cachedConstants['CURL_RTSPREQ_RECORD'] = [long]10
            $cachedConstants['CURL_RTSPREQ_SET_PARAMETER'] = [long]9
            $cachedConstants['CURL_RTSPREQ_SETUP'] = [long]4
            $cachedConstants['CURL_RTSPREQ_TEARDOWN'] = [long]7
            $cachedConstants['CURL_SSLVERSION_DEFAULT'] = [long]0
            $cachedConstants['CURL_SSLVERSION_MAX_DEFAULT'] = [long]65536
            $cachedConstants['CURL_SSLVERSION_MAX_NONE'] = [long]0
            $cachedConstants['CURL_SSLVERSION_MAX_TLSv1_0'] = [long]262144
            $cachedConstants['CURL_SSLVERSION_MAX_TLSv1_1'] = [long]327680
            $cachedConstants['CURL_SSLVERSION_MAX_TLSv1_2'] = [long]393216
            $cachedConstants['CURL_SSLVERSION_MAX_TLSv1_3'] = [long]458752
            $cachedConstants['CURL_SSLVERSION_SSLv2'] = [long]2
            $cachedConstants['CURL_SSLVERSION_SSLv3'] = [long]3
            $cachedConstants['CURL_SSLVERSION_TLSv1'] = [long]1
            $cachedConstants['CURL_SSLVERSION_TLSv1_0'] = [long]4
            $cachedConstants['CURL_SSLVERSION_TLSv1_1'] = [long]5
            $cachedConstants['CURL_SSLVERSION_TLSv1_2'] = [long]6
            $cachedConstants['CURL_SSLVERSION_TLSv1_3'] = [long]7
            $cachedConstants['CURL_TIMECOND_IFMODSINCE'] = [long]1
            $cachedConstants['CURL_TIMECOND_IFUNMODSINCE'] = [long]2
            $cachedConstants['CURL_TIMECOND_LASTMOD'] = [long]3
            $cachedConstants['CURL_TIMECOND_NONE'] = [long]0
            $cachedConstants['CURL_TLSAUTH_SRP'] = [long]1
            $cachedConstants['CURL_VERSION_ALTSVC'] = [long]16777216
            $cachedConstants['CURL_VERSION_ASYNCHDNS'] = [long]128
            $cachedConstants['CURL_VERSION_BROTLI'] = [long]8388608
            $cachedConstants['CURL_VERSION_CONV'] = [long]4096
            $cachedConstants['CURL_VERSION_CURLDEBUG'] = [long]8192
            $cachedConstants['CURL_VERSION_DEBUG'] = [long]64
            $cachedConstants['CURL_VERSION_GSASL'] = [long]536870912
            $cachedConstants['CURL_VERSION_GSSAPI'] = [long]131072
            $cachedConstants['CURL_VERSION_GSSNEGOTIATE'] = [long]32
            $cachedConstants['CURL_VERSION_HSTS'] = [long]268435456
            $cachedConstants['CURL_VERSION_HTTP2'] = [long]65536
            $cachedConstants['CURL_VERSION_HTTP3'] = [long]33554432
            $cachedConstants['CURL_VERSION_HTTPS_PROXY'] = [long]2097152
            $cachedConstants['CURL_VERSION_IDN'] = [long]1024
            $cachedConstants['CURL_VERSION_IPV6'] = [long]1
            $cachedConstants['CURL_VERSION_KERBEROS4'] = [long]2
            $cachedConstants['CURL_VERSION_KERBEROS5'] = [long]262144
            $cachedConstants['CURL_VERSION_LARGEFILE'] = [long]512
            $cachedConstants['CURL_VERSION_LIBZ'] = [long]8
            $cachedConstants['CURL_VERSION_MULTI_SSL'] = [long]4194304
            $cachedConstants['CURL_VERSION_NTLM'] = [long]16
            $cachedConstants['CURL_VERSION_NTLM_WB'] = [long]32768
            $cachedConstants['CURL_VERSION_PSL'] = [long]1048576
            $cachedConstants['CURL_VERSION_SPNEGO'] = [long]256
            $cachedConstants['CURL_VERSION_SSL'] = [long]4
            $cachedConstants['CURL_VERSION_SSPI'] = [long]2048
            $cachedConstants['CURL_VERSION_TLSAUTH_SRP'] = [long]16384
            $cachedConstants['CURL_VERSION_UNICODE'] = [long]134217728
            $cachedConstants['CURL_VERSION_UNIX_SOCKETS'] = [long]524288
            $cachedConstants['CURL_VERSION_ZSTD'] = [long]67108864
            $cachedConstants['CURL_WRITEFUNC_PAUSE'] = [long]268435457
            $cachedConstants['CURLALTSVC_H1'] = [long]8
            $cachedConstants['CURLALTSVC_H2'] = [long]16
            $cachedConstants['CURLALTSVC_H3'] = [long]32
            $cachedConstants['CURLALTSVC_READONLYFILE'] = [long]4
            $cachedConstants['CURLAUTH_ANY'] = [long]4294967023
            $cachedConstants['CURLAUTH_ANYSAFE'] = [long]4294967022
            $cachedConstants['CURLAUTH_AWS_SIGV4'] = [long]128
            $cachedConstants['CURLAUTH_BASIC'] = [long]1
            $cachedConstants['CURLAUTH_BEARER'] = [long]64
            $cachedConstants['CURLAUTH_DIGEST'] = [long]2
            $cachedConstants['CURLAUTH_DIGEST_IE'] = [long]16
            $cachedConstants['CURLAUTH_GSSAPI'] = [long]4
            $cachedConstants['CURLAUTH_GSSNEGOTIATE'] = [long]4
            $cachedConstants['CURLAUTH_NEGOTIATE'] = [long]4
            $cachedConstants['CURLAUTH_NONE'] = [long]0
            $cachedConstants['CURLAUTH_NTLM'] = [long]8
            $cachedConstants['CURLAUTH_NTLM_WB'] = [long]32
            $cachedConstants['CURLAUTH_ONLY'] = [long]2147483648
            $cachedConstants['CURLE_ABORTED_BY_CALLBACK'] = [long]42
            $cachedConstants['CURLE_BAD_CALLING_ORDER'] = [long]44
            $cachedConstants['CURLE_BAD_CONTENT_ENCODING'] = [long]61
            $cachedConstants['CURLE_BAD_DOWNLOAD_RESUME'] = [long]36
            $cachedConstants['CURLE_BAD_FUNCTION_ARGUMENT'] = [long]43
            $cachedConstants['CURLE_BAD_PASSWORD_ENTERED'] = [long]46
            $cachedConstants['CURLE_COULDNT_CONNECT'] = [long]7
            $cachedConstants['CURLE_COULDNT_RESOLVE_HOST'] = [long]6
            $cachedConstants['CURLE_COULDNT_RESOLVE_PROXY'] = [long]5
            $cachedConstants['CURLE_FAILED_INIT'] = [long]2
            $cachedConstants['CURLE_FILE_COULDNT_READ_FILE'] = [long]37
            $cachedConstants['CURLE_FILESIZE_EXCEEDED'] = [long]63
            $cachedConstants['CURLE_FTP_ACCESS_DENIED'] = [long]9
            $cachedConstants['CURLE_FTP_BAD_DOWNLOAD_RESUME'] = [long]36
            $cachedConstants['CURLE_FTP_CANT_GET_HOST'] = [long]15
            $cachedConstants['CURLE_FTP_CANT_RECONNECT'] = [long]16
            $cachedConstants['CURLE_FTP_COULDNT_GET_SIZE'] = [long]32
            $cachedConstants['CURLE_FTP_COULDNT_RETR_FILE'] = [long]19
            $cachedConstants['CURLE_FTP_COULDNT_SET_ASCII'] = [long]29
            $cachedConstants['CURLE_FTP_COULDNT_SET_BINARY'] = [long]17
            $cachedConstants['CURLE_FTP_COULDNT_STOR_FILE'] = [long]25
            $cachedConstants['CURLE_FTP_COULDNT_USE_REST'] = [long]31
            $cachedConstants['CURLE_FTP_PARTIAL_FILE'] = [long]18
            $cachedConstants['CURLE_FTP_PORT_FAILED'] = [long]30
            $cachedConstants['CURLE_FTP_QUOTE_ERROR'] = [long]21
            $cachedConstants['CURLE_FTP_SSL_FAILED'] = [long]64
            $cachedConstants['CURLE_FTP_USER_PASSWORD_INCORRECT'] = [long]10
            $cachedConstants['CURLE_FTP_WEIRD_227_FORMAT'] = [long]14
            $cachedConstants['CURLE_FTP_WEIRD_PASS_REPLY'] = [long]11
            $cachedConstants['CURLE_FTP_WEIRD_PASV_REPLY'] = [long]13
            $cachedConstants['CURLE_FTP_WEIRD_SERVER_REPLY'] = [long]8
            $cachedConstants['CURLE_FTP_WEIRD_USER_REPLY'] = [long]12
            $cachedConstants['CURLE_FTP_WRITE_ERROR'] = [long]20
            $cachedConstants['CURLE_FUNCTION_NOT_FOUND'] = [long]41
            $cachedConstants['CURLE_GOT_NOTHING'] = [long]52
            $cachedConstants['CURLE_HTTP_NOT_FOUND'] = [long]22
            $cachedConstants['CURLE_HTTP_PORT_FAILED'] = [long]45
            $cachedConstants['CURLE_HTTP_POST_ERROR'] = [long]34
            $cachedConstants['CURLE_HTTP_RANGE_ERROR'] = [long]33
            $cachedConstants['CURLE_HTTP_RETURNED_ERROR'] = [long]22
            $cachedConstants['CURLE_LDAP_CANNOT_BIND'] = [long]38
            $cachedConstants['CURLE_LDAP_INVALID_URL'] = [long]62
            $cachedConstants['CURLE_LDAP_SEARCH_FAILED'] = [long]39
            $cachedConstants['CURLE_LIBRARY_NOT_FOUND'] = [long]40
            $cachedConstants['CURLE_MALFORMAT_USER'] = [long]24
            $cachedConstants['CURLE_OBSOLETE'] = [long]50
            $cachedConstants['CURLE_OK'] = [long]0
            $cachedConstants['CURLE_OPERATION_TIMEDOUT'] = [long]28
            $cachedConstants['CURLE_OPERATION_TIMEOUTED'] = [long]28
            $cachedConstants['CURLE_OUT_OF_MEMORY'] = [long]27
            $cachedConstants['CURLE_PARTIAL_FILE'] = [long]18
            $cachedConstants['CURLE_PROXY'] = [long]97
            $cachedConstants['CURLE_READ_ERROR'] = [long]26
            $cachedConstants['CURLE_RECV_ERROR'] = [long]56
            $cachedConstants['CURLE_SEND_ERROR'] = [long]55
            $cachedConstants['CURLE_SHARE_IN_USE'] = [long]57
            $cachedConstants['CURLE_SSH'] = [long]79
            $cachedConstants['CURLE_SSL_CACERT'] = [long]60
            $cachedConstants['CURLE_SSL_CACERT_BADFILE'] = [long]77
            $cachedConstants['CURLE_SSL_CERTPROBLEM'] = [long]58
            $cachedConstants['CURLE_SSL_CIPHER'] = [long]59
            $cachedConstants['CURLE_SSL_CONNECT_ERROR'] = [long]35
            $cachedConstants['CURLE_SSL_ENGINE_NOTFOUND'] = [long]53
            $cachedConstants['CURLE_SSL_ENGINE_SETFAILED'] = [long]54
            $cachedConstants['CURLE_SSL_PEER_CERTIFICATE'] = [long]60
            $cachedConstants['CURLE_SSL_PINNEDPUBKEYNOTMATCH'] = [long]90
            $cachedConstants['CURLE_TELNET_OPTION_SYNTAX'] = [long]49
            $cachedConstants['CURLE_TOO_MANY_REDIRECTS'] = [long]47
            $cachedConstants['CURLE_UNKNOWN_TELNET_OPTION'] = [long]48
            $cachedConstants['CURLE_UNSUPPORTED_PROTOCOL'] = [long]1
            $cachedConstants['CURLE_URL_MALFORMAT'] = [long]3
            $cachedConstants['CURLE_URL_MALFORMAT_USER'] = [long]4
            $cachedConstants['CURLE_WEIRD_SERVER_REPLY'] = [long]8
            $cachedConstants['CURLE_WRITE_ERROR'] = [long]23
            $cachedConstants['CURLFOLLOW_ALL'] = [long]1
            $cachedConstants['CURLFOLLOW_FIRSTONLY'] = [long]3
            $cachedConstants['CURLFOLLOW_OBEYCODE'] = [long]2
            $cachedConstants['CURLFTP_CREATE_DIR'] = [long]1
            $cachedConstants['CURLFTP_CREATE_DIR_NONE'] = [long]0
            $cachedConstants['CURLFTP_CREATE_DIR_RETRY'] = [long]2
            $cachedConstants['CURLFTPAUTH_DEFAULT'] = [long]0
            $cachedConstants['CURLFTPAUTH_SSL'] = [long]1
            $cachedConstants['CURLFTPAUTH_TLS'] = [long]2
            $cachedConstants['CURLFTPMETHOD_DEFAULT'] = [long]0
            $cachedConstants['CURLFTPMETHOD_MULTICWD'] = [long]1
            $cachedConstants['CURLFTPMETHOD_NOCWD'] = [long]2
            $cachedConstants['CURLFTPMETHOD_SINGLECWD'] = [long]3
            $cachedConstants['CURLFTPSSL_ALL'] = [long]3
            $cachedConstants['CURLFTPSSL_CCC_ACTIVE'] = [long]2
            $cachedConstants['CURLFTPSSL_CCC_NONE'] = [long]0
            $cachedConstants['CURLFTPSSL_CCC_PASSIVE'] = [long]1
            $cachedConstants['CURLFTPSSL_CONTROL'] = [long]2
            $cachedConstants['CURLFTPSSL_NONE'] = [long]0
            $cachedConstants['CURLFTPSSL_TRY'] = [long]1
            $cachedConstants['CURLGSSAPI_DELEGATION_FLAG'] = [long]2
            $cachedConstants['CURLGSSAPI_DELEGATION_POLICY_FLAG'] = [long]1
            $cachedConstants['CURLHEADER_SEPARATE'] = [long]1
            $cachedConstants['CURLHEADER_UNIFIED'] = [long]0
            $cachedConstants['CURLHSTS_ENABLE'] = [long]1
            $cachedConstants['CURLHSTS_READONLYFILE'] = [long]2
            $cachedConstants['CURLINFO_APPCONNECT_TIME'] = [long]3145761
            $cachedConstants['CURLINFO_APPCONNECT_TIME_T'] = [long]6291512
            $cachedConstants['CURLINFO_CAINFO'] = [long]1048637
            $cachedConstants['CURLINFO_CAPATH'] = [long]1048638
            $cachedConstants['CURLINFO_CERTINFO'] = [long]4194338
            $cachedConstants['CURLINFO_CONDITION_UNMET'] = [long]2097187
            $cachedConstants['CURLINFO_CONN_ID'] = [long]6291520
            $cachedConstants['CURLINFO_CONNECT_TIME'] = [long]3145733
            $cachedConstants['CURLINFO_CONNECT_TIME_T'] = [long]6291508
            $cachedConstants['CURLINFO_CONTENT_LENGTH_DOWNLOAD'] = [long]3145743
            $cachedConstants['CURLINFO_CONTENT_LENGTH_DOWNLOAD_T'] = [long]6291471
            $cachedConstants['CURLINFO_CONTENT_LENGTH_UPLOAD'] = [long]3145744
            $cachedConstants['CURLINFO_CONTENT_LENGTH_UPLOAD_T'] = [long]6291472
            $cachedConstants['CURLINFO_CONTENT_TYPE'] = [long]1048594
            $cachedConstants['CURLINFO_COOKIELIST'] = [long]4194332
            $cachedConstants['CURLINFO_DATA_IN'] = [long]3
            $cachedConstants['CURLINFO_DATA_OUT'] = [long]4
            $cachedConstants['CURLINFO_EFFECTIVE_METHOD'] = [long]1048634
            $cachedConstants['CURLINFO_EFFECTIVE_URL'] = [long]1048577
            $cachedConstants['CURLINFO_FILETIME'] = [long]2097166
            $cachedConstants['CURLINFO_FILETIME_T'] = [long]6291470
            $cachedConstants['CURLINFO_FTP_ENTRY_PATH'] = [long]1048606
            $cachedConstants['CURLINFO_HEADER_IN'] = [long]1
            $cachedConstants['CURLINFO_HEADER_OUT'] = [long]2
            $cachedConstants['CURLINFO_HEADER_SIZE'] = [long]2097163
            $cachedConstants['CURLINFO_HTTP_CODE'] = [long]2097154
            $cachedConstants['CURLINFO_HTTP_CONNECTCODE'] = [long]2097174
            $cachedConstants['CURLINFO_HTTP_VERSION'] = [long]2097198
            $cachedConstants['CURLINFO_HTTPAUTH_AVAIL'] = [long]2097175
            $cachedConstants['CURLINFO_HTTPAUTH_USED'] = [long]2097221
            $cachedConstants['CURLINFO_LASTONE'] = [long]71
            $cachedConstants['CURLINFO_LOCAL_IP'] = [long]1048617
            $cachedConstants['CURLINFO_LOCAL_PORT'] = [long]2097194
            $cachedConstants['CURLINFO_NAMELOOKUP_TIME'] = [long]3145732
            $cachedConstants['CURLINFO_NAMELOOKUP_TIME_T'] = [long]6291507
            $cachedConstants['CURLINFO_NUM_CONNECTS'] = [long]2097178
            $cachedConstants['CURLINFO_OS_ERRNO'] = [long]2097177
            $cachedConstants['CURLINFO_POSTTRANSFER_TIME_T'] = [long]6291523
            $cachedConstants['CURLINFO_PRETRANSFER_TIME'] = [long]3145734
            $cachedConstants['CURLINFO_PRETRANSFER_TIME_T'] = [long]6291509
            $cachedConstants['CURLINFO_PRIMARY_IP'] = [long]1048608
            $cachedConstants['CURLINFO_PRIMARY_PORT'] = [long]2097192
            $cachedConstants['CURLINFO_PRIVATE'] = [long]1048597
            $cachedConstants['CURLINFO_PROTOCOL'] = [long]2097200
            $cachedConstants['CURLINFO_PROXY_ERROR'] = [long]2097211
            $cachedConstants['CURLINFO_PROXY_SSL_VERIFYRESULT'] = [long]2097199
            $cachedConstants['CURLINFO_PROXYAUTH_AVAIL'] = [long]2097176
            $cachedConstants['CURLINFO_PROXYAUTH_USED'] = [long]2097222
            $cachedConstants['CURLINFO_QUEUE_TIME_T'] = [long]6291521
            $cachedConstants['CURLINFO_REDIRECT_COUNT'] = [long]2097172
            $cachedConstants['CURLINFO_REDIRECT_TIME'] = [long]3145747
            $cachedConstants['CURLINFO_REDIRECT_TIME_T'] = [long]6291511
            $cachedConstants['CURLINFO_REDIRECT_URL'] = [long]1048607
            $cachedConstants['CURLINFO_REFERER'] = [long]1048636
            $cachedConstants['CURLINFO_REQUEST_SIZE'] = [long]2097164
            $cachedConstants['CURLINFO_RESPONSE_CODE'] = [long]2097154
            $cachedConstants['CURLINFO_RETRY_AFTER'] = [long]6291513
            $cachedConstants['CURLINFO_RTSP_CLIENT_CSEQ'] = [long]2097189
            $cachedConstants['CURLINFO_RTSP_CSEQ_RECV'] = [long]2097191
            $cachedConstants['CURLINFO_RTSP_SERVER_CSEQ'] = [long]2097190
            $cachedConstants['CURLINFO_RTSP_SESSION_ID'] = [long]1048612
            $cachedConstants['CURLINFO_SCHEME'] = [long]1048625
            $cachedConstants['CURLINFO_SIZE_DOWNLOAD'] = [long]3145736
            $cachedConstants['CURLINFO_SIZE_DOWNLOAD_T'] = [long]6291464
            $cachedConstants['CURLINFO_SIZE_UPLOAD'] = [long]3145735
            $cachedConstants['CURLINFO_SIZE_UPLOAD_T'] = [long]6291463
            $cachedConstants['CURLINFO_SPEED_DOWNLOAD'] = [long]3145737
            $cachedConstants['CURLINFO_SPEED_DOWNLOAD_T'] = [long]6291465
            $cachedConstants['CURLINFO_SPEED_UPLOAD'] = [long]3145738
            $cachedConstants['CURLINFO_SPEED_UPLOAD_T'] = [long]6291466
            $cachedConstants['CURLINFO_SSL_DATA_IN'] = [long]5
            $cachedConstants['CURLINFO_SSL_DATA_OUT'] = [long]6
            $cachedConstants['CURLINFO_SSL_ENGINES'] = [long]4194331
            $cachedConstants['CURLINFO_SSL_VERIFYRESULT'] = [long]2097165
            $cachedConstants['CURLINFO_STARTTRANSFER_TIME'] = [long]3145745
            $cachedConstants['CURLINFO_STARTTRANSFER_TIME_T'] = [long]6291510
            $cachedConstants['CURLINFO_TEXT'] = [long]0
            $cachedConstants['CURLINFO_TOTAL_TIME'] = [long]3145731
            $cachedConstants['CURLINFO_TOTAL_TIME_T'] = [long]6291506
            $cachedConstants['CURLINFO_USED_PROXY'] = [long]2097218
            $cachedConstants['CURLKHMATCH_LAST'] = [long]3
            $cachedConstants['CURLKHMATCH_MISMATCH'] = [long]1
            $cachedConstants['CURLKHMATCH_MISSING'] = [long]2
            $cachedConstants['CURLKHMATCH_OK'] = [long]0
            $cachedConstants['CURLM_ADDED_ALREADY'] = [long]7
            $cachedConstants['CURLM_BAD_EASY_HANDLE'] = [long]2
            $cachedConstants['CURLM_BAD_HANDLE'] = [long]1
            $cachedConstants['CURLM_CALL_MULTI_PERFORM'] = [long]-1
            $cachedConstants['CURLM_INTERNAL_ERROR'] = [long]4
            $cachedConstants['CURLM_OK'] = [long]0
            $cachedConstants['CURLM_OUT_OF_MEMORY'] = [long]3
            $cachedConstants['CURLMIMEOPT_FORMESCAPE'] = [long]1
            $cachedConstants['CURLMOPT_CHUNK_LENGTH_PENALTY_SIZE'] = [long]30010
            $cachedConstants['CURLMOPT_CONTENT_LENGTH_PENALTY_SIZE'] = [long]30009
            $cachedConstants['CURLMOPT_MAX_CONCURRENT_STREAMS'] = [long]16
            $cachedConstants['CURLMOPT_MAX_HOST_CONNECTIONS'] = [long]7
            $cachedConstants['CURLMOPT_MAX_PIPELINE_LENGTH'] = [long]8
            $cachedConstants['CURLMOPT_MAX_TOTAL_CONNECTIONS'] = [long]13
            $cachedConstants['CURLMOPT_MAXCONNECTS'] = [long]6
            $cachedConstants['CURLMOPT_PIPELINING'] = [long]3
            $cachedConstants['CURLMOPT_PUSHFUNCTION'] = [long]20014
            $cachedConstants['CURLMSG_DONE'] = [long]1
            $cachedConstants['CURLOPT_ABSTRACT_UNIX_SOCKET'] = [long]10264
            $cachedConstants['CURLOPT_ACCEPT_ENCODING'] = [long]10102
            $cachedConstants['CURLOPT_ACCEPTTIMEOUT_MS'] = [long]212
            $cachedConstants['CURLOPT_ADDRESS_SCOPE'] = [long]171
            $cachedConstants['CURLOPT_ALTSVC'] = [long]10287
            $cachedConstants['CURLOPT_ALTSVC_CTRL'] = [long]286
            $cachedConstants['CURLOPT_APPEND'] = [long]50
            $cachedConstants['CURLOPT_AUTOREFERER'] = [long]58
            $cachedConstants['CURLOPT_AWS_SIGV4'] = [long]10305
            $cachedConstants['CURLOPT_BINARYTRANSFER'] = [long]19914
            $cachedConstants['CURLOPT_BUFFERSIZE'] = [long]98
            $cachedConstants['CURLOPT_CA_CACHE_TIMEOUT'] = [long]321
            $cachedConstants['CURLOPT_CAINFO'] = [long]10065
            $cachedConstants['CURLOPT_CAINFO_BLOB'] = [long]40309
            $cachedConstants['CURLOPT_CAPATH'] = [long]10097
            $cachedConstants['CURLOPT_CERTINFO'] = [long]172
            $cachedConstants['CURLOPT_CONNECT_ONLY'] = [long]141
            $cachedConstants['CURLOPT_CONNECT_TO'] = [long]10243
            $cachedConstants['CURLOPT_CONNECTTIMEOUT'] = [long]78
            $cachedConstants['CURLOPT_CONNECTTIMEOUT_MS'] = [long]156
            $cachedConstants['CURLOPT_COOKIE'] = [long]10022
            $cachedConstants['CURLOPT_COOKIEFILE'] = [long]10031
            $cachedConstants['CURLOPT_COOKIEJAR'] = [long]10082
            $cachedConstants['CURLOPT_COOKIELIST'] = [long]10135
            $cachedConstants['CURLOPT_COOKIESESSION'] = [long]96
            $cachedConstants['CURLOPT_CRLF'] = [long]27
            $cachedConstants['CURLOPT_CRLFILE'] = [long]10169
            $cachedConstants['CURLOPT_CUSTOMREQUEST'] = [long]10036
            $cachedConstants['CURLOPT_DEBUGFUNCTION'] = [long]20094
            $cachedConstants['CURLOPT_DEFAULT_PROTOCOL'] = [long]10238
            $cachedConstants['CURLOPT_DIRLISTONLY'] = [long]48
            $cachedConstants['CURLOPT_DISALLOW_USERNAME_IN_URL'] = [long]278
            $cachedConstants['CURLOPT_DNS_CACHE_TIMEOUT'] = [long]92
            $cachedConstants['CURLOPT_DNS_INTERFACE'] = [long]10221
            $cachedConstants['CURLOPT_DNS_LOCAL_IP4'] = [long]10222
            $cachedConstants['CURLOPT_DNS_LOCAL_IP6'] = [long]10223
            $cachedConstants['CURLOPT_DNS_SERVERS'] = [long]10211
            $cachedConstants['CURLOPT_DNS_SHUFFLE_ADDRESSES'] = [long]275
            $cachedConstants['CURLOPT_DNS_USE_GLOBAL_CACHE'] = [long]91
            $cachedConstants['CURLOPT_DOH_SSL_VERIFYHOST'] = [long]307
            $cachedConstants['CURLOPT_DOH_SSL_VERIFYPEER'] = [long]306
            $cachedConstants['CURLOPT_DOH_SSL_VERIFYSTATUS'] = [long]308
            $cachedConstants['CURLOPT_DOH_URL'] = [long]10279
            $cachedConstants['CURLOPT_EGDSOCKET'] = [long]10077
            $cachedConstants['CURLOPT_ENCODING'] = [long]10102
            $cachedConstants['CURLOPT_EXPECT_100_TIMEOUT_MS'] = [long]227
            $cachedConstants['CURLOPT_FAILONERROR'] = [long]45
            $cachedConstants['CURLOPT_FILE'] = [long]10001
            $cachedConstants['CURLOPT_FILETIME'] = [long]69
            $cachedConstants['CURLOPT_FNMATCH_FUNCTION'] = [long]20200
            $cachedConstants['CURLOPT_FOLLOWLOCATION'] = [long]52
            $cachedConstants['CURLOPT_FORBID_REUSE'] = [long]75
            $cachedConstants['CURLOPT_FRESH_CONNECT'] = [long]74
            $cachedConstants['CURLOPT_FTP_ACCOUNT'] = [long]10134
            $cachedConstants['CURLOPT_FTP_ALTERNATIVE_TO_USER'] = [long]10147
            $cachedConstants['CURLOPT_FTP_CREATE_MISSING_DIRS'] = [long]110
            $cachedConstants['CURLOPT_FTP_FILEMETHOD'] = [long]138
            $cachedConstants['CURLOPT_FTP_RESPONSE_TIMEOUT'] = [long]112
            $cachedConstants['CURLOPT_FTP_SKIP_PASV_IP'] = [long]137
            $cachedConstants['CURLOPT_FTP_SSL'] = [long]119
            $cachedConstants['CURLOPT_FTP_SSL_CCC'] = [long]154
            $cachedConstants['CURLOPT_FTP_USE_EPRT'] = [long]106
            $cachedConstants['CURLOPT_FTP_USE_EPSV'] = [long]85
            $cachedConstants['CURLOPT_FTP_USE_PRET'] = [long]188
            $cachedConstants['CURLOPT_FTPAPPEND'] = [long]50
            $cachedConstants['CURLOPT_FTPLISTONLY'] = [long]48
            $cachedConstants['CURLOPT_FTPPORT'] = [long]10017
            $cachedConstants['CURLOPT_FTPSSLAUTH'] = [long]129
            $cachedConstants['CURLOPT_GSSAPI_DELEGATION'] = [long]210
            $cachedConstants['CURLOPT_HAPPY_EYEBALLS_TIMEOUT_MS'] = [long]271
            $cachedConstants['CURLOPT_HAPROXYPROTOCOL'] = [long]274
            $cachedConstants['CURLOPT_HEADER'] = [long]42
            $cachedConstants['CURLOPT_HEADERFUNCTION'] = [long]20079
            $cachedConstants['CURLOPT_HEADEROPT'] = [long]229
            $cachedConstants['CURLOPT_HSTS'] = [long]10300
            $cachedConstants['CURLOPT_HSTS_CTRL'] = [long]299
            $cachedConstants['CURLOPT_HTTP_CONTENT_DECODING'] = [long]158
            $cachedConstants['CURLOPT_HTTP_TRANSFER_DECODING'] = [long]157
            $cachedConstants['CURLOPT_HTTP_VERSION'] = [long]84
            $cachedConstants['CURLOPT_HTTP09_ALLOWED'] = [long]285
            $cachedConstants['CURLOPT_HTTP200ALIASES'] = [long]10104
            $cachedConstants['CURLOPT_HTTPAUTH'] = [long]107
            $cachedConstants['CURLOPT_HTTPGET'] = [long]80
            $cachedConstants['CURLOPT_HTTPHEADER'] = [long]10023
            $cachedConstants['CURLOPT_HTTPPROXYTUNNEL'] = [long]61
            $cachedConstants['CURLOPT_IGNORE_CONTENT_LENGTH'] = [long]136
            $cachedConstants['CURLOPT_INFILE'] = [long]10009
            $cachedConstants['CURLOPT_INFILESIZE'] = [long]14
            $cachedConstants['CURLOPT_INFILESIZE_LARGE'] = [long]30115
            $cachedConstants['CURLOPT_INTERFACE'] = [long]10062
            $cachedConstants['CURLOPT_IPRESOLVE'] = [long]113
            $cachedConstants['CURLOPT_ISSUERCERT'] = [long]10170
            $cachedConstants['CURLOPT_ISSUERCERT_BLOB'] = [long]40295
            $cachedConstants['CURLOPT_KEEP_SENDING_ON_ERROR'] = [long]245
            $cachedConstants['CURLOPT_KEYPASSWD'] = [long]10026
            $cachedConstants['CURLOPT_KRB4LEVEL'] = [long]10063
            $cachedConstants['CURLOPT_KRBLEVEL'] = [long]10063
            $cachedConstants['CURLOPT_LOCALPORT'] = [long]139
            $cachedConstants['CURLOPT_LOCALPORTRANGE'] = [long]140
            $cachedConstants['CURLOPT_LOGIN_OPTIONS'] = [long]10224
            $cachedConstants['CURLOPT_LOW_SPEED_LIMIT'] = [long]19
            $cachedConstants['CURLOPT_LOW_SPEED_TIME'] = [long]20
            $cachedConstants['CURLOPT_MAIL_AUTH'] = [long]10217
            $cachedConstants['CURLOPT_MAIL_FROM'] = [long]10186
            $cachedConstants['CURLOPT_MAIL_RCPT'] = [long]10187
            $cachedConstants['CURLOPT_MAIL_RCPT_ALLLOWFAILS'] = [long]290
            $cachedConstants['CURLOPT_MAX_RECV_SPEED_LARGE'] = [long]30146
            $cachedConstants['CURLOPT_MAX_SEND_SPEED_LARGE'] = [long]30145
            $cachedConstants['CURLOPT_MAXAGE_CONN'] = [long]288
            $cachedConstants['CURLOPT_MAXCONNECTS'] = [long]71
            $cachedConstants['CURLOPT_MAXFILESIZE'] = [long]114
            $cachedConstants['CURLOPT_MAXFILESIZE_LARGE'] = [long]30117
            $cachedConstants['CURLOPT_MAXLIFETIME_CONN'] = [long]314
            $cachedConstants['CURLOPT_MAXREDIRS'] = [long]68
            $cachedConstants['CURLOPT_MIME_OPTIONS'] = [long]315
            $cachedConstants['CURLOPT_NETRC'] = [long]51
            $cachedConstants['CURLOPT_NETRC_FILE'] = [long]10118
            $cachedConstants['CURLOPT_NEW_DIRECTORY_PERMS'] = [long]160
            $cachedConstants['CURLOPT_NEW_FILE_PERMS'] = [long]159
            $cachedConstants['CURLOPT_NOBODY'] = [long]44
            $cachedConstants['CURLOPT_NOPROGRESS'] = [long]43
            $cachedConstants['CURLOPT_NOPROXY'] = [long]10177
            $cachedConstants['CURLOPT_NOSIGNAL'] = [long]99
            $cachedConstants['CURLOPT_PASSWORD'] = [long]10174
            $cachedConstants['CURLOPT_PATH_AS_IS'] = [long]234
            $cachedConstants['CURLOPT_PINNEDPUBLICKEY'] = [long]10230
            $cachedConstants['CURLOPT_PIPEWAIT'] = [long]237
            $cachedConstants['CURLOPT_PORT'] = [long]3
            $cachedConstants['CURLOPT_POST'] = [long]47
            $cachedConstants['CURLOPT_POSTFIELDS'] = [long]10015
            $cachedConstants['CURLOPT_POSTQUOTE'] = [long]10039
            $cachedConstants['CURLOPT_POSTREDIR'] = [long]161
            $cachedConstants['CURLOPT_PRE_PROXY'] = [long]10262
            $cachedConstants['CURLOPT_PREQUOTE'] = [long]10093
            $cachedConstants['CURLOPT_PREREQFUNCTION'] = [long]20312
            $cachedConstants['CURLOPT_PRIVATE'] = [long]10103
            $cachedConstants['CURLOPT_PROGRESSFUNCTION'] = [long]20056
            $cachedConstants['CURLOPT_PROTOCOLS'] = [long]181
            $cachedConstants['CURLOPT_PROTOCOLS_STR'] = [long]10318
            $cachedConstants['CURLOPT_PROXY'] = [long]10004
            $cachedConstants['CURLOPT_PROXY_CAINFO'] = [long]10246
            $cachedConstants['CURLOPT_PROXY_CAINFO_BLOB'] = [long]40310
            $cachedConstants['CURLOPT_PROXY_CAPATH'] = [long]10247
            $cachedConstants['CURLOPT_PROXY_CRLFILE'] = [long]10260
            $cachedConstants['CURLOPT_PROXY_ISSUERCERT'] = [long]10296
            $cachedConstants['CURLOPT_PROXY_ISSUERCERT_BLOB'] = [long]40297
            $cachedConstants['CURLOPT_PROXY_KEYPASSWD'] = [long]10258
            $cachedConstants['CURLOPT_PROXY_PINNEDPUBLICKEY'] = [long]10263
            $cachedConstants['CURLOPT_PROXY_SERVICE_NAME'] = [long]10235
            $cachedConstants['CURLOPT_PROXY_SSL_CIPHER_LIST'] = [long]10259
            $cachedConstants['CURLOPT_PROXY_SSL_OPTIONS'] = [long]261
            $cachedConstants['CURLOPT_PROXY_SSL_VERIFYHOST'] = [long]249
            $cachedConstants['CURLOPT_PROXY_SSL_VERIFYPEER'] = [long]248
            $cachedConstants['CURLOPT_PROXY_SSLCERT'] = [long]10254
            $cachedConstants['CURLOPT_PROXY_SSLCERT_BLOB'] = [long]40293
            $cachedConstants['CURLOPT_PROXY_SSLCERTTYPE'] = [long]10255
            $cachedConstants['CURLOPT_PROXY_SSLKEY'] = [long]10256
            $cachedConstants['CURLOPT_PROXY_SSLKEY_BLOB'] = [long]40294
            $cachedConstants['CURLOPT_PROXY_SSLKEYTYPE'] = [long]10257
            $cachedConstants['CURLOPT_PROXY_SSLVERSION'] = [long]250
            $cachedConstants['CURLOPT_PROXY_TLS13_CIPHERS'] = [long]10277
            $cachedConstants['CURLOPT_PROXY_TLSAUTH_PASSWORD'] = [long]10252
            $cachedConstants['CURLOPT_PROXY_TLSAUTH_TYPE'] = [long]10253
            $cachedConstants['CURLOPT_PROXY_TLSAUTH_USERNAME'] = [long]10251
            $cachedConstants['CURLOPT_PROXY_TRANSFER_MODE'] = [long]166
            $cachedConstants['CURLOPT_PROXYAUTH'] = [long]111
            $cachedConstants['CURLOPT_PROXYHEADER'] = [long]10228
            $cachedConstants['CURLOPT_PROXYPASSWORD'] = [long]10176
            $cachedConstants['CURLOPT_PROXYPORT'] = [long]59
            $cachedConstants['CURLOPT_PROXYTYPE'] = [long]101
            $cachedConstants['CURLOPT_PROXYUSERNAME'] = [long]10175
            $cachedConstants['CURLOPT_PROXYUSERPWD'] = [long]10006
            $cachedConstants['CURLOPT_PUT'] = [long]54
            $cachedConstants['CURLOPT_QUICK_EXIT'] = [long]322
            $cachedConstants['CURLOPT_QUOTE'] = [long]10028
            $cachedConstants['CURLOPT_RANDOM_FILE'] = [long]10076
            $cachedConstants['CURLOPT_RANGE'] = [long]10007
            $cachedConstants['CURLOPT_READDATA'] = [long]10009
            $cachedConstants['CURLOPT_READFUNCTION'] = [long]20012
            $cachedConstants['CURLOPT_REDIR_PROTOCOLS'] = [long]182
            $cachedConstants['CURLOPT_REDIR_PROTOCOLS_STR'] = [long]10319
            $cachedConstants['CURLOPT_REFERER'] = [long]10016
            $cachedConstants['CURLOPT_REQUEST_TARGET'] = [long]10266
            $cachedConstants['CURLOPT_RESOLVE'] = [long]10203
            $cachedConstants['CURLOPT_RESUME_FROM'] = [long]21
            $cachedConstants['CURLOPT_RETURNTRANSFER'] = [long]19913
            $cachedConstants['CURLOPT_RTSP_CLIENT_CSEQ'] = [long]193
            $cachedConstants['CURLOPT_RTSP_REQUEST'] = [long]189
            $cachedConstants['CURLOPT_RTSP_SERVER_CSEQ'] = [long]194
            $cachedConstants['CURLOPT_RTSP_SESSION_ID'] = [long]10190
            $cachedConstants['CURLOPT_RTSP_STREAM_URI'] = [long]10191
            $cachedConstants['CURLOPT_RTSP_TRANSPORT'] = [long]10192
            $cachedConstants['CURLOPT_SAFE_UPLOAD'] = [long]-1
            $cachedConstants['CURLOPT_SASL_AUTHZID'] = [long]10289
            $cachedConstants['CURLOPT_SASL_IR'] = [long]218
            $cachedConstants['CURLOPT_SERVER_RESPONSE_TIMEOUT'] = [long]112
            $cachedConstants['CURLOPT_SERVICE_NAME'] = [long]10236
            $cachedConstants['CURLOPT_SHARE'] = [long]10100
            $cachedConstants['CURLOPT_SOCKS5_AUTH'] = [long]267
            $cachedConstants['CURLOPT_SOCKS5_GSSAPI_NEC'] = [long]180
            $cachedConstants['CURLOPT_SOCKS5_GSSAPI_SERVICE'] = [long]10179
            $cachedConstants['CURLOPT_SSH_AUTH_TYPES'] = [long]151
            $cachedConstants['CURLOPT_SSH_COMPRESSION'] = [long]268
            $cachedConstants['CURLOPT_SSH_HOST_PUBLIC_KEY_MD5'] = [long]10162
            $cachedConstants['CURLOPT_SSH_HOST_PUBLIC_KEY_SHA256'] = [long]10311
            $cachedConstants['CURLOPT_SSH_HOSTKEYFUNCTION'] = [long]20316
            $cachedConstants['CURLOPT_SSH_KNOWNHOSTS'] = [long]10183
            $cachedConstants['CURLOPT_SSH_PRIVATE_KEYFILE'] = [long]10153
            $cachedConstants['CURLOPT_SSH_PUBLIC_KEYFILE'] = [long]10152
            $cachedConstants['CURLOPT_SSL_CIPHER_LIST'] = [long]10083
            $cachedConstants['CURLOPT_SSL_EC_CURVES'] = [long]10298
            $cachedConstants['CURLOPT_SSL_ENABLE_ALPN'] = [long]226
            $cachedConstants['CURLOPT_SSL_ENABLE_NPN'] = [long]225
            $cachedConstants['CURLOPT_SSL_FALSESTART'] = [long]233
            $cachedConstants['CURLOPT_SSL_OPTIONS'] = [long]216
            $cachedConstants['CURLOPT_SSL_SESSIONID_CACHE'] = [long]150
            $cachedConstants['CURLOPT_SSL_SIGNATURE_ALGORITHMS'] = [long]10328
            $cachedConstants['CURLOPT_SSL_VERIFYHOST'] = [long]81
            $cachedConstants['CURLOPT_SSL_VERIFYPEER'] = [long]64
            $cachedConstants['CURLOPT_SSL_VERIFYSTATUS'] = [long]232
            $cachedConstants['CURLOPT_SSLCERT'] = [long]10025
            $cachedConstants['CURLOPT_SSLCERT_BLOB'] = [long]40291
            $cachedConstants['CURLOPT_SSLCERTPASSWD'] = [long]10026
            $cachedConstants['CURLOPT_SSLCERTTYPE'] = [long]10086
            $cachedConstants['CURLOPT_SSLENGINE'] = [long]10089
            $cachedConstants['CURLOPT_SSLENGINE_DEFAULT'] = [long]90
            $cachedConstants['CURLOPT_SSLKEY'] = [long]10087
            $cachedConstants['CURLOPT_SSLKEY_BLOB'] = [long]40292
            $cachedConstants['CURLOPT_SSLKEYPASSWD'] = [long]10026
            $cachedConstants['CURLOPT_SSLKEYTYPE'] = [long]10088
            $cachedConstants['CURLOPT_SSLVERSION'] = [long]32
            $cachedConstants['CURLOPT_STDERR'] = [long]10037
            $cachedConstants['CURLOPT_STREAM_WEIGHT'] = [long]239
            $cachedConstants['CURLOPT_SUPPRESS_CONNECT_HEADERS'] = [long]265
            $cachedConstants['CURLOPT_TCP_FASTOPEN'] = [long]244
            $cachedConstants['CURLOPT_TCP_KEEPALIVE'] = [long]213
            $cachedConstants['CURLOPT_TCP_KEEPCNT'] = [long]326
            $cachedConstants['CURLOPT_TCP_KEEPIDLE'] = [long]214
            $cachedConstants['CURLOPT_TCP_KEEPINTVL'] = [long]215
            $cachedConstants['CURLOPT_TCP_NODELAY'] = [long]121
            $cachedConstants['CURLOPT_TELNETOPTIONS'] = [long]10070
            $cachedConstants['CURLOPT_TFTP_BLKSIZE'] = [long]178
            $cachedConstants['CURLOPT_TFTP_NO_OPTIONS'] = [long]242
            $cachedConstants['CURLOPT_TIMECONDITION'] = [long]33
            $cachedConstants['CURLOPT_TIMEOUT'] = [long]13
            $cachedConstants['CURLOPT_TIMEOUT_MS'] = [long]155
            $cachedConstants['CURLOPT_TIMEVALUE'] = [long]34
            $cachedConstants['CURLOPT_TIMEVALUE_LARGE'] = [long]30270
            $cachedConstants['CURLOPT_TLS13_CIPHERS'] = [long]10276
            $cachedConstants['CURLOPT_TLSAUTH_PASSWORD'] = [long]10205
            $cachedConstants['CURLOPT_TLSAUTH_TYPE'] = [long]10206
            $cachedConstants['CURLOPT_TLSAUTH_USERNAME'] = [long]10204
            $cachedConstants['CURLOPT_TRANSFER_ENCODING'] = [long]207
            $cachedConstants['CURLOPT_TRANSFERTEXT'] = [long]53
            $cachedConstants['CURLOPT_UNIX_SOCKET_PATH'] = [long]10231
            $cachedConstants['CURLOPT_UNRESTRICTED_AUTH'] = [long]105
            $cachedConstants['CURLOPT_UPKEEP_INTERVAL_MS'] = [long]281
            $cachedConstants['CURLOPT_UPLOAD'] = [long]46
            $cachedConstants['CURLOPT_UPLOAD_BUFFERSIZE'] = [long]280
            $cachedConstants['CURLOPT_URL'] = [long]10002
            $cachedConstants['CURLOPT_USE_SSL'] = [long]119
            $cachedConstants['CURLOPT_USERAGENT'] = [long]10018
            $cachedConstants['CURLOPT_USERNAME'] = [long]10173
            $cachedConstants['CURLOPT_USERPWD'] = [long]10005
            $cachedConstants['CURLOPT_VERBOSE'] = [long]41
            $cachedConstants['CURLOPT_WILDCARDMATCH'] = [long]197
            $cachedConstants['CURLOPT_WRITEFUNCTION'] = [long]20011
            $cachedConstants['CURLOPT_WRITEHEADER'] = [long]10029
            $cachedConstants['CURLOPT_WS_OPTIONS'] = [long]320
            $cachedConstants['CURLOPT_XFERINFOFUNCTION'] = [long]20219
            $cachedConstants['CURLOPT_XOAUTH2_BEARER'] = [long]10220
            $cachedConstants['CURLPAUSE_ALL'] = [long]5
            $cachedConstants['CURLPAUSE_CONT'] = [long]0
            $cachedConstants['CURLPAUSE_RECV'] = [long]1
            $cachedConstants['CURLPAUSE_RECV_CONT'] = [long]0
            $cachedConstants['CURLPAUSE_SEND'] = [long]4
            $cachedConstants['CURLPAUSE_SEND_CONT'] = [long]0
            $cachedConstants['CURLPIPE_HTTP1'] = [long]1
            $cachedConstants['CURLPIPE_MULTIPLEX'] = [long]2
            $cachedConstants['CURLPIPE_NOTHING'] = [long]0
            $cachedConstants['CURLPROTO_ALL'] = [long]4294967295
            $cachedConstants['CURLPROTO_DICT'] = [long]512
            $cachedConstants['CURLPROTO_FILE'] = [long]1024
            $cachedConstants['CURLPROTO_FTP'] = [long]4
            $cachedConstants['CURLPROTO_FTPS'] = [long]8
            $cachedConstants['CURLPROTO_GOPHER'] = [long]33554432
            $cachedConstants['CURLPROTO_HTTP'] = [long]1
            $cachedConstants['CURLPROTO_HTTPS'] = [long]2
            $cachedConstants['CURLPROTO_IMAP'] = [long]4096
            $cachedConstants['CURLPROTO_IMAPS'] = [long]8192
            $cachedConstants['CURLPROTO_LDAP'] = [long]128
            $cachedConstants['CURLPROTO_LDAPS'] = [long]256
            $cachedConstants['CURLPROTO_MQTT'] = [long]268435456
            $cachedConstants['CURLPROTO_POP3'] = [long]16384
            $cachedConstants['CURLPROTO_POP3S'] = [long]32768
            $cachedConstants['CURLPROTO_RTMP'] = [long]524288
            $cachedConstants['CURLPROTO_RTMPE'] = [long]2097152
            $cachedConstants['CURLPROTO_RTMPS'] = [long]8388608
            $cachedConstants['CURLPROTO_RTMPT'] = [long]1048576
            $cachedConstants['CURLPROTO_RTMPTE'] = [long]4194304
            $cachedConstants['CURLPROTO_RTMPTS'] = [long]16777216
            $cachedConstants['CURLPROTO_RTSP'] = [long]262144
            $cachedConstants['CURLPROTO_SCP'] = [long]16
            $cachedConstants['CURLPROTO_SFTP'] = [long]32
            $cachedConstants['CURLPROTO_SMB'] = [long]67108864
            $cachedConstants['CURLPROTO_SMBS'] = [long]134217728
            $cachedConstants['CURLPROTO_SMTP'] = [long]65536
            $cachedConstants['CURLPROTO_SMTPS'] = [long]131072
            $cachedConstants['CURLPROTO_TELNET'] = [long]64
            $cachedConstants['CURLPROTO_TFTP'] = [long]2048
            $cachedConstants['CURLPROXY_HTTP'] = [long]0
            $cachedConstants['CURLPROXY_HTTP_1_0'] = [long]1
            $cachedConstants['CURLPROXY_HTTPS'] = [long]2
            $cachedConstants['CURLPROXY_SOCKS4'] = [long]4
            $cachedConstants['CURLPROXY_SOCKS4A'] = [long]6
            $cachedConstants['CURLPROXY_SOCKS5'] = [long]5
            $cachedConstants['CURLPROXY_SOCKS5_HOSTNAME'] = [long]7
            $cachedConstants['CURLPX_BAD_ADDRESS_TYPE'] = [long]1
            $cachedConstants['CURLPX_BAD_VERSION'] = [long]2
            $cachedConstants['CURLPX_CLOSED'] = [long]3
            $cachedConstants['CURLPX_GSSAPI'] = [long]4
            $cachedConstants['CURLPX_GSSAPI_PERMSG'] = [long]5
            $cachedConstants['CURLPX_GSSAPI_PROTECTION'] = [long]6
            $cachedConstants['CURLPX_IDENTD'] = [long]7
            $cachedConstants['CURLPX_IDENTD_DIFFER'] = [long]8
            $cachedConstants['CURLPX_LONG_HOSTNAME'] = [long]9
            $cachedConstants['CURLPX_LONG_PASSWD'] = [long]10
            $cachedConstants['CURLPX_LONG_USER'] = [long]11
            $cachedConstants['CURLPX_NO_AUTH'] = [long]12
            $cachedConstants['CURLPX_OK'] = [long]0
            $cachedConstants['CURLPX_RECV_ADDRESS'] = [long]13
            $cachedConstants['CURLPX_RECV_AUTH'] = [long]14
            $cachedConstants['CURLPX_RECV_CONNECT'] = [long]15
            $cachedConstants['CURLPX_RECV_REQACK'] = [long]16
            $cachedConstants['CURLPX_REPLY_ADDRESS_TYPE_NOT_SUPPORTED'] = [long]17
            $cachedConstants['CURLPX_REPLY_COMMAND_NOT_SUPPORTED'] = [long]18
            $cachedConstants['CURLPX_REPLY_CONNECTION_REFUSED'] = [long]19
            $cachedConstants['CURLPX_REPLY_GENERAL_SERVER_FAILURE'] = [long]20
            $cachedConstants['CURLPX_REPLY_HOST_UNREACHABLE'] = [long]21
            $cachedConstants['CURLPX_REPLY_NETWORK_UNREACHABLE'] = [long]22
            $cachedConstants['CURLPX_REPLY_NOT_ALLOWED'] = [long]23
            $cachedConstants['CURLPX_REPLY_TTL_EXPIRED'] = [long]24
            $cachedConstants['CURLPX_REPLY_UNASSIGNED'] = [long]25
            $cachedConstants['CURLPX_REQUEST_FAILED'] = [long]26
            $cachedConstants['CURLPX_RESOLVE_HOST'] = [long]27
            $cachedConstants['CURLPX_SEND_AUTH'] = [long]28
            $cachedConstants['CURLPX_SEND_CONNECT'] = [long]29
            $cachedConstants['CURLPX_SEND_REQUEST'] = [long]30
            $cachedConstants['CURLPX_UNKNOWN_FAIL'] = [long]31
            $cachedConstants['CURLPX_UNKNOWN_MODE'] = [long]32
            $cachedConstants['CURLPX_USER_REJECTED'] = [long]33
            $cachedConstants['CURLSHOPT_NONE'] = [long]0
            $cachedConstants['CURLSHOPT_SHARE'] = [long]1
            $cachedConstants['CURLSHOPT_UNSHARE'] = [long]2
            $cachedConstants['CURLSSH_AUTH_AGENT'] = [long]16
            $cachedConstants['CURLSSH_AUTH_ANY'] = [long]4294967295
            $cachedConstants['CURLSSH_AUTH_DEFAULT'] = [long]4294967295
            $cachedConstants['CURLSSH_AUTH_GSSAPI'] = [long]32
            $cachedConstants['CURLSSH_AUTH_HOST'] = [long]4
            $cachedConstants['CURLSSH_AUTH_KEYBOARD'] = [long]8
            $cachedConstants['CURLSSH_AUTH_NONE'] = [long]0
            $cachedConstants['CURLSSH_AUTH_PASSWORD'] = [long]2
            $cachedConstants['CURLSSH_AUTH_PUBLICKEY'] = [long]1
            $cachedConstants['CURLSSLOPT_ALLOW_BEAST'] = [long]1
            $cachedConstants['CURLSSLOPT_AUTO_CLIENT_CERT'] = [long]32
            $cachedConstants['CURLSSLOPT_NATIVE_CA'] = [long]16
            $cachedConstants['CURLSSLOPT_NO_PARTIALCHAIN'] = [long]4
            $cachedConstants['CURLSSLOPT_NO_REVOKE'] = [long]2
            $cachedConstants['CURLSSLOPT_REVOKE_BEST_EFFORT'] = [long]8
            $cachedConstants['CURLUSESSL_ALL'] = [long]3
            $cachedConstants['CURLUSESSL_CONTROL'] = [long]2
            $cachedConstants['CURLUSESSL_NONE'] = [long]0
            $cachedConstants['CURLUSESSL_TRY'] = [long]1
            $cachedConstants['CURLVERSION_NOW'] = [long]11
            $cachedConstants['CURLWS_RAW_MODE'] = [long]1
            $cachedConstants['UPLOAD_ERR_OK'] = [long]0
            $cachedConstants['UPLOAD_ERR_INI_SIZE'] = [long]1
            $cachedConstants['UPLOAD_ERR_FORM_SIZE'] = [long]2
            $cachedConstants['UPLOAD_ERR_PARTIAL'] = [long]3
            $cachedConstants['UPLOAD_ERR_NO_FILE'] = [long]4
            $cachedConstants['UPLOAD_ERR_NO_TMP_DIR'] = [long]6
            $cachedConstants['UPLOAD_ERR_CANT_WRITE'] = [long]7
            $cachedConstants['UPLOAD_ERR_EXTENSION'] = [long]8
            # ext/sodium constants (Windows PHP 8.5.12 - libsodium 1.0.22)
            $cachedConstants['SODIUM_LIBRARY_VERSION'] = To-PhpBytes '1.0.22'
            $cachedConstants['SODIUM_LIBRARY_MAJOR_VERSION'] = [long]26
            $cachedConstants['SODIUM_LIBRARY_MINOR_VERSION'] = [long]4
            $cachedConstants['SODIUM_CRYPTO_AEAD_AES256GCM_KEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_AEAD_AES256GCM_NSECBYTES'] = [long]0
            $cachedConstants['SODIUM_CRYPTO_AEAD_AES256GCM_NPUBBYTES'] = [long]12
            $cachedConstants['SODIUM_CRYPTO_AEAD_AES256GCM_ABYTES'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_AEAD_AEGIS128L_KEYBYTES'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_AEAD_AEGIS128L_NSECBYTES'] = [long]0
            $cachedConstants['SODIUM_CRYPTO_AEAD_AEGIS128L_NPUBBYTES'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_AEAD_AEGIS128L_ABYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_AEAD_AEGIS256_KEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_AEAD_AEGIS256_NSECBYTES'] = [long]0
            $cachedConstants['SODIUM_CRYPTO_AEAD_AEGIS256_NPUBBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_AEAD_AEGIS256_ABYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_KEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_NSECBYTES'] = [long]0
            $cachedConstants['SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_NPUBBYTES'] = [long]8
            $cachedConstants['SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_ABYTES'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_IETF_KEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_IETF_NSECBYTES'] = [long]0
            $cachedConstants['SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_IETF_NPUBBYTES'] = [long]12
            $cachedConstants['SODIUM_CRYPTO_AEAD_CHACHA20POLY1305_IETF_ABYTES'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_AEAD_XCHACHA20POLY1305_IETF_KEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_AEAD_XCHACHA20POLY1305_IETF_NSECBYTES'] = [long]0
            $cachedConstants['SODIUM_CRYPTO_AEAD_XCHACHA20POLY1305_IETF_NPUBBYTES'] = [long]24
            $cachedConstants['SODIUM_CRYPTO_AEAD_XCHACHA20POLY1305_IETF_ABYTES'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_AUTH_BYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_AUTH_KEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_BOX_SEALBYTES'] = [long]48
            $cachedConstants['SODIUM_CRYPTO_BOX_SECRETKEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_BOX_PUBLICKEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_BOX_KEYPAIRBYTES'] = [long]64
            $cachedConstants['SODIUM_CRYPTO_BOX_MACBYTES'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_BOX_NONCEBYTES'] = [long]24
            $cachedConstants['SODIUM_CRYPTO_BOX_SEEDBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_KDF_BYTES_MIN'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_KDF_BYTES_MAX'] = [long]64
            $cachedConstants['SODIUM_CRYPTO_KDF_CONTEXTBYTES'] = [long]8
            $cachedConstants['SODIUM_CRYPTO_KDF_KEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_KX_SEEDBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_KX_SESSIONKEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_KX_PUBLICKEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_KX_SECRETKEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_KX_KEYPAIRBYTES'] = [long]64
            $cachedConstants['SODIUM_CRYPTO_SECRETSTREAM_XCHACHA20POLY1305_ABYTES'] = [long]17
            $cachedConstants['SODIUM_CRYPTO_SECRETSTREAM_XCHACHA20POLY1305_HEADERBYTES'] = [long]24
            $cachedConstants['SODIUM_CRYPTO_SECRETSTREAM_XCHACHA20POLY1305_KEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_SECRETSTREAM_XCHACHA20POLY1305_MESSAGEBYTES_MAX'] = [long]274877906816
            $cachedConstants['SODIUM_CRYPTO_SECRETSTREAM_XCHACHA20POLY1305_TAG_MESSAGE'] = [long]0
            $cachedConstants['SODIUM_CRYPTO_SECRETSTREAM_XCHACHA20POLY1305_TAG_PUSH'] = [long]1
            $cachedConstants['SODIUM_CRYPTO_SECRETSTREAM_XCHACHA20POLY1305_TAG_REKEY'] = [long]2
            $cachedConstants['SODIUM_CRYPTO_SECRETSTREAM_XCHACHA20POLY1305_TAG_FINAL'] = [long]3
            $cachedConstants['SODIUM_CRYPTO_GENERICHASH_BYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_GENERICHASH_BYTES_MIN'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_GENERICHASH_BYTES_MAX'] = [long]64
            $cachedConstants['SODIUM_CRYPTO_GENERICHASH_KEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_GENERICHASH_KEYBYTES_MIN'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_GENERICHASH_KEYBYTES_MAX'] = [long]64
            $cachedConstants['SODIUM_CRYPTO_PWHASH_ALG_ARGON2I13'] = [long]1
            $cachedConstants['SODIUM_CRYPTO_PWHASH_ALG_ARGON2ID13'] = [long]2
            $cachedConstants['SODIUM_CRYPTO_PWHASH_ALG_DEFAULT'] = [long]2
            $cachedConstants['SODIUM_CRYPTO_PWHASH_SALTBYTES'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_PWHASH_STRPREFIX'] = To-PhpBytes '$argon2id$'
            $cachedConstants['SODIUM_CRYPTO_PWHASH_OPSLIMIT_INTERACTIVE'] = [long]2
            $cachedConstants['SODIUM_CRYPTO_PWHASH_MEMLIMIT_INTERACTIVE'] = [long]67108864
            $cachedConstants['SODIUM_CRYPTO_PWHASH_OPSLIMIT_MODERATE'] = [long]3
            $cachedConstants['SODIUM_CRYPTO_PWHASH_MEMLIMIT_MODERATE'] = [long]268435456
            $cachedConstants['SODIUM_CRYPTO_PWHASH_OPSLIMIT_SENSITIVE'] = [long]4
            $cachedConstants['SODIUM_CRYPTO_PWHASH_MEMLIMIT_SENSITIVE'] = [long]1073741824
            $cachedConstants['SODIUM_CRYPTO_PWHASH_SCRYPTSALSA208SHA256_SALTBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_PWHASH_SCRYPTSALSA208SHA256_STRPREFIX'] = To-PhpBytes '$7$'
            $cachedConstants['SODIUM_CRYPTO_PWHASH_SCRYPTSALSA208SHA256_OPSLIMIT_INTERACTIVE'] = [long]524288
            $cachedConstants['SODIUM_CRYPTO_PWHASH_SCRYPTSALSA208SHA256_MEMLIMIT_INTERACTIVE'] = [long]16777216
            $cachedConstants['SODIUM_CRYPTO_PWHASH_SCRYPTSALSA208SHA256_OPSLIMIT_SENSITIVE'] = [long]33554432
            $cachedConstants['SODIUM_CRYPTO_PWHASH_SCRYPTSALSA208SHA256_MEMLIMIT_SENSITIVE'] = [long]1073741824
            $cachedConstants['SODIUM_CRYPTO_SCALARMULT_BYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_SCALARMULT_SCALARBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_SHORTHASH_BYTES'] = [long]8
            $cachedConstants['SODIUM_CRYPTO_SHORTHASH_KEYBYTES'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_SECRETBOX_KEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_SECRETBOX_MACBYTES'] = [long]16
            $cachedConstants['SODIUM_CRYPTO_SECRETBOX_NONCEBYTES'] = [long]24
            $cachedConstants['SODIUM_CRYPTO_SIGN_BYTES'] = [long]64
            $cachedConstants['SODIUM_CRYPTO_SIGN_SEEDBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_SIGN_PUBLICKEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_SIGN_SECRETKEYBYTES'] = [long]64
            $cachedConstants['SODIUM_CRYPTO_SIGN_KEYPAIRBYTES'] = [long]96
            $cachedConstants['SODIUM_CRYPTO_STREAM_NONCEBYTES'] = [long]24
            $cachedConstants['SODIUM_CRYPTO_STREAM_KEYBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_STREAM_XCHACHA20_NONCEBYTES'] = [long]24
            $cachedConstants['SODIUM_CRYPTO_STREAM_XCHACHA20_KEYBYTES'] = [long]32
            $cachedConstants['SODIUM_BASE64_VARIANT_ORIGINAL'] = [long]1
            $cachedConstants['SODIUM_BASE64_VARIANT_ORIGINAL_NO_PADDING'] = [long]3
            $cachedConstants['SODIUM_BASE64_VARIANT_URLSAFE'] = [long]5
            $cachedConstants['SODIUM_BASE64_VARIANT_URLSAFE_NO_PADDING'] = [long]7
            $cachedConstants['SODIUM_CRYPTO_SCALARMULT_RISTRETTO255_BYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_SCALARMULT_RISTRETTO255_SCALARBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_CORE_RISTRETTO255_BYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_CORE_RISTRETTO255_HASHBYTES'] = [long]64
            $cachedConstants['SODIUM_CRYPTO_CORE_RISTRETTO255_SCALARBYTES'] = [long]32
            $cachedConstants['SODIUM_CRYPTO_CORE_RISTRETTO255_NONREDUCEDSCALARBYTES'] = [long]64
            # password_* constants (PHP 8.5.12 standard)
            $cachedConstants['PASSWORD_DEFAULT'] = To-PhpBytes '2y'
            $cachedConstants['PASSWORD_BCRYPT'] = To-PhpBytes '2y'
            $cachedConstants['PASSWORD_BCRYPT_DEFAULT_COST'] = [long]12
            $cachedConstants['PASSWORD_ARGON2I'] = To-PhpBytes 'argon2i'
            $cachedConstants['PASSWORD_ARGON2ID'] = To-PhpBytes 'argon2id'
            $cachedConstants['PASSWORD_ARGON2_PROVIDER'] = To-PhpBytes 'standard'
            $cachedConstants['PASSWORD_ARGON2_DEFAULT_MEMORY_COST'] = [long]65536
            $cachedConstants['PASSWORD_ARGON2_DEFAULT_TIME_COST'] = [long]4
            $cachedConstants['PASSWORD_ARGON2_DEFAULT_THREADS'] = [long]1
            $script:ALLPhpConstantsCacheV11 = $cachedConstants
        }
        $phpConstants = $script:ALLPhpConstantsCacheV11

        # Names backed by the builtin dispatcher below. Unlike declarations collected while
        # parsing, these functions exist before execution, even if a call raises an exception.
        if (($isCli -and $null -eq $script:ALLPhpBuiltinNamesCliV24) -or
            (-not $isCli -and $null -eq $script:ALLPhpBuiltinNamesNonCliV24)) {
            $builtNames = [System.Collections.Generic.HashSet[string]]::new([AllPhp.ValidTextSymbols.Comparers]::Ascii)
            foreach ($builtinName in @(
                'get_included_files','get_required_files','get_include_path','set_include_path',
                'base64_encode','base64_decode','bin2hex','json_encode','json_decode','json_validate','json_last_error','json_last_error_msg','quoted_printable_decode','count','strlen',
                'strtoupper','strtolower','trim','abs','array_sum','array_key_exists','is_array',
                'is_string','is_bool','array_push','array_pop','array_shift','array_unshift',
                'array_reverse','array_merge','array_merge_recursive','array_slice','array_keys','array_values',
                'array_key_first','array_key_last','array_first','array_last','in_array',
                'str_contains','str_starts_with','str_ends_with','strpos','strstr','strchr','stristr','substr','str_replace',
                'explode','implode','join','print_r','define','defined','constant','assert','clone',
                'error_reporting','error_get_last','error_clear_last','ini_set','ini_alter','ini_get','ini_restore','ini_parse_quantity','parse_ini_string','assert_options','set_error_handler','restore_error_handler','get_error_handler',
                'set_exception_handler','restore_exception_handler','get_exception_handler','php_ini_loaded_file','php_ini_scanned_files',
                'extension_loaded','get_loaded_extensions','trigger_error','user_error','header','headers_sent',
                'str_repeat','function_exists','call_user_func','call_user_func_array','forward_static_call','forward_static_call_array','get_class','get_called_class',
                'var_dump','debug_zval_dump','gettype','is_int','is_integer','is_long','is_float','is_double',
                'is_null','is_numeric','intval','floatval','doubleval','boolval','intdiv','fdiv',
                'pow','sqrt','floor','ceil','is_nan','is_infinite','is_finite','strval',
                'sizeof','is_scalar','is_object','is_callable','is_iterable','is_countable','get_debug_type','settype',
                'min','max','round','exp','log','log10','sin','cos','tan','pi','deg2rad','rad2deg','hypot',
                'rand','mt_rand','random_int','random_bytes','srand','mt_srand','lcg_value','mt_getrandmax','getrandmax','array_rand','shuffle','pack','unpack',
                'filter_has_var','filter_input','filter_var','filter_input_array','filter_var_array','filter_list','filter_id',
                'md5','md5_file','sha1','crc32','hash','hash_file','hash_hmac','hash_hmac_file','hash_init','hash_update','hash_update_stream','hash_update_file','hash_final','hash_copy','hash_algos','hash_hmac_algos','hash_pbkdf2','hash_equals','hash_hkdf','levenshtein','soundex','str_rot13','str_shuffle',
                'sprintf','printf','vsprintf','vprintf','fprintf','number_format','ord','chr','hex2bin','dechex','decbin','nl2br',
                'urlencode','urldecode','rawurlencode','rawurldecode','parse_str','htmlspecialchars','htmlentities','htmlspecialchars_decode',
                'ucfirst','lcfirst','ucwords','strrev','str_pad','str_split','stripos','strrpos','strripos','str_ireplace','strtok','strrchr','uniqid','usleep',
                'ltrim','rtrim','chop','substr_count','substr_replace','strcmp','strcasecmp','strncmp','strncasecmp','strnatcmp','strnatcasecmp','chunk_split','wordwrap','quotemeta','addslashes','addcslashes','stripslashes',
                'array_map','array_filter','array_reduce','array_unique','array_search','array_combine','array_chunk','array_column',
                'array_fill','array_fill_keys','array_flip','array_diff','array_diff_key','array_diff_assoc','array_intersect','array_intersect_key',
                'array_pad','array_product','array_replace','array_splice','array_is_list','array_find','array_find_key','array_any','array_all',
                'array_change_key_case','array_count_values','range','sort','rsort','asort','arsort','ksort','krsort','usort','uasort','uksort','array_multisort',
                'current','pos','key','next','prev','reset','end','array_walk','array_walk_recursive',
                'ob_start','ob_get_contents','ob_end_clean','ob_get_clean','ob_clean','ob_flush','ob_end_flush','ob_get_flush','ob_get_length','ob_get_level','ob_get_status','ob_list_handlers','flush','ob_implicit_flush','output_add_rewrite_var','phpcredits','stream_isatty','sapi_windows_vt100_support',
                'get_declared_classes','get_declared_interfaces','get_declared_traits','get_defined_functions','get_defined_constants','get_defined_vars',
                'zend_version','phpversion','php_sapi_name','debug_backtrace','debug_print_backtrace','set_time_limit','register_shutdown_function','register_tick_function','unregister_tick_function',
                'memory_get_usage','memory_get_peak_usage','memory_reset_peak_usage','gc_collect_cycles','gc_enable','gc_disable','gc_enabled','gc_status',
                'date_default_timezone_set','date_default_timezone_get','time','mktime','gmmktime','date','gmdate','microtime','hrtime','strtotime','date_diff','checkdate','setlocale','localeconv',
                'fopen','fclose','fseek','fread','dirname','file_get_contents','file_put_contents','file','php_strip_whitespace','unlink','getenv','stream_wrapper_register','stream_wrapper_unregister','stream_get_contents',
                'getcwd','chdir','mkdir','rmdir','opendir','readdir','closedir','rewinddir','scandir','dir',
                'file_exists','is_dir','is_file','is_link','is_readable','is_writable','is_writeable','is_executable',
                'stat','lstat','filesize','filetype','fileatime','filectime','filemtime','fileperms','fileowner','filegroup','fileinode',
                'chmod','copy','rename','touch','realpath','tempnam','disk_free_space','diskfreespace','glob','parse_ini_file','error_log','sys_get_temp_dir',
                'highlight_string','show_source','highlight_file',
                'compact','extract','iterator_to_array','iterator_count',
                'preg_match','preg_match_all','preg_replace','preg_filter','preg_replace_callback','preg_replace_callback_array','preg_split','preg_quote','preg_grep','preg_last_error','preg_last_error_msg',
                'class_exists','interface_exists','trait_exists','enum_exists','class_alias','class_implements','class_parents','method_exists','property_exists',
                'is_a','is_subclass_of','get_parent_class','get_class_methods','get_class_vars','get_object_vars','get_mangled_object_vars','spl_object_id','spl_object_hash',
                'spl_autoload_register','spl_autoload_unregister','spl_autoload_functions','spl_autoload_call','spl_autoload','spl_autoload_extensions',
                'basename','fwrite','fputs','is_resource','escapeshellarg','exec','shell_exec','strtr','var_export','serialize','unserialize','func_num_args','func_get_args','func_get_arg','version_compare',
                'html_entity_decode','header_register_callback','stream_context_create','stream_filter_append','sleep','usleep','proc_open','proc_get_status','proc_terminate','proc_close','dl','fsockopen',
                'base_convert','putenv','strip_tags','similar_text','feof','fgets','ftell','rewind','fflush','flock','fstat','ftruncate','fpassthru','stream_copy_to_stream','stream_filter_remove','stream_set_chunk_size','get_resource_type','get_resource_id','get_resources','stream_get_meta_data',
                'get_extension_funcs','sscanf','stream_filter_register','stream_bucket_make_writeable','stream_bucket_append','stream_bucket_new','readfile','getimagesize',
                'exif_read_data','exif_thumbnail','exif_imagetype','exif_tagname','popen','pclose',
                'finfo_open','finfo_close','finfo_set_flags','finfo_file','finfo_buffer','mime_content_type',
                'textdomain','gettext','_','dgettext','dcgettext','bindtextdomain','ngettext','dngettext','dcngettext','bind_textdomain_codeset',
                'shmop_open','shmop_read','shmop_close','shmop_size','shmop_write','shmop_delete','ftok',
                'dba_open','dba_popen','dba_close','dba_exists','dba_fetch','dba_insert','dba_replace','dba_delete','dba_firstkey','dba_nextkey','dba_key_split','dba_handlers','dba_list','dba_optimize','dba_sync',
                'sem_get','sem_acquire','sem_release','sem_remove',
                'msg_get_queue','msg_send','msg_receive','msg_remove_queue','msg_stat_queue','msg_set_queue','msg_queue_exists',
                'shm_attach','shm_detach','shm_has_var','shm_put_var','shm_get_var','shm_remove_var','shm_remove',
                'getmyuid','getmygid','getmypid',
                'posix_access','posix_ctermid','posix_eaccess','posix_errno','posix_fpathconf','posix_get_last_error','posix_getcwd','posix_getegid','posix_geteuid','posix_getgid','posix_getgrgid','posix_getgrnam','posix_getgroups','posix_getlogin','posix_getpgid','posix_getpgrp','posix_getpid','posix_getppid','posix_getpwnam','posix_getpwuid','posix_getrlimit','posix_getsid','posix_getuid','posix_initgroups','posix_isatty','posix_kill','posix_mkfifo','posix_mknod','posix_pathconf','posix_setegid','posix_seteuid','posix_setgid','posix_setpgid','posix_setrlimit','posix_setsid','posix_setuid','posix_strerror','posix_sysconf','posix_times','posix_ttyname','posix_uname',
                'socket_select','socket_create_listen','socket_accept','socket_set_nonblock','socket_set_block','socket_listen','socket_close','socket_write','socket_read','socket_getsockname','socket_getpeername','socket_create','socket_connect','socket_strerror','socket_bind','socket_recv','socket_send','socket_recvfrom','socket_sendto','socket_get_option','socket_getopt','socket_set_option','socket_setopt','socket_create_pair','socket_shutdown','socket_last_error','socket_clear_error','socket_import_stream','socket_export_stream','socket_sendmsg','socket_recvmsg','socket_cmsg_space','socket_addrinfo_lookup','socket_addrinfo_connect','socket_addrinfo_bind','socket_addrinfo_explain','socket_wsaprotocol_info_export','socket_wsaprotocol_info_import','socket_wsaprotocol_info_release',
                'stream_set_blocking','stream_socket_server','stream_socket_pair','stream_socket_client',
                'tidy_parse_string','tidy_get_error_buffer','tidy_get_output','tidy_parse_file','tidy_clean_repair','tidy_repair_string','tidy_repair_file','tidy_diagnose','tidy_get_release','tidy_get_opt_doc','tidy_get_config','tidy_get_status','tidy_get_html_ver','tidy_is_xhtml','tidy_is_xml','tidy_error_count','tidy_warning_count','tidy_access_count','tidy_config_count','tidy_getopt','tidy_get_root','tidy_get_html','tidy_get_head','tidy_get_body','ob_tidyhandler',
                'enchant_broker_init','enchant_broker_free','enchant_broker_get_error','enchant_broker_set_dict_path','enchant_broker_get_dict_path','enchant_broker_list_dicts','enchant_broker_request_dict','enchant_broker_request_pwl_dict','enchant_broker_free_dict','enchant_broker_dict_exists','enchant_broker_set_ordering','enchant_broker_describe','enchant_dict_quick_check','enchant_dict_check','enchant_dict_suggest','enchant_dict_add','enchant_dict_remove','enchant_dict_add_to_personal','enchant_dict_add_to_session','enchant_dict_remove_from_session','enchant_dict_is_added','enchant_dict_is_in_session','enchant_dict_store_replacement','enchant_dict_get_error','enchant_dict_describe',
                'gd_info','imageloadfont','imagesetstyle','imagecreatetruecolor','imageistruecolor','imagetruecolortopalette','imagepalettetotruecolor','imagecolormatch','imagesetthickness','imagefilledellipse','imagefilledarc','imagealphablending','imagesavealpha','imagelayereffect','imagecolorallocatealpha','imagecolorresolvealpha','imagecolorclosestalpha','imagecolorexactalpha','imagecopyresampled','imagegrabwindow','imagegrabscreen','imagerotate','imagesettile','imagesetbrush','imagecreate','imagetypes','imagecreatefromstring','imagecreatefromgif','imagecreatefromjpeg','imagecreatefrompng','imagecreatefromxbm','imagecreatefromxpm','imagecreatefromwbmp','imagecreatefromgd','imagecreatefromgd2','imagecreatefromgd2part','imagecreatefrombmp','imagecreatefromtga','imagexbm','imagegif','imagepng','imagejpeg','imagewbmp','imagegd','imagegd2','imagebmp','imagedestroy','imagecolorallocate','imagepalettecopy','imagecolorat','imagecolorclosest','imagecolorclosesthwb','imagecolordeallocate','imagecolorresolve','imagecolorexact','imagecolorset','imagecolorsforindex','imagegammacorrect','imagesetpixel','imageline','imagedashedline','imagerectangle','imagefilledrectangle','imagearc','imageellipse','imagefilltoborder','imagefill','imagecolorstotal','imagecolortransparent','imageinterlace','imagepolygon','imageopenpolygon','imagefilledpolygon','imagefontwidth','imagefontheight','imagechar','imagecharup','imagestring','imagestringup','imagecopy','imagecopymerge','imagecopymergegray','imagecopyresized','imagesx','imagesy','imagesetclip','imagegetclip','imageftbbox','imagefttext','imagettfbbox','imagettftext','imagefilter','imageconvolution','imageflip','imageantialias','imagecrop','imagecropauto','imagescale','imageaffine','imageaffinematrixget','imageaffinematrixconcat','imagegetinterpolation','imagesetinterpolation','imageresolution','getimagesizefromstring',
                'sodium_crypto_aead_aes256gcm_is_available','sodium_crypto_aead_aes256gcm_decrypt','sodium_crypto_aead_aes256gcm_encrypt','sodium_crypto_aead_aes256gcm_keygen','sodium_crypto_aead_aegis128l_decrypt','sodium_crypto_aead_aegis128l_encrypt','sodium_crypto_aead_aegis128l_keygen','sodium_crypto_aead_aegis256_decrypt','sodium_crypto_aead_aegis256_encrypt','sodium_crypto_aead_aegis256_keygen','sodium_crypto_aead_chacha20poly1305_decrypt','sodium_crypto_aead_chacha20poly1305_encrypt','sodium_crypto_aead_chacha20poly1305_keygen','sodium_crypto_aead_chacha20poly1305_ietf_decrypt','sodium_crypto_aead_chacha20poly1305_ietf_encrypt','sodium_crypto_aead_chacha20poly1305_ietf_keygen','sodium_crypto_aead_xchacha20poly1305_ietf_decrypt','sodium_crypto_aead_xchacha20poly1305_ietf_keygen','sodium_crypto_aead_xchacha20poly1305_ietf_encrypt','sodium_crypto_auth','sodium_crypto_auth_keygen','sodium_crypto_auth_verify','sodium_crypto_box','sodium_crypto_box_keypair','sodium_crypto_box_seed_keypair','sodium_crypto_box_keypair_from_secretkey_and_publickey','sodium_crypto_box_open','sodium_crypto_box_publickey','sodium_crypto_box_publickey_from_secretkey','sodium_crypto_box_seal','sodium_crypto_box_seal_open','sodium_crypto_box_secretkey','sodium_crypto_core_ristretto255_add','sodium_crypto_core_ristretto255_from_hash','sodium_crypto_core_ristretto255_is_valid_point','sodium_crypto_core_ristretto255_random','sodium_crypto_core_ristretto255_scalar_add','sodium_crypto_core_ristretto255_scalar_complement','sodium_crypto_core_ristretto255_scalar_invert','sodium_crypto_core_ristretto255_scalar_mul','sodium_crypto_core_ristretto255_scalar_negate','sodium_crypto_core_ristretto255_scalar_random','sodium_crypto_core_ristretto255_scalar_reduce','sodium_crypto_core_ristretto255_scalar_sub','sodium_crypto_core_ristretto255_sub','sodium_crypto_kx_keypair','sodium_crypto_kx_publickey','sodium_crypto_kx_secretkey','sodium_crypto_kx_seed_keypair','sodium_crypto_kx_client_session_keys','sodium_crypto_kx_server_session_keys','sodium_crypto_generichash','sodium_crypto_generichash_keygen','sodium_crypto_generichash_init','sodium_crypto_generichash_update','sodium_crypto_generichash_final','sodium_crypto_kdf_derive_from_key','sodium_crypto_kdf_keygen','sodium_crypto_pwhash','sodium_crypto_pwhash_str','sodium_crypto_pwhash_str_verify','sodium_crypto_pwhash_str_needs_rehash','sodium_crypto_pwhash_scryptsalsa208sha256','sodium_crypto_pwhash_scryptsalsa208sha256_str','sodium_crypto_pwhash_scryptsalsa208sha256_str_verify','sodium_crypto_scalarmult','sodium_crypto_scalarmult_ristretto255','sodium_crypto_scalarmult_ristretto255_base','sodium_crypto_secretbox','sodium_crypto_secretbox_keygen','sodium_crypto_secretbox_open','sodium_crypto_secretstream_xchacha20poly1305_keygen','sodium_crypto_secretstream_xchacha20poly1305_init_push','sodium_crypto_secretstream_xchacha20poly1305_push','sodium_crypto_secretstream_xchacha20poly1305_init_pull','sodium_crypto_secretstream_xchacha20poly1305_pull','sodium_crypto_secretstream_xchacha20poly1305_rekey','sodium_crypto_shorthash','sodium_crypto_shorthash_keygen','sodium_crypto_sign','sodium_crypto_sign_detached','sodium_crypto_sign_ed25519_pk_to_curve25519','sodium_crypto_sign_ed25519_sk_to_curve25519','sodium_crypto_sign_keypair','sodium_crypto_sign_keypair_from_secretkey_and_publickey','sodium_crypto_sign_open','sodium_crypto_sign_publickey','sodium_crypto_sign_secretkey','sodium_crypto_sign_publickey_from_secretkey','sodium_crypto_sign_seed_keypair','sodium_crypto_sign_verify_detached','sodium_crypto_stream','sodium_crypto_stream_keygen','sodium_crypto_stream_xor','sodium_crypto_stream_xchacha20','sodium_crypto_stream_xchacha20_keygen','sodium_crypto_stream_xchacha20_xor','sodium_crypto_stream_xchacha20_xor_ic','sodium_add','sodium_compare','sodium_increment','sodium_memcmp','sodium_memzero','sodium_pad','sodium_unpad','sodium_bin2hex','sodium_hex2bin','sodium_bin2base64','sodium_base642bin','sodium_crypto_scalarmult_base',
                'password_hash','password_verify','password_needs_rehash','password_get_info','password_algos',
                'curl_close','curl_copy_handle','curl_errno','curl_error','curl_escape','curl_unescape','curl_multi_setopt','curl_exec','curl_file_create','curl_getinfo','curl_init','curl_upkeep','curl_multi_add_handle','curl_multi_get_handles','curl_multi_close','curl_multi_errno','curl_multi_exec','curl_multi_getcontent','curl_multi_info_read','curl_multi_init','curl_multi_remove_handle','curl_multi_select','curl_multi_strerror','curl_pause','curl_reset','curl_setopt_array','curl_setopt','curl_share_close','curl_share_errno','curl_share_init','curl_share_setopt','curl_share_strerror','curl_share_init_persistent','curl_strerror','curl_version',
                'http_response_code',
                'ctype_alnum','ctype_alpha','ctype_cntrl','ctype_digit','ctype_graph','ctype_lower','ctype_print','ctype_punct','ctype_space','ctype_upper','ctype_xdigit',
                'token_get_all','token_name','__all_php_tokenize',
                'bcadd','bcsub','bcmul','bcdiv','bcmod','bcdivmod','bcpowmod','bcpow','bcsqrt','bccomp','bcscale','bcfloor','bcceil','bcround',
                'cal_days_in_month','cal_from_jd','cal_info','cal_to_jd','easter_date','easter_days','frenchtojd','gregoriantojd','jddayofweek','jdmonthname','jdtofrench','jdtogregorian','jdtojewish','jdtojulian','jdtounix','jewishtojd','juliantojd','unixtojd',
                'xmlwriter_open_uri','xmlwriter_open_memory','xmlwriter_set_indent','xmlwriter_set_indent_string','xmlwriter_start_comment','xmlwriter_end_comment','xmlwriter_start_attribute','xmlwriter_end_attribute','xmlwriter_write_attribute','xmlwriter_start_attribute_ns','xmlwriter_write_attribute_ns','xmlwriter_start_element','xmlwriter_end_element','xmlwriter_full_end_element','xmlwriter_start_element_ns','xmlwriter_write_element','xmlwriter_write_element_ns','xmlwriter_start_pi','xmlwriter_end_pi','xmlwriter_write_pi','xmlwriter_start_cdata','xmlwriter_end_cdata','xmlwriter_write_cdata','xmlwriter_text','xmlwriter_write_raw','xmlwriter_start_document','xmlwriter_end_document','xmlwriter_write_comment','xmlwriter_start_dtd','xmlwriter_end_dtd','xmlwriter_write_dtd','xmlwriter_start_dtd_element','xmlwriter_end_dtd_element','xmlwriter_write_dtd_element','xmlwriter_start_dtd_attlist','xmlwriter_end_dtd_attlist','xmlwriter_write_dtd_attlist','xmlwriter_start_dtd_entity','xmlwriter_end_dtd_entity','xmlwriter_write_dtd_entity','xmlwriter_output_memory','xmlwriter_flush',
                'iconv','iconv_strlen','iconv_substr','iconv_strpos','iconv_strrpos','iconv_mime_encode','iconv_mime_decode','iconv_mime_decode_headers','iconv_set_encoding','iconv_get_encoding','ob_iconv_handler',
                'libxml_set_streams_context','libxml_use_internal_errors','libxml_get_last_error','libxml_get_errors','libxml_clear_errors','libxml_disable_entity_loader','libxml_set_external_entity_loader','libxml_get_external_entity_loader',
                'xml_parser_create','xml_parser_create_ns','xml_set_object','xml_set_element_handler','xml_set_character_data_handler','xml_set_processing_instruction_handler','xml_set_default_handler','xml_set_unparsed_entity_decl_handler','xml_set_notation_decl_handler','xml_set_external_entity_ref_handler','xml_set_start_namespace_decl_handler','xml_set_end_namespace_decl_handler','xml_parse','xml_parse_into_struct','xml_get_error_code','xml_error_string','xml_get_current_line_number','xml_get_current_column_number','xml_get_current_byte_index','xml_parser_free','xml_parser_set_option','xml_parser_get_option','phpinfo',
                'ob_gzhandler','zlib_get_coding_type','gzfile','gzopen','readgzfile','zlib_encode','zlib_decode','gzdeflate','gzencode','gzcompress','gzinflate','gzdecode','gzuncompress','gzwrite','gzputs','gzrewind','gzclose','gzeof','gzgetc','gzpassthru','gzseek','gztell','gzread','gzgets','deflate_init','deflate_add','inflate_init','inflate_add','inflate_get_status','inflate_get_read_len',
                'gmp_init','gmp_import','gmp_export','gmp_intval','gmp_strval','gmp_add','gmp_sub','gmp_mul','gmp_div_qr','gmp_div_q','gmp_div_r','gmp_div','gmp_mod','gmp_divexact','gmp_neg','gmp_abs','gmp_fact','gmp_sqrt','gmp_sqrtrem','gmp_root','gmp_rootrem','gmp_pow','gmp_powm','gmp_perfect_square','gmp_perfect_power','gmp_prob_prime','gmp_gcd','gmp_gcdext','gmp_lcm','gmp_invert','gmp_jacobi','gmp_legendre','gmp_kronecker','gmp_cmp','gmp_sign','gmp_random_seed','gmp_random_bits','gmp_random_range','gmp_and','gmp_or','gmp_com','gmp_xor','gmp_setbit','gmp_clrbit','gmp_testbit','gmp_scan0','gmp_scan1','gmp_popcount','gmp_hamdist','gmp_nextprime','gmp_binomial',
                'bzopen','bzread','bzwrite','bzflush','bzclose','bzerrno','bzerrstr','bzerror','bzcompress','bzdecompress',
                'zip_open','zip_close','zip_read','zip_entry_open','zip_entry_close','zip_entry_read','zip_entry_name','zip_entry_filesize','zip_entry_compressedsize','zip_entry_compressionmethod',
                'simplexml_load_file','simplexml_load_string','simplexml_import_dom',
                'pdo_drivers','tmpfile','clearstatcache','pathinfo',
                'headers_list','output_reset_rewrite_vars',
                'session_name','session_module_name','session_save_path','session_id','session_create_id','session_regenerate_id','session_decode','session_encode','session_destroy','session_unset','session_gc','session_get_cookie_params','session_set_cookie_params','session_write_close','session_commit','session_abort','session_reset','session_status','session_register_shutdown','session_set_save_handler','session_cache_limiter','session_cache_expire','session_start',
                'readline','readline_info','readline_add_history','readline_clear_history','readline_list_history','readline_read_history','readline_write_history','readline_completion_function','readline_callback_handler_install','readline_callback_read_char','readline_callback_handler_remove','readline_redisplay','readline_on_new_line',
                'mb_convert_encoding','mb_strlen','mb_substr','mb_strcut','mb_strpos','mb_strrpos','mb_stripos','mb_strripos','mb_strstr','mb_stristr','mb_strrchr','mb_strrichr','mb_substr_count','mb_str_split','mb_strwidth','mb_strimwidth','mb_str_pad','mb_trim','mb_ltrim','mb_rtrim','mb_ucfirst','mb_lcfirst','mb_ord','mb_chr','mb_scrub','mb_check_encoding','mb_convert_case','mb_strtoupper','mb_strtolower','mb_convert_kana','mb_convert_variables','mb_detect_encoding','mb_detect_order','mb_internal_encoding','mb_substitute_character','mb_language','mb_http_input','mb_http_output','mb_get_info','mb_list_encodings','mb_encoding_aliases','mb_preferred_mime_name','mb_encode_numericentity','mb_decode_numericentity','mb_encode_mimeheader','mb_decode_mimeheader','mb_parse_str','mb_output_handler','mb_send_mail','mb_regex_encoding','mb_regex_set_options','mb_ereg','mb_eregi','mb_ereg_match','mb_ereg_replace','mb_eregi_replace','mb_ereg_replace_callback','mb_split','mb_ereg_search','mb_ereg_search_init','mb_ereg_search_pos','mb_ereg_search_regs','mb_ereg_search_getpos','mb_ereg_search_setpos','mb_ereg_search_getregs',
                'all_eval','all_call','__all_inline_exec'
            )) { [void]$builtNames.Add($builtinName) }
            if ($isCli) {
                [void]$builtNames.Add('exit')
                [void]$builtNames.Add('die')
                $script:ALLPhpBuiltinNamesCliV24 = $builtNames
            } else {
                $script:ALLPhpBuiltinNamesNonCliV24 = $builtNames
            }
        }
        if ($isCli) { $phpBuiltinNames = $script:ALLPhpBuiltinNamesCliV24 } else { $phpBuiltinNames = $script:ALLPhpBuiltinNamesNonCliV24 }

        if ($null -eq $script:ALLPhpNullsafeSentinel) {
            $script:ALLPhpNullsafeSentinel = [pscustomobject]@{ PhpType='nullsafe_short_circuit' }
        }
        function Invoke-PhpChainBaseExpr($baseNode) {
            $isParen = ($null -ne $baseNode -and $baseNode.PSObject.Properties['Parenthesized'] -and [bool]$baseNode.Parenthesized)
            if ($isParen) {
                $prevD = [int]$state['NullsafeChainDepth']
                $state['NullsafeChainDepth'] = 0
                try { return (Invoke-PhpExpr $baseNode) }
                finally { $state['NullsafeChainDepth'] = $prevD }
            }
            $state['NullsafeChainDepth'] = [int]$state['NullsafeChainDepth'] + 1
            try { return (Invoke-PhpExpr $baseNode) }
            finally { $state['NullsafeChainDepth'] = [int]$state['NullsafeChainDepth'] - 1 }
        }
        function Return-PhpNullsafeShortCircuit {
            if ([int]$state['NullsafeChainDepth'] -gt 0) { return $script:ALLPhpNullsafeSentinel }
            return $null
        }
        # Tokenize before parsing. Unknown characters produce an error, never disappear.
        $pattern = '(?:[ \t\r\n]+|//[^\r\n]*|\#\[|\#(?!\[)[^\r\n]*|/\*[\s\S]*?\*/|"(?:\\.|[^"\\])*"|''(?:\\.|[^''\\])*''|`(?:\\.|[^`\\])*`|\${2,}[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*|\$[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*|\$(?=\$|\{)|0[xX][0-9a-fA-F]+(?:_[0-9a-fA-F]+)*|0[bB][01]+(?:_[01]+)*|0[oO][0-7]+(?:_[0-7]+)*|(?:(?:[0-9]+(?:_[0-9]+)*\.(?:[0-9]+(?:_[0-9]+)*)?|\.[0-9]+(?:_[0-9]+)*)(?:[eE][+-]?[0-9]+(?:_[0-9]+)*)?|[0-9]+(?:_[0-9]+)*(?:[eE][+-]?[0-9]+(?:_[0-9]+)*)?)|(?i:(?:public|protected|private)\(set\))|\\?[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*(?:\\[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*)*\\?|<=>|<>|\|>|::|\.\.\.|<<=|>>=|<<|>>|===|!==|==|!=|<=|>=|&&|\|\||=>|->|\*\*=|\*\*|\?\?=|\?\?|\?->|\+\+|--|\*=|/=|%=|&=|\|=|\^=|\+=|-=|\.=|[+\-*/%.=<>!?:;{},()\[\]&|^~@\\])'
        if ($null -eq $script:ALLPhpTokenRxV9) { $script:ALLPhpTokenRxV9 = [regex]::new('\G' + $pattern, [Text.RegularExpressions.RegexOptions]::Compiled) }
        $rx = $script:ALLPhpTokenRxV9
        $phpLiteralUtf8 = [Text.UTF8Encoding]::new($false,$true)
        function Throw-PhpLiteralParseError([string]$message,[long]$line) {
            $state.SourceCompileDiagnostic=[pscustomobject]@{Type='ParseError';Reason='string_literal';Message=$message;SourcePath=$state.ScriptName;Line=$line}
            if ($isCli) {
                $CliContext['CompileError']=[pscustomobject]@{
                    Type='ParseError'; Reason='string_literal'; Message=$message
                    SourcePath=$state.ScriptName; Line=$line
                }
            }
            throw ('ALL PHP: '+$message)
        }
        $phpLiteralLatin1 = [System.Text.Encoding]::GetEncoding(28591)
        function ConvertTo-PhpLiteralBytes([string]$text) {
            if ([string]::IsNullOrEmpty($text)) { return ,([byte[]]@()) }
            if ($null -ne $state -and $state.ContainsKey('SourceIsRawBytes') -and [bool]$state['SourceIsRawBytes']) {
                return ,($phpLiteralLatin1.GetBytes($text))
            }
            $u8 = $phpLiteralUtf8.GetBytes($text)
            if ($null -ne $state -and $state.ContainsKey('SourceInternalEncoding') -and -not [string]::IsNullOrEmpty([string]$state['SourceInternalEncoding'])) {
                $tEnc = [string]$state['SourceInternalEncoding']
                if ($tEnc -cne 'UTF-8' -and ('AllPhp.MbstringCore.MbOps' -as [type])) {
                    $subM = if ($state.ContainsKey('MbstringState') -and $null -ne $state['MbstringState']) { [int]$state['MbstringState'].SubMode } else { 0 }
                    $subC = if ($state.ContainsKey('MbstringState') -and $null -ne $state['MbstringState']) { [int]$state['MbstringState'].SubChar } else { 0x3F }
                    $cr = [AllPhp.MbstringCore.MbOps]::ConvertEncoding($u8, $tEnc, 'UTF-8', $subM, $subC)
                    if ($null -ne $cr -and $null -ne $cr.Bytes) { return ,($cr.Bytes) }
                }
            }
            return ,($u8)
        }
        function Add-PhpLiteralText($bytes,[string]$text) {
            foreach ($b in (ConvertTo-PhpLiteralBytes $text)) { [void]$bytes.Add($b) }
        }
        function Read-PhpDocToken([string]$text,[int]$offset,[long]$line) {
            $start=$offset
            if ($offset -ge $text.Length) { return $null }
            if (($text[$offset] -ceq 'b' -or $text[$offset] -ceq 'B') -and $offset+1 -lt $text.Length) {
                if ($text[$offset+1] -ceq '"' -or $text[$offset+1] -ceq "'") {
                    $quoted=$rx.Match($text,$offset+1)
                    if ($quoted.Success -and $quoted.Index -eq $offset+1) {
                        return [pscustomobject]@{Token=$quoted.Value;Length=$quoted.Length+1;Newlines=[regex]::Matches($quoted.Value,"`r`n|`r|`n").Count}
                    }
                }
                $offset++
            }
            if ($offset+3 -gt $text.Length -or $text.Substring($offset,3) -cne '<<<') { return $null }
            $headerRx=[regex]::new('\G<<<[ \t]*(?:''(?<nowdoc>[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*)''|"(?<quoted>[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*)"|(?<bare>[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*))(?:\r\n|\n|\r)')
            $header=$headerRx.Match($text,$offset)
            if (-not $header.Success -or $header.Index -ne $offset) {
                if ($isCli -and [regex]::IsMatch($text.Substring($offset), '\A<<<[ \t]*["'']')) {
                    Throw-PhpLiteralParseError 'syntax error, unexpected string content' $line
                }
                return $null
            }
            $nowdoc=$header.Groups['nowdoc'].Success
            $label=if($nowdoc){$header.Groups['nowdoc'].Value}elseif($header.Groups['quoted'].Success){$header.Groups['quoted'].Value}else{$header.Groups['bare'].Value}
            $bodyStart=$offset+$header.Length
            $closingRx=[regex]::new('^(?<indent>[ \t]*)'+[regex]::Escape($label)+'(?![A-Za-z_0-9\x80-\uffff])')
            $position=$bodyStart;$closing=$null;$closingLine=$line+1
            $interpBraceDepth = 0
            while ($position -le $text.Length) {
                $end=$text.IndexOfAny([char[]]@([char]13,[char]10),$position)
                if ($end -lt 0) { $end=$text.Length }
                $lineSlice = $text.Substring($position,$end-$position)
                if ($interpBraceDepth -eq 0) {
                    $closing=$closingRx.Match($lineSlice)
                    if ($closing.Success) { break }
                }
                if (-not $nowdoc) {
                    for ($si = 0; $si -lt $lineSlice.Length; $si++) {
                        $sc = $lineSlice[$si]
                        if ($interpBraceDepth -eq 0) {
                            if ($sc -ceq '\') { $si++; continue }
                            if (($sc -ceq '$' -and $si + 1 -lt $lineSlice.Length -and $lineSlice[$si + 1] -ceq '{') -or
                                ($sc -ceq '{' -and $si + 1 -lt $lineSlice.Length -and $lineSlice[$si + 1] -ceq '$')) {
                                $interpBraceDepth = 1
                                $si++
                            }
                        } else {
                            if ($sc -ceq '''' -or $sc -ceq '"') {
                                $sq = $sc; $si++
                                while ($si -lt $lineSlice.Length) {
                                    if ($lineSlice[$si] -ceq '\') { $si += 2; continue }
                                    if ($lineSlice[$si] -ceq $sq) { break }
                                    $si++
                                }
                                continue
                            }
                            if ($sc -ceq '{') { $interpBraceDepth++ }
                            elseif ($sc -ceq '}') { $interpBraceDepth-- }
                        }
                    }
                }
                if ($end -eq $text.Length) { $closing=$null;break }
                $position=$end+1
                if ($text[$end] -ceq [char]13 -and $position -lt $text.Length -and $text[$position] -ceq [char]10) { $position++ }
                $closingLine++
            }
            if ($null -eq $closing) {
                if ($isCli) {
                    $docEofMsg = if ($bodyStart -ge $text.Length) {
                        'syntax error, unexpected end of file'
                    } else {
                        'syntax error, unexpected end of file, expecting variable or heredoc end or "${" or "{$"'
                    }
                    Throw-PhpLiteralParseError $docEofMsg $closingLine
                }
                throw 'ALL PHP: Unterminated heredoc/nowdoc literal'
            }
            $indent=$closing.Groups['indent'].Value
            $body=$text.Substring($bodyStart,$position-$bodyStart)
            if ($indent.Contains(' ') -and $indent.Contains("`t")) {
                # The PHP scanner detects this before committing the current
                # text token's newline count. Interpolations commit earlier
                # segments; nowdoc and a plain heredoc stay at body-start line.
                $errorLine=$line+1;$lastInterpolation=-1
                if(-not$nowdoc) {
                    for($k=0;$k-lt$body.Length;$k++) {
                        if($body[$k]-ceq'\'){$k++;continue}
                        if($body[$k]-ceq'$'-and$k+1-lt$body.Length-and[string]$body[$k+1]-cmatch'[A-Za-z_\x80-\uffff{]') {
                            $lastInterpolation=$k
                            $errorLine=$line+1+[regex]::Matches($body.Substring(0,$k),"`r`n|`r|`n").Count
                        }
                    }
                }
                if($lastInterpolation-ge0) {
                    # Earlier literal segments are indentation-checked before
                    # the scanner reaches the malformed closing marker. A
                    # mixed closing prefix selects the tab indentation branch.
                    $prefixLines=[regex]::Split($body.Substring(0,$lastInterpolation+1),"`r`n|`r|`n")
                    for($partIndex=0;$partIndex-lt$prefixLines.Length;$partIndex++) {
                        $prefixLine=$prefixLines[$partIndex]
                        for($column=0;$column-lt$indent.Length-and$column-lt$prefixLine.Length;$column++) {
                            if($prefixLine[$column]-cne' '-and$prefixLine[$column]-cne[char]9) {
                                Throw-PhpLiteralParseError ('Invalid body indentation level (expecting an indentation level of at least '+$indent.Length+')') ($line+1+$partIndex)
                            }
                            if($prefixLine[$column]-cne[char]9) {
                                Throw-PhpLiteralParseError 'Invalid indentation - tabs and spaces cannot be mixed' ($line+1+$partIndex)
                            }
                        }
                    }
                }
                Throw-PhpLiteralParseError 'Invalid indentation - tabs and spaces cannot be mixed' $errorLine
            }
            if ($body.EndsWith("`r`n")) { $body=$body.Substring(0,$body.Length-2) }
            elseif ($body.EndsWith("`r") -or $body.EndsWith("`n")) { $body=$body.Substring(0,$body.Length-1) }
            if ($indent.Length -gt 0) {
                $clean=[Text.StringBuilder]::new();$bodyPosition=0;$bodyLine=$line+1
                while ($bodyPosition -lt $body.Length) {
                    $end=$body.IndexOfAny([char[]]@([char]13,[char]10),$bodyPosition)
                    if ($end -lt 0) { $end=$body.Length }
                    $part=$body.Substring($bodyPosition,$end-$bodyPosition);$skip=0
                    while ($skip -lt $indent.Length -and $skip -lt $part.Length) {
                        if ($part[$skip] -cne ' ' -and $part[$skip] -cne [char]9) {
                            Throw-PhpLiteralParseError ('Invalid body indentation level (expecting an indentation level of at least '+$indent.Length+')') $bodyLine
                        }
                        if ($part[$skip] -cne $indent[0]) { Throw-PhpLiteralParseError 'Invalid indentation - tabs and spaces cannot be mixed' $bodyLine }
                        $skip++
                    }
                    [void]$clean.Append($part.Substring($skip))
                    if ($end -lt $body.Length) {
                        [void]$clean.Append($body[$end]);$end++
                        if ($body[$end-1] -ceq [char]13 -and $end -lt $body.Length -and $body[$end] -ceq [char]10) { [void]$clean.Append($body[$end]);$end++ }
                    }
                    $bodyPosition=$end;$bodyLine++
                }
                $body=$clean.ToString()
            }
            $id=[string][char]29+'DOC:'+$state.DocStrings.Count
            $state.DocStrings[$id]=[pscustomobject]@{Body=$body;Nowdoc=$nowdoc;BodyLine=$line+1}
            $length=$position+$closing.Length-$start
            return [pscustomobject]@{Token=$id;Length=$length;Newlines=[regex]::Matches($text.Substring($start,$length),"`r`n|`r|`n").Count}
        }
        function Read-PhpDoubleQuotedToken([string]$text, [int]$offset) {
            $i = $offset + 1
            $len = $text.Length
            while ($i -lt $len) {
                $c = $text[$i]
                if ($c -ceq '\') { $i += 2; continue }
                if ($c -ceq '"') { return $text.Substring($offset, ($i - $offset) + 1) }
                if (($c -ceq '$' -and $i + 1 -lt $len -and $text[$i + 1] -ceq '{') -or
                    ($c -ceq '{' -and $i + 1 -lt $len -and $text[$i + 1] -ceq '$')) {
                    $i += 2
                    $braceDepth = 1
                    while ($i -lt $len -and $braceDepth -gt 0) {
                        $bc = $text[$i]
                        if ($bc -ceq '"') {
                            $sub = Read-PhpDoubleQuotedToken $text $i
                            if ($null -eq $sub) { return $null }
                            $i += $sub.Length
                            continue
                        }
                        if ($bc -ceq "'") {
                            $i++
                            while ($i -lt $len) {
                                if ($text[$i] -ceq '\') { $i += 2; continue }
                                if ($text[$i] -ceq "'") { $i++; break }
                                $i++
                            }
                            continue
                        }
                        if ($bc -ceq '{') { $braceDepth++ }
                        elseif ($bc -ceq '}') { $braceDepth-- }
                        $i++
                    }
                    continue
                }
                $i++
            }
            return $null
        }
        function ConvertTo-PhpTokens([string]$text, $tokens, $lines,
            [bool]$FileMode=$false, [bool]$StartsInPhp=$true) {
            $line = 1
            $pendingDocComment = $null
            $insidePhp = $StartsInPhp
            $tokenRx = $rx
            $openRx = $null
            if ($FileMode) {
                $openPattern = '<\?(?:php(?=[ \t\r\n]|$)|=)'
                if ($isCli -and ($CliContext.Keys -contains 'InitialIni') -and
                    ($CliContext['InitialIni'].Keys -contains 'short_open_tag') -and
                    ([string]$CliContext['InitialIni']['short_open_tag']).Trim().ToLowerInvariant() -in @('1','on','true','yes')) {
                    $openPattern = '<\?(?:php(?=[ \t\r\n]|$)|=)?'
                }
                $openRx = [regex]::new($openPattern, [Text.RegularExpressions.RegexOptions]::IgnoreCase)
                # A close tag ends a line comment, but not a quoted string or
                # block comment. Those stay whole tokens under the existing rx.
                if ($null -eq $script:ALLPhpFileTokenRxV10) {
                    $filePattern = $pattern.Replace('//[^\r\n]*','//(?:(?!\?>)[^\r\n])*').Replace('\#(?!\[)[^\r\n]*','\#(?!\[)(?:(?!\?>)[^\r\n])*')
                    $script:ALLPhpFileTokenRxV10 = [regex]::new('\G' + $filePattern, [Text.RegularExpressions.RegexOptions]::Compiled)
                }
                $tokenRx = $script:ALLPhpFileTokenRxV10
            }
            $initialOffset = 0
            if ($FileMode -and -not $StartsInPhp -and $text.StartsWith('#!')) {
                $firstNewline = [regex]::Match($text,"`r`n|`r|`n")
                if ($firstNewline.Success) { $initialOffset=$firstNewline.Index+$firstNewline.Length;$line=2 }
                else { $initialOffset=$text.Length }
            }
            $tokBraceStack = [System.Collections.Generic.Stack[bool]]::new()
            $tokNonNsBraceDepth = 0
            for ($offset = $initialOffset; $offset -lt $text.Length;) {
                if ($FileMode -and -not $insidePhp) {
                    $opening = $openRx.Match($text,$offset)
                    $stop = if ($opening.Success) { $opening.Index } else { $text.Length }
                    if ($stop -gt $offset) {
                        $html = $text.Substring($offset,$stop-$offset)
                        $id = [string][char]30 + 'HTML:' + $state.InlineHtml.Count
                        $state.InlineHtml[$id] = $html
                        [void]$tokens.Add($id);[void]$lines.Add($line)
                        $line += [regex]::Matches($html,"`r`n|`r|`n").Count
                    }
                    $offset = $stop
                    if (-not $opening.Success) { break }
                    if ($opening.Value -ceq '<?=') {
                        [void]$tokens.Add('<?=');[void]$lines.Add($line)
                    }
                    $offset += $opening.Length
                    $insidePhp = $true
                    continue
                }
                if ($FileMode -and $offset+1 -lt $text.Length -and
                    $text[$offset] -ceq '?' -and $text[$offset+1] -ceq '>') {
                    # A closing tag supplies the statement terminator and may
                    # consume one following newline. The next text is HTML.
                    [void]$tokens.Add(';');[void]$lines.Add($line)
                    $offset += 2
                    if ($offset -lt $text.Length -and $text[$offset] -ceq [char]13) {
                        $offset++;if ($offset -lt $text.Length -and $text[$offset] -ceq [char]10) { $offset++ };$line++
                    } elseif ($offset -lt $text.Length -and $text[$offset] -ceq [char]10) { $offset++;$line++ }
                    $insidePhp = $false
                    continue
                }
                $chDoc = $text[$offset]
                $doc = if ($chDoc -ceq '<' -or $chDoc -ceq 'b' -or $chDoc -ceq 'B') { Read-PhpDocToken $text $offset $line } else { $null }
                if ($null -ne $doc) {
                    [void]$tokens.Add($doc.Token);[void]$lines.Add($line)
                    $offset += $doc.Length;$line += $doc.Newlines
                    continue
                }
                if ($text[$offset] -ceq '"') {
                    $dqTok = Read-PhpDoubleQuotedToken $text $offset
                    if ($null -ne $dqTok) {
                        [void]$tokens.Add($dqTok)
                        [void]$lines.Add($line)
                        if ($FileMode) { $line += [regex]::Matches($dqTok,"`r`n|`r|`n").Count }
                        elseif ($dqTok.IndexOf([char]10) -ge 0) { $line += ($dqTok.Split([char]10).Count - 1) }
                        $offset += $dqTok.Length
                        continue
                    }
                }
                if ($text[$offset] -ceq '/' -and $offset + 1 -lt $text.Length -and $text[$offset + 1] -ceq '*') {
                    if ($text.IndexOf('*/', $offset + 2, [System.StringComparison]::Ordinal) -lt 0) {
                        $remComText = $text.Substring($offset)
                        $eofComLine = $line + $(if ($FileMode) { [regex]::Matches($remComText, "`r`n|`r|`n").Count } else { $remComText.Split([char]10).Count - 1 })
                        Throw-PhpLiteralParseError ('Unterminated comment starting line ' + $line) $eofComLine
                    }
                }
                $match = $tokenRx.Match($text, $offset)
                if (-not $match.Success -or $match.Index -ne $offset) {
                    if ($text[$offset] -ceq '$') {
                        [void]$tokens.Add('$')
                        [void]$lines.Add($line)
                        $offset++
                        continue
                    }
                    $badCode = [int]$text[$offset]
                    if ($badCode -lt 0x20 -or $badCode -eq 0x7F) {
                        Throw-PhpLiteralParseError ('syntax error, unexpected character 0x' + $badCode.ToString('X2')) $line
                    }
                    throw "ALL PHP: Unknown character at offset $offset"
                }
                $token = $match.Value
                $t0 = $token[0]
                if ($token.StartsWith('/**') -and $token.Length -gt 4 -and -not $state.ParsingInternalPrelude) {
                    $pendingDocComment = $token
                } elseif (-not ($t0 -ceq ' ' -or $t0 -ceq "`t" -or $t0 -ceq "`r" -or $t0 -ceq "`n") -and
                    -not $token.StartsWith('//') -and
                    ($token -ceq '#[' -or -not $token.StartsWith('#')) -and
                    -not $token.StartsWith('/*')) {
                    if ($t0 -ceq '0' -and $token.Length -gt 1 -and $token -cmatch '^0[0-9_]*[89][0-9_]*$') {
                        Throw-PhpLiteralParseError 'Invalid numeric literal' $line
                    }
                    if ($token.Length -eq 15 -and $token -ieq '__halt_compiler' -and ($tokens.Count -eq 0 -or $tokens[$tokens.Count - 1] -cnotin @('->','?->','::','function','const'))) {
                        if ($tokNonNsBraceDepth -gt 0) {
                            Throw-PhpStrictCompileError '__HALT_COMPILER() can only be used from the outermost scope' $line '' $true $true
                        }
                        $hPos = $offset + $token.Length
                        $skipWsCom = {
                            param([int]$p)
                            while ($p -lt $text.Length) {
                                $ch = $text[$p]
                                if ($ch -eq ' ' -or $ch -eq "`t" -or $ch -eq "`r" -or $ch -eq "`n") { $p++; continue }
                                if ($p + 1 -lt $text.Length -and $text[$p] -ceq '/' -and $text[$p + 1] -ceq '/') {
                                    $p += 2
                                    while ($p -lt $text.Length -and $text[$p] -ne "`r" -and $text[$p] -ne "`n") { $p++ }
                                    continue
                                }
                                if ($ch -ceq '#' -and -not ($p + 1 -lt $text.Length -and $text[$p + 1] -ceq '[')) {
                                    $p++
                                    while ($p -lt $text.Length -and $text[$p] -ne "`r" -and $text[$p] -ne "`n") { $p++ }
                                    continue
                                }
                                if ($p + 1 -lt $text.Length -and $text[$p] -ceq '/' -and $text[$p + 1] -ceq '*') {
                                    $endC = $text.IndexOf('*/', $p + 2, [StringComparison]::Ordinal)
                                    $p = if ($endC -ge 0) { $endC + 2 } else { $text.Length }
                                    continue
                                }
                                break
                            }
                            return $p
                        }
                        $p1 = & $skipWsCom $hPos
                        if ($p1 -lt $text.Length -and $text[$p1] -ceq '(') {
                            $p2 = & $skipWsCom ($p1 + 1)
                            if ($p2 -lt $text.Length -and $text[$p2] -ceq ')') {
                                $p3 = & $skipWsCom ($p2 + 1)
                                if ($p3 -lt $text.Length -and $text[$p3] -ceq ';') {
                                    $haltEnd = $p3 + 1
                                    if ($null -ne $state) {
                                        $state['LastCompiledHaltOffset'] = [long][System.Text.Encoding]::UTF8.GetByteCount($text.Substring(0, $haltEnd))
                                    }
                                    break
                                }
                            }
                        }
                    }
                    if ($null -ne $pendingDocComment -and $null -ne $state -and $state.ContainsKey('TokenDocs') -and [object]::ReferenceEquals($tokens, $state.Tokens)) {
                        $state.TokenDocs[$tokens.Count] = $pendingDocComment
                        $pendingDocComment = $null
                    }
                    [void]$tokens.Add($token)
                    [void]$lines.Add($line)
                    if ($token -ceq '{') {
                        $k = $tokens.Count - 2
                        while ($k -ge 0 -and ($tokens[$k] -ceq '\' -or ($tokens[$k] -cmatch '^[A-Za-z_\\][A-Za-z_0-9\\]*$' -and $tokens[$k] -ine 'namespace'))) {
                            $k--
                        }
                        $isNsBrace = ($k -ge 0 -and $tokens[$k] -ieq 'namespace' -and ($k -eq 0 -or $tokens[$k - 1] -cin @(';','}')))
                        $tokBraceStack.Push($isNsBrace)
                        if (-not $isNsBrace) { $tokNonNsBraceDepth++ }
                    } elseif ($token -ceq '}' -and $tokBraceStack.Count -gt 0) {
                        if (-not $tokBraceStack.Pop()) { $tokNonNsBraceDepth-- }
                    }
                }
                if ($FileMode) {
                    if ($token.IndexOf([char]10) -ge 0 -or $token.IndexOf([char]13) -ge 0) {
                        $line += [regex]::Matches($token,"`r`n|`r|`n").Count
                    }
                } elseif ($token.IndexOf([char]10) -ge 0) { $line += ($token.Split([char]10).Count - 1) }
                $offset += $token.Length
            }
            [void]$tokens.Add('(EOF)')
            [void]$lines.Add($line)
        }
        # ---- Namespaces -------------------------------------------------------------------------
        # Names are resolved once, on the token stream, before parsing: "namespace" and "use"
        # statements are consumed and every class, function and constant name is rewritten to its
        # fully qualified form without a leading backslash (the form PHP itself reports).
        if ($null -eq $script:ALLPhpNameRxV3) {
            $script:ALLPhpNameRxV3 = [regex]::new('^\\?[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*(?:\\[A-Za-z_\x80-\uffff][A-Za-z_0-9\x80-\uffff]*)*\\?$')
        }
        $phpNameRx = $script:ALLPhpNameRxV3
        if ($null -eq $script:ALLPhpReservedNamesV3) {
            $rNames = [System.Collections.Generic.HashSet[string]]::new(
                [AllPhp.ValidTextSymbols.Comparers]::Ascii)
            foreach ($word in @('abstract','and','array','as','break','callable','case','catch','class','clone','const',
                'continue','declare','default','do','echo','else','elseif','empty','enddeclare','endfor','endforeach',
                'endif','endswitch','endwhile','enum','exit','die','extends','final','finally','fn','for','foreach',
                'function','global','goto','if','implements','include','include_once','instanceof','insteadof',
                'interface','isset','list','match','namespace','new','or','print','private','protected','public',
                'readonly','require','require_once','return','static','switch','throw','trait','try','unset','use',
                'var','while','xor','yield','from','true','false','null','self','parent','int','float','string',
                'bool','iterable','object','mixed','void','never')) { [void]$rNames.Add($word) }
            foreach($word in @('eval','__FILE__','__DIR__','__LINE__','__FUNCTION__','__CLASS__','__TRAIT__','__METHOD__','__PROPERTY__')){[void]$rNames.Add($word)}
            $script:ALLPhpReservedNamesV3 = $rNames
        }
        $phpReservedNames = $script:ALLPhpReservedNamesV3
