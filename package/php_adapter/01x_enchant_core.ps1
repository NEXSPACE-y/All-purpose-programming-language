# Phase 3 Batch 3-32: ext/enchant runtime core (C# 5.0 zero-dependency Hunspell-compatible provider & PWL runtime)
# Note: Compiled once and cached by Import-AllPhpCachedTypeBlock (PS 5.1 .NET 4.x & pwsh 7.7 .NET 8+ compatible).

$script:ALLPhpEnchantCsCode = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

namespace AllPhp.EnchantCore
{
    public sealed class EnchantProviderInfo
    {
        public string Name;
        public string Desc;
        public string File;
    }

    public sealed class EnchantDictInfo
    {
        public string LangTag;
        public string ProviderName;
        public string ProviderDesc;
        public string ProviderFile;
    }

    public sealed class EnchantDictState
    {
        public bool Freed;
        public string LastError;
        public string Lang;
        public string Name;
        public string Desc;
        public string File;
        public bool IsPwl;

        private readonly HashSet<string> _baseWords;
        private readonly HashSet<string> _personalWords;
        private readonly HashSet<string> _sessionWords;
        private readonly HashSet<string> _removedWords;
        private readonly Dictionary<string, List<string>> _replacements;

        private static readonly string[] BuiltinEnglishWords = new string[]
        {
            "about", "above", "across", "action", "active", "actual", "add", "after", "again", "against",
            "almost", "alone", "along", "already", "also", "although", "always", "among", "amount", "another",
            "answer", "anything", "apple", "april", "area", "around", "array", "away", "back", "base",
            "basic", "because", "before", "begin", "behind", "being", "below", "between", "blue", "body",
            "book", "both", "bring", "build", "business", "call", "came", "case", "change", "check",
            "child", "children", "city", "class", "clear", "close", "code", "come", "common", "company",
            "complete", "computer", "control", "could", "country", "course", "create", "data", "day", "default",
            "different", "direct", "does", "done", "down", "during", "each", "early", "earth", "easy",
            "effect", "empty", "end", "english", "enough", "error", "even", "event", "every", "example",
            "fact", "false", "family", "feel", "field", "file", "final", "find", "first", "follow",
            "form", "found", "four", "free", "friend", "from", "full", "function", "general", "give",
            "going", "good", "government", "great", "green", "group", "grow", "hand", "happen", "hard",
            "have", "head", "hello", "help", "here", "high", "himself", "history", "hold", "home",
            "hour", "house", "however", "idea", "important", "include", "index", "information", "input", "interest",
            "into", "item", "keep", "kind", "know", "land", "language", "large", "last", "late",
            "later", "lava", "learn", "least", "leave", "left", "length", "less", "letter", "level",
            "life", "light", "like", "line", "list", "little", "live", "local", "long", "look",
            "make", "many", "match", "mean", "member", "method", "might", "mind", "mode", "money",
            "month", "more", "morning", "most", "move", "much", "music", "must", "name", "near",
            "need", "never", "new", "next", "night", "nothing", "notice", "null", "number", "object",
            "often", "old", "once", "only", "open", "order", "other", "output", "over", "page",
            "paper", "part", "path", "people", "perhaps", "person", "php", "picture", "place", "plan",
            "play", "point", "possible", "power", "present", "private", "probably", "problem", "process", "produce",
            "program", "public", "question", "quick", "quite", "rather", "reach", "read", "real", "reason",
            "receive", "record", "remember", "remove", "report", "require", "result", "return", "right", "room",
            "rule", "safe", "same", "save", "school", "second", "seem", "select", "server", "session",
            "several", "short", "should", "show", "side", "simple", "since", "single", "small", "some",
            "sometimes", "song", "soon", "sooner", "sound", "space", "speak", "special", "spell", "stand",
            "start", "state", "status", "still", "stop", "store", "story", "string", "study", "such",
            "suggest", "sure", "system", "table", "take", "talk", "tell", "test", "text", "than",
            "thank", "that", "their", "them", "then", "there", "these", "they", "thing", "think",
            "this", "those", "though", "thought", "three", "through", "time", "today", "together", "told",
            "took", "toward", "true", "turn", "type", "under", "understand", "until", "upon", "used",
            "user", "using", "usually", "value", "very", "want", "watch", "water", "week", "well",
            "went", "were", "what", "when", "where", "which", "while", "white", "whole", "whose",
            "window", "with", "within", "without", "woman", "women", "word", "work", "world", "would",
            "write", "year", "young", "zero"
        };

        public EnchantDictState(string lang, string name, string desc, string file, bool isPwl)
        {
            Lang = lang;
            Name = name;
            Desc = desc;
            File = file;
            IsPwl = isPwl;
            _baseWords = new HashSet<string>(isPwl ? StringComparer.Ordinal : StringComparer.OrdinalIgnoreCase);
            _personalWords = new HashSet<string>(StringComparer.Ordinal);
            _sessionWords = new HashSet<string>(StringComparer.Ordinal);
            _removedWords = new HashSet<string>(StringComparer.Ordinal);
            _replacements = new Dictionary<string, List<string>>(StringComparer.Ordinal);

            if (!isPwl)
            {
                for (int i = 0; i < BuiltinEnglishWords.Length; i++)
                {
                    _baseWords.Add(BuiltinEnglishWords[i]);
                }
            }
        }

        public void LoadPwlFromFile(string resolvedPath)
        {
            if (string.IsNullOrEmpty(resolvedPath) || !System.IO.File.Exists(resolvedPath))
            {
                return;
            }
            try
            {
                using (FileStream fs = new FileStream(resolvedPath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite))
                using (StreamReader sr = new StreamReader(fs, Encoding.UTF8))
                {
                    string line;
                    while ((line = sr.ReadLine()) != null)
                    {
                        string w = line.Trim();
                        if (w.Length == 0 || w.StartsWith("#")) continue;
                        _baseWords.Add(w);
                    }
                }
            }
            catch
            {
                // Ignore unreadable PWL file content and keep wordlist valid
            }
        }

        public bool Check(string word)
        {
            if (string.IsNullOrEmpty(word)) return false;
            if (_removedWords.Contains(word)) return false;
            if (_personalWords.Contains(word) || _sessionWords.Contains(word)) return true;
            return _baseWords.Contains(word);
        }

        public void Add(string word)
        {
            if (string.IsNullOrEmpty(word)) return;
            _removedWords.Remove(word);
            _personalWords.Add(word);
        }

        public void Remove(string word)
        {
            if (string.IsNullOrEmpty(word)) return;
            _personalWords.Remove(word);
            _sessionWords.Remove(word);
            _removedWords.Add(word);
        }

        public void AddToSession(string word)
        {
            if (string.IsNullOrEmpty(word)) return;
            _removedWords.Remove(word);
            _sessionWords.Add(word);
        }

        public void RemoveFromSession(string word)
        {
            if (string.IsNullOrEmpty(word)) return;
            _sessionWords.Remove(word);
        }

        public bool IsAdded(string word)
        {
            if (string.IsNullOrEmpty(word)) return false;
            if (_removedWords.Contains(word)) return false;
            return _personalWords.Contains(word) || _sessionWords.Contains(word);
        }

        public void StoreReplacement(string misspelled, string correct)
        {
            if (string.IsNullOrEmpty(misspelled) || string.IsNullOrEmpty(correct)) return;
            List<string> list;
            if (!_replacements.TryGetValue(misspelled, out list))
            {
                list = new List<string>();
                _replacements[misspelled] = list;
            }
            list.Remove(correct);
            list.Insert(0, correct);
        }

        private static int EditDistance(string a, string b)
        {
            int n = a.Length;
            int m = b.Length;
            if (n == 0) return m;
            if (m == 0) return n;
            int[] prev = new int[m + 1];
            int[] curr = new int[m + 1];
            for (int j = 0; j <= m; j++) prev[j] = j;
            for (int i = 1; i <= n; i++)
            {
                curr[0] = i;
                char ca = char.ToLowerInvariant(a[i - 1]);
                for (int j = 1; j <= m; j++)
                {
                    char cb = char.ToLowerInvariant(b[j - 1]);
                    int cost = (ca == cb) ? 0 : 1;
                    int del = prev[j] + 1;
                    int ins = curr[j - 1] + 1;
                    int sub = prev[j - 1] + cost;
                    int min = del < ins ? del : ins;
                    if (sub < min) min = sub;
                    curr[j] = min;
                }
                int[] tmp = prev;
                prev = curr;
                curr = tmp;
            }
            return prev[m];
        }

        public List<string> Suggest(string word)
        {
            List<string> results = new List<string>();
            if (string.IsNullOrEmpty(word)) return results;

            HashSet<string> seen = new HashSet<string>(StringComparer.Ordinal);
            List<string> repList;
            if (_replacements.TryGetValue(word, out repList))
            {
                for (int i = 0; i < repList.Count; i++)
                {
                    string r = repList[i];
                    if (seen.Add(r)) results.Add(r);
                }
            }

            List<KeyValuePair<int, string>> scored = new List<KeyValuePair<int, string>>();
            string low = word.ToLowerInvariant();
            IEnumerable<string>[] pools = new IEnumerable<string>[] { _personalWords, _sessionWords, _baseWords };
            for (int p = 0; p < pools.Length; p++)
            {
                foreach (string candidate in pools[p])
                {
                    if (_removedWords.Contains(candidate)) continue;
                    if (seen.Contains(candidate)) continue;
                    int diffLen = Math.Abs(candidate.Length - word.Length);
                    if (diffLen > 3 && !candidate.StartsWith(low, StringComparison.OrdinalIgnoreCase)) continue;
                    int dist = EditDistance(word, candidate);
                    if (dist <= 2 || (dist <= 3 && candidate.StartsWith(low.Substring(0, Math.Min(2, low.Length)), StringComparison.OrdinalIgnoreCase)))
                    {
                        seen.Add(candidate);
                        scored.Add(new KeyValuePair<int, string>(dist, candidate));
                    }
                }
            }

            scored.Sort(delegate(KeyValuePair<int, string> x, KeyValuePair<int, string> y)
            {
                int cmp = x.Key.CompareTo(y.Key);
                if (cmp != 0) return cmp;
                return string.Compare(x.Value, y.Value, StringComparison.Ordinal);
            });

            for (int i = 0; i < scored.Count && results.Count < 10; i++)
            {
                results.Add(scored[i].Value);
            }
            return results;
        }
    }

    public sealed class EnchantBrokerState
    {
        public bool Freed;
        public string LastError;
        public readonly Dictionary<int, string> DictPaths = new Dictionary<int, string>();
        public readonly Dictionary<string, string> Orderings = new Dictionary<string, string>(StringComparer.Ordinal);

        private static readonly string[] SupportedTags = new string[] { "en_US", "en", "en_GB" };

        public List<EnchantProviderInfo> ListProviders()
        {
            List<EnchantProviderInfo> list = new List<EnchantProviderInfo>();
            EnchantProviderInfo p = new EnchantProviderInfo();
            p.Name = "hunspell";
            p.Desc = "Hunspell Provider";
            p.File = "builtin://hunspell";
            list.Add(p);
            return list;
        }

        public List<EnchantDictInfo> ListDicts()
        {
            List<EnchantDictInfo> list = new List<EnchantDictInfo>();
            string[] tags = new string[] { "en_US", "en" };
            for (int i = 0; i < tags.Length; i++)
            {
                EnchantDictInfo d = new EnchantDictInfo();
                d.LangTag = tags[i];
                d.ProviderName = "hunspell";
                d.ProviderDesc = "Hunspell Provider";
                d.ProviderFile = "builtin://hunspell/" + tags[i];
                list.Add(d);
            }
            return list;
        }

        public bool DictExists(string tag)
        {
            if (string.IsNullOrEmpty(tag)) return false;
            for (int i = 0; i < SupportedTags.Length; i++)
            {
                if (string.Equals(tag, SupportedTags[i], StringComparison.Ordinal))
                {
                    return true;
                }
            }
            return false;
        }

        public EnchantDictState RequestDict(string tag)
        {
            if (!DictExists(tag))
            {
                LastError = "No dictionary found for " + tag;
                return null;
            }
            LastError = null;
            return new EnchantDictState(tag, "hunspell", "Hunspell Provider", "builtin://hunspell/" + tag, false);
        }

        public EnchantDictState RequestPwlDict(string displayFilename, string resolvedPath)
        {
            if (string.IsNullOrEmpty(displayFilename) || (!string.IsNullOrEmpty(resolvedPath) && System.IO.Directory.Exists(resolvedPath)))
            {
                LastError = "Couldn't open PWL file";
                return null;
            }
            LastError = null;
            EnchantDictState d = new EnchantDictState("Personal Wordlist", "Personal Wordlist", "Personal Wordlist", displayFilename, true);
            d.LoadPwlFromFile(resolvedPath);
            return d;
        }
    }
}
'@

if (-not ('AllPhp.EnchantCore.EnchantBrokerState' -as [type])) {
    Import-AllPhpCachedTypeBlock 'enchant' $script:ALLPhpEnchantCsCode
}
