// Bounded, offline BASIC input analysis. This never executes BASIC code.
using System;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Collections.Generic;
using System.Linq;
using System.Diagnostics;

namespace SfdControls {
public sealed class Finding {
    public string Key, File, Evidence, Kind;
    public int Line, Group;
}
public sealed class Report {
    public List<Finding> Findings = new List<Finding>();
    public List<string> Warnings = new List<string>();
    public List<string> Notes = new List<string>();
    public List<string> Files = new List<string>();
    public List<Combination> Combinations = new List<Combination>();
    public List<CompatibilityFinding> Compatibility = new List<CompatibilityFinding>();
    public List<string> AuditNotes = new List<string>();
    public bool MouseX, MouseY, AnyKey;
}
public sealed class CompatibilityFinding {
    public string Code, File, Evidence, Message;
    public int Line;
    public bool PossibleBranch;
}
public sealed class Combination { public string[] Keys; public string File; public int Line; }
sealed class Statement { public string File, Text; public int Line; public bool PossibleBranch; }
sealed class Token {
    public string Text; public bool Quoted;
    public Token(string text, bool quoted) { Text=text; Quoted=quoted; }
}
sealed class Expr {
    public string Op; public object Value; public List<Expr> Args=new List<Expr>();
    public Expr(string op, params Expr[] args) { Op=op; Args.AddRange(args); }
}
sealed class Parser {
    public List<Token> Tokens; public int Pos;
    public Parser(List<Token> tokens, int pos) { Tokens=tokens; Pos=pos; }
    static int Priority(string op) {
        switch(op) { case "OR": case "XOR": return 1; case "AND": return 2;
        case "=": case "<>": case "<": case ">": case "<=": case ">=": return 3;
        case "+": case "-": return 4; case "*": case "/": case "\\": case "MOD": return 5; default:return 0; }
    }
    public Expr Read(int minimum=1, int depth=0) {
        if(depth>80) throw new InvalidDataException("Expression nesting exceeds the analysis limit.");
        if(Pos>=Tokens.Count) return new Expr("?");
        Token t=Tokens[Pos++]; Expr left;
        if(t.Quoted) left=new Expr("literal") { Value=t.Text };
        else if(t.Text=="-" || t.Text=="+" || t.Text=="NOT") left=new Expr("unary"+t.Text,Read(6,depth+1));
        else if(t.Text=="(") { left=Read(1,depth+1); if(Pos<Tokens.Count && Tokens[Pos].Text==")") Pos++; }
        else {
            long number;
            if(TryNumber(t.Text,out number)) left=new Expr("literal") { Value=number };
            else {
                left=new Expr(t.Text);
                if(Pos<Tokens.Count && Tokens[Pos].Text=="(") {
                    Pos++;
                    while(Pos<Tokens.Count && Tokens[Pos].Text!=")") {
                        int old=Pos; left.Args.Add(Read(1,depth+1));
                        if(Pos<Tokens.Count && Tokens[Pos].Text==",") Pos++; else if(Pos==old || (Pos<Tokens.Count && Tokens[Pos].Text!=")")) break;
                    }
                    if(Pos<Tokens.Count && Tokens[Pos].Text==")") Pos++;
                }
            }
        }
        while(Pos<Tokens.Count && !Tokens[Pos].Quoted && Priority(Tokens[Pos].Text)>=minimum) {
            string op=Tokens[Pos++].Text; left=new Expr(op,left,Read(Priority(op)+1,depth+1));
        }
        return left;
    }
    static bool TryNumber(string text,out long value) {
        value=0; text=text.TrimEnd('%','&');
        try { if(text.StartsWith("&H")) { value=Convert.ToInt64(text.Substring(2),16); return true; }
            if(text.StartsWith("&O")) { value=Convert.ToInt64(text.Substring(2),8); return true; }
            if(text.StartsWith("&B")) { value=Convert.ToInt64(text.Substring(2),2); return true; }
        } catch { return false; }
        return Int64.TryParse(text,out value);
    }
}
public sealed class Analyzer {
    readonly Report report=new Report();
    readonly List<Statement> statements=new List<Statement>();
    readonly Dictionary<string,object> constants=new Dictionary<string,object>();
    readonly Dictionary<string,string> aliases=new Dictionary<string,string>();
    readonly HashSet<string> activeFiles=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    readonly Stopwatch clock=Stopwatch.StartNew();
    string target; int bytes, group; Statement current;
    void Warn(string message) { if(!report.Warnings.Contains(message) && report.Warnings.Count<200) report.Warnings.Add(message); }
    void Here(string message) { Warn(Path.GetFileName(current.File)+":"+current.Line+": "+message); }
    void Note(string message) {
        string entry=Path.GetFileName(current.File)+":"+current.Line+": "+message;
        if(!report.Notes.Contains(entry) && report.Notes.Count<200) report.Notes.Add(entry);
    }
    void LoadWarn(string message) {
        Warn(message);
        if(!report.AuditNotes.Contains(message) && report.AuditNotes.Count<200) report.AuditNotes.Add(message);
    }
    void Limit() { if(clock.ElapsedMilliseconds>20000 || statements.Count>100000 || bytes>8*1024*1024) throw new InvalidDataException("Analysis limit reached (20 seconds / 8 MB / 100,000 statements). Review controls manually."); }
    public static Report Analyze(string path,string target) {
        Analyzer a=new Analyzer(); a.target=target;
        a.Load(Path.GetFullPath(path),0); a.Scan(); return a.report;
    }
    // Strings, apostrophe/REM comments, colon statements and continuations are lexed,
    // so examples in PRINT/comments never become input calls.
    static List<Token> Lex(string text) {
        List<Token> result=new List<Token>();
        for(int i=0;i<text.Length;) {
            char c=text[i]; if(Char.IsWhiteSpace(c)) { i++; continue; }
            if(c=='\'') break;
            if(c=='"') { StringBuilder s=new StringBuilder(); i++;
                while(i<text.Length) { if(text[i]=='"') { i++; if(i<text.Length && text[i]=='"') { s.Append('"'); i++; continue; } break; } s.Append(text[i++]); }
                result.Add(new Token(s.ToString(),true)); continue;
            }
            if(Char.IsLetterOrDigit(c) || c=='_' || (c=='&' && i+1<text.Length && "HhOoBb".IndexOf(text[i+1])>=0)) {
                int start=i++; while(i<text.Length && (Char.IsLetterOrDigit(text[i]) || "_.$%&!#~".IndexOf(text[i])>=0)) i++;
                string word=text.Substring(start,i-start).ToUpperInvariant();
                if(word=="REM") break;
                result.Add(new Token(word,false)); continue;
            }
            string op=c.ToString(); i++;
            if(i<text.Length && (c=='<' || c=='>') && (text[i]=='=' || (c=='<' && text[i]=='>'))) op+=text[i++];
            result.Add(new Token(op,false));
        }
        return result;
    }
    sealed class Branch { public bool Parent, Taken, Active, Unknown; }
    static string ConditionText(string text) {
        return Regex.Replace(text.Split('\'')[0].Trim(),@"\s+THEN\s*$","",RegexOptions.IgnoreCase).Trim().ToUpperInvariant();
    }
    bool KnownBitnessVariants(string text) {
        // Android packages are compiled for both ABIs. Inspect both branches,
        // but do not call a normal target-size conditional an incomplete audit.
        return (target=="iircade" || target=="chromecast") && Regex.IsMatch(ConditionText(text),@"^(?:NOT\s+)*(?:32BIT|64BIT)$");
    }
    bool? Condition(string text) {
        text=ConditionText(text);
        if(text.StartsWith("NOT ")) { bool? b=Condition(text.Substring(4)); return b.HasValue ? !b.Value : (bool?)null; }
        switch(text) { case "LINUX": return true; case "WIN": case "WINDOWS": case "MAC": case "MACOSX": return false;
            case "32BIT": return target=="go" ? true : (bool?)null; case "64BIT": return target=="go" ? false : (bool?)null; }
        return null;
    }
    void Load(string path,int depth,bool inheritedUnknown=false) {
        Limit(); if(depth>32 || report.Files.Count>=128) { LoadWarn("Include depth/file limit reached; analysis is incomplete."); return; }
        if(activeFiles.Contains(path)) { LoadWarn("Include cycle: "+path); return; }
        FileInfo info=new FileInfo(path);
        if(!info.Exists) { LoadWarn("Source/include missing: "+path); return; }
        if(info.Length>2*1024*1024) { LoadWarn("Source/include exceeds 2 MB analysis limit: "+path); return; }
        bytes+=(int)info.Length; Limit(); activeFiles.Add(path); if(!report.Files.Contains(path)) report.Files.Add(path);
        Stack<Branch> branches=new Stack<Branch>(); bool enabled=true;
        string[] lines=File.ReadAllLines(path); string continued=""; int first=0;
        for(int n=0;n<lines.Length;n++) {
            Limit(); string line=lines[n]; string trim=line.Trim();
            Match directive=Regex.Match(trim,@"^\$(IF|ELSEIF|ELSE|END[\s-]+IF)\b(.*)$",RegexOptions.IgnoreCase);
            if(directive.Success) {
                string kind=directive.Groups[1].Value.ToUpperInvariant();
                if(kind=="IF") {
                    bool? value=Condition(directive.Groups[2].Value);
                    Branch b=new Branch { Parent=enabled, Unknown=!value.HasValue, Taken=value==true, Active=value!=false };
                    branches.Push(b); enabled=b.Parent && b.Active;
                    if(b.Unknown && b.Parent && !KnownBitnessVariants(directive.Groups[2].Value)) LoadWarn(path+":"+(n+1)+": Conditional compilation could not be resolved; controls and compatibility checks include possible branches.");
                } else if(branches.Count>0) {
                    Branch b=branches.Peek();
                    if(kind.StartsWith("END")) { branches.Pop(); enabled=b.Parent; }
                    else { bool? v=kind=="ELSE" ? true : Condition(directive.Groups[2].Value);
                        if(!v.HasValue) { b.Unknown=true; if(b.Parent && !KnownBitnessVariants(directive.Groups[2].Value)) LoadWarn(path+":"+(n+1)+": Conditional compilation could not be resolved; review branch-specific findings."); }
                        b.Active=(b.Unknown || !b.Taken) && v!=false; b.Taken|=v==true; enabled=b.Parent && b.Active;
                    }
                } else LoadWarn("Unbalanced conditional directive in "+path+":"+(n+1));
                continue;
            }
            if(!enabled) continue;
            Match include=Regex.Match(trim,@"^(?:'\s*|REM\s+)?\$INCLUDE\s*:\s*['"" ]*([^'""]+)['""]",RegexOptions.IgnoreCase);
            bool possible=inheritedUnknown || branches.Any(b=>b.Unknown);
            if(include.Success) { Load(Path.GetFullPath(Path.Combine(Path.GetDirectoryName(path),include.Groups[1].Value.Trim())),depth+1,possible); continue; }
            if(Regex.IsMatch(trim,@"^(?:'\s*|REM\s+)?\$INCLUDE\b",RegexOptions.IgnoreCase)) { LoadWarn("Unresolved include: "+path+":"+(n+1)); continue; }
            List<Token> tokens=Lex(line);
            bool continuation=tokens.Count>0 && tokens[tokens.Count-1].Text=="_" && !tokens[tokens.Count-1].Quoted;
            if(continued.Length==0) first=n+1;
            // Reconstruct tokens with strings quoted to retain their lexical identity.
            if(continuation) tokens.RemoveAt(tokens.Count-1);
            continued+=String.Join(" ",tokens.Select(t=>t.Quoted ? "\""+t.Text.Replace("\"","\"\"")+"\"" : t.Text))+" ";
            if(continuation) continue;
            List<Token> joined=Lex(continued); List<Token> part=new List<Token>();
            foreach(Token t in joined.Concat(new[]{new Token(":",false)})) {
                if(t.Text==":" && !t.Quoted) {
                    // The colon in $CONSOLE:ONLY belongs to the metacommand.
                    if(part.Count==2 && part[0].Text=="$" && part[1].Text=="CONSOLE" && joined.Count>2 && joined[2].Text==":") { part.Add(t); continue; }
                    if(part.Count>0) statements.Add(new Statement {File=path,Line=first,PossibleBranch=possible,Text=String.Join(" ",part.Select(x=>x.Quoted ? "\""+x.Text.Replace("\"","\"\"")+"\"" : x.Text))});
                    part.Clear();
                } else part.Add(t);
            }
            continued="";
        }
        if(continued.Length>0 || branches.Count>0) LoadWarn("Unfinished continuation/conditional in "+path);
        activeFiles.Remove(path);
    }
    object Value(Expr e,int depth=0) {
        if(depth>40) return null;
        if(e.Op=="literal") return e.Value;
        object known; if(e.Args.Count==0 && constants.TryGetValue(e.Op,out known)) return known;
        List<object> a=e.Args.Select(x=>Value(x,depth+1)).ToList(); if(a.Any(x=>x==null)) return null;
        try {
            if(e.Op=="CHR$" && a.Count==1 && a[0] is long && (long)a[0]>=0 && (long)a[0]<=255) return ((char)(long)a[0]).ToString();
            if(e.Op=="ASC" && a.Count==1 && a[0] is string && ((string)a[0]).Length>0) return (long)((string)a[0])[0];
            if(e.Op=="UCASE$" && a.Count==1 && a[0] is string) return ((string)a[0]).ToUpperInvariant();
            if(e.Op=="LCASE$" && a.Count==1 && a[0] is string) return ((string)a[0]).ToLowerInvariant();
            if(e.Op=="+" && a.Count==2 && a[0] is string && a[1] is string) return (string)a[0]+(string)a[1];
            if(a.Count==1 && a[0] is long) { if(e.Op=="unary-") return -(long)a[0]; if(e.Op=="unary+") return a[0]; if(e.Op=="unaryNOT") return ~(long)a[0]; }
            if(a.Count==2 && a[0] is long && a[1] is long) {
                long l=(long)a[0],r=(long)a[1]; switch(e.Op) { case "+":return checked(l+r); case "-":return checked(l-r); case "*":return checked(l*r); case "\\":return l/r; case "MOD":return l%r; case "AND":return l&r; case "OR":return l|r; }
            }
        } catch(ArithmeticException) { }
        return null;
    }
    string Input(Expr e) {
        if(e.Op=="INKEY$" || e.Op=="_KEYHIT") return e.Op;
        string alias; if(e.Args.Count==0 && aliases.TryGetValue(e.Op,out alias)) return alias;
        if(e.Args.Count==1 && (e.Op=="UCASE$" || e.Op=="LCASE$" || e.Op=="ASC")) {
            string inner=Input(e.Args[0]); if(inner!=null) return e.Op+":"+inner;
        }
        return null;
    }
    public static string Key(long code) {
        code=Math.Abs(code);
        if(code>=97 && code<=122) return ((char)code).ToString();
        if(code>=65 && code<=90) return "upper_"+Char.ToLowerInvariant((char)code);
        if(code>=48 && code<=57) return ((char)code).ToString();
        switch(code) { case 8:return "backspace"; case 9:return "tab"; case 13:return "return"; case 27:return "escape"; case 32:return "space"; case 42:return "asterisk"; case 35:return "hash";
            case 43:return "plus"; case 45:return "minus";
            case 18432:return "up"; case 19200:return "left"; case 19712:return "right"; case 20480:return "down";
            case 18176:return "home"; case 20224:return "end"; case 18688:return "pageup"; case 20736:return "pagedown"; case 20992:return "insert"; case 21248:return "delete";
            case 100306:return "lctrl"; case 100305:return "rctrl"; case 100304:return "lshift"; case 100303:return "rshift"; case 100308:return "lalt"; case 100307:return "ralt";
        }
        if(code>=15104 && code<=17408 && code%256==0) return "f"+((code-15104)/256+1);
        if(code==34048) return "f11"; if(code==34304) return "f12";
        if(code>=33 && code<=126) return "char_"+code;
        return "unsupported:"+code;
    }
    string InputKey(string input,object value) {
        if(value==null) return null;
        if(input.Contains("INKEY$") && !input.StartsWith("ASC:")) {
            string s=value as string; if(s==null || s.Length==0) return null;
            if(s.Length==2 && s[0]==0) return Key((long)s[1]*256);
            if(s.Length!=1) return "unsupported:text:"+s;
            if(input.StartsWith("UCASE$:")) { if(s!=s.ToUpperInvariant()) return "unsupported:unreachable-case"; s=s.ToLowerInvariant(); }
            if(input.StartsWith("LCASE$:")) { if(s!=s.ToLowerInvariant()) return "unsupported:unreachable-case"; }
            return Key(s[0]);
        }
        if(value is long && (long)value!=0) return Key((long)value);
        return null;
    }
    void Add(string key,string kind,int grp) {
        if(key==null) return;
        if(report.Findings.Count>=10000) { Here("Input occurrence limit reached; analysis is incomplete."); return; }
        if(!report.Findings.Any(f=>f.File==current.File && f.Line==current.Line && f.Key==key && f.Group==grp))
            report.Findings.Add(new Finding {Key=key,Kind=kind,File=current.File,Line=current.Line,Group=grp,Evidence=current.Text.Length>240 ? current.Text.Substring(0,240)+"..." : current.Text});
    }
    string LeafKey(Expr e) {
        if(e.Op=="_KEYDOWN" && e.Args.Count==1) { object v=Value(e.Args[0]); return v is long && (long)v!=0 ? Key((long)v) : null; }
        if(e.Op=="_MOUSEBUTTON" && e.Args.Count==1) { object v=Value(e.Args[0]); if(v is long) { if((long)v==1)return "mouse_left"; if((long)v==2)return "mouse_right"; if((long)v==3)return "mouse_middle"; } }
        if(e.Op=="=" && e.Args.Count==2) {
            string input=Input(e.Args[0]); if(input!=null) return InputKey(input,Value(e.Args[1]));
            input=Input(e.Args[1]); if(input!=null) return InputKey(input,Value(e.Args[0]));
        }
        return null;
    }
    bool RangeBounds(Expr e,out Expr subject,out long first,out long last) {
        subject=null; first=last=0;
        if(e.Op!="AND" || e.Args.Count!=2) return false;
        Expr a=e.Args[0], b=e.Args[1];
        if(a.Args.Count!=2 || b.Args.Count!=2 || a.Args[0].Op!=b.Args[0].Op) return false;
        string input=Input(a.Args[0]); if(input==null || input!=Input(b.Args[0])) return false;
        if(a.Op=="<" || a.Op=="<=") { Expr swap=a; a=b; b=swap; }
        if((a.Op!=">=" && a.Op!=">") || (b.Op!="<=" && b.Op!="<")) return false;
        object lo=Value(a.Args[1]),hi=Value(b.Args[1]);
        if(!(lo is long) || !(hi is long)) return false;
        try { first=checked((long)lo+(a.Op==">" ? 1:0)); last=checked((long)hi-(b.Op=="<" ? 1:0)); }
        catch(OverflowException) { return false; }
        if(last<first || (decimal)last-first>64)return false;
        subject=a.Args[0];
        return true;
    }
    bool Range(Expr e) {
        Expr subject; long first,last;
        if(!RangeBounds(e,out subject,out first,out last)) return false;
        for(long n=first;;n++) {
            Add(InputKey(Input(subject),n),"Input range (each value may select a different action)",++group);
            if(n==last) break;
        }
        return true;
    }
    int DecodePosition(List<Token> tokens,int start,string alias) {
        // Only a direct data assignment, immediately guarded by the finite
        // range we enumerate. Never infer guards across calls, ELSE, labels,
        // intervening writes or an assignment back into an input variable.
        if(alias==null || start>=tokens.Count) return -1;
        if(tokens[start].Text=="LET") start++;
        if(start+2>=tokens.Count || tokens[start].Quoted || aliases.ContainsKey(tokens[start].Text) ||
           !Regex.IsMatch(tokens[start].Text,@"^[A-Z_][A-Z0-9_]*[$%&!#]?$") || tokens[start+1].Text!="=") return -1;
        Parser parser=new Parser(tokens,start+2); Expr value=parser.Read();
        if(parser.Pos!=tokens.Count || (value.Op!="-" && value.Op!="+") || value.Args.Count!=2 ||
           value.Args[0].Op!=alias || value.Args[0].Args.Count!=0 || !(Value(value.Args[1]) is long)) return -1;
        return start+2;
    }
    bool FixedInputValue(string input,object value) {
        bool text=input.Contains("INKEY$") && !input.StartsWith("ASC:");
        if(text ? !(value is string) : !(value is long)) return false;
        if(text ? (string)value=="" : (long)value==0) return true;
        if(value is long && (long)value==Int64.MinValue) return false;
        string key=InputKey(input,value);
        return key!=null && !key.StartsWith("unsupported:");
    }
    bool Alternatives(Expr e,List<string> keys) {
        if(e.Op=="OR") return Alternatives(e.Args[0],keys) && Alternatives(e.Args[1],keys);
        string key=LeafKey(e); if(key==null) return false; keys.Add(key); return true;
    }
    void Walk(Expr e,bool boundedDecode=false) {
        if(Range(e)) return;
        if(e.Op=="AND") {
            List<string> held=new List<string>(); HeldTogether(e,held);
            string[] keys=held.Distinct().ToArray();
            if(keys.Length>1 && !report.Combinations.Any(c=>c.File==current.File && c.Line==current.Line && c.Keys.SequenceEqual(keys)))
                report.Combinations.Add(new Combination {Keys=keys,File=current.File,Line=current.Line});
        }
        List<string> alternatives=new List<string>();
        if(e.Op=="OR" && Alternatives(e,alternatives)) { int g=++group; foreach(string key in alternatives) Add(key,"Alternative input",g); return; }
        string found=LeafKey(e);
        if(found!=null) { Add(found,e.Op=="_KEYDOWN" ? "Held key" : "Input comparison",++group); return; }
        if(e.Op=="_KEYDOWN" || e.Op=="_MOUSEBUTTON") Here("Computed or unsupported "+e.Op+" input; assign it manually.");
        if(e.Op=="_MOUSEX" || e.Op=="_MOUSEMOVEMENTX") report.MouseX=true;
        if(e.Op=="_MOUSEY" || e.Op=="_MOUSEMOVEMENTY") report.MouseY=true;
        if(e.Op=="_MOUSEWHEEL") Here("Mouse wheel input needs manual adaptation; the controller mapper has no wheel binding.");
        if(new[]{"_BUTTON","_BUTTONCHANGE","_AXIS","_WHEEL","STICK","STRIG","INP"}.Contains(e.Op)) Here("Raw device/event input ("+e.Op+") needs manual review; keyboard mappings do not define its device layout.");
        if(e.Args.Any(x=>Input(x)!=null) && !boundedDecode && !new[]{"=","<>","<",">","<=",">=","UCASE$","LCASE$","ASC"}.Contains(e.Op)) Here("Input is transformed or passed onward ("+e.Op+"); additional controls may need manual assignment.");
        if(boundedDecode) Note("Numeric menu choice decoded from an immediately checked key range; every key in that range is included.");
        if(new[]{"=","<>","<",">","<=",">="}.Contains(e.Op) && e.Args.Count==2) {
            for(int side=0;side<2;side++) {
                string input=Input(e.Args[side]); if(input==null) continue; object v=Value(e.Args[1-side]);
                if(v is string && (string)v=="") report.AnyKey=true;
                else if(v is long && (long)v==0) { if(e.Op=="<>") report.AnyKey=true; }
                else if(e.Op=="<>") { string k=InputKey(input,v); if(k!=null) Add(k,"Input comparison",++group); }
                else Here("Input comparison/range could not be resolved exactly; review this condition.");
            }
        }
        foreach(Expr arg in e.Args) Walk(arg);
    }
    void HeldTogether(Expr e,List<string> keys) {
        if(e.Op=="AND") { foreach(Expr child in e.Args) HeldTogether(child,keys); }
        else if(e.Op=="_KEYDOWN" || e.Op=="_MOUSEBUTTON") { string key=LeafKey(e); if(key!=null)keys.Add(key); }
    }
    void Compatibility(string code,string message) {
        if(report.Compatibility.Any(f=>f.Code==code && f.File==current.File && f.Line==current.Line)) return;
        if(report.Compatibility.Count>=500) { LoadWarn("Compatibility finding limit reached (500); further findings were omitted."); return; }
        report.Compatibility.Add(new CompatibilityFinding { Code=code,Message=message,File=current.File,Line=current.Line,
            PossibleBranch=current.PossibleBranch,Evidence=current.Text.Length>240 ? current.Text.Substring(0,240)+"..." : current.Text });
    }
    // OpenGL keywords from this compiler's syntax_highlighter_list.bas; ordinary names such as _GLOW are not APIs.
    static readonly HashSet<string> OpenGlKeywords=new HashSet<string>((
        "_GL|_GLACCUM|_GLALPHAFUNC|_GLARETEXTURESRESIDENT|_GLARRAYELEMENT|_GLBEGIN|_GLBINDTEXTURE|_GLBITMAP|" +
        "_GLBLENDFUNC|_GLCALLLIST|_GLCALLLISTS|_GLCLEAR|_GLCLEARACCUM|_GLCLEARCOLOR|_GLCLEARDEPTH|_GLCLEARINDEX|" +
        "_GLCLEARSTENCIL|_GLCLIPPLANE|_GLCOLOR3B|_GLCOLOR3BV|_GLCOLOR3D|_GLCOLOR3DV|_GLCOLOR3F|_GLCOLOR3FV|" +
        "_GLCOLOR3I|_GLCOLOR3IV|_GLCOLOR3S|_GLCOLOR3SV|_GLCOLOR3UB|_GLCOLOR3UBV|_GLCOLOR3UI|_GLCOLOR3UIV|" +
        "_GLCOLOR3US|_GLCOLOR3USV|_GLCOLOR4B|_GLCOLOR4BV|_GLCOLOR4D|_GLCOLOR4DV|_GLCOLOR4F|_GLCOLOR4FV|" +
        "_GLCOLOR4I|_GLCOLOR4IV|_GLCOLOR4S|_GLCOLOR4SV|_GLCOLOR4UB|_GLCOLOR4UBV|_GLCOLOR4UI|_GLCOLOR4UIV|" +
        "_GLCOLOR4US|_GLCOLOR4USV|_GLCOLORMASK|_GLCOLORMATERIAL|_GLCOLORPOINTER|_GLCOPYPIXELS|_GLCOPYTEXIMAGE1D|_GLCOPYTEXIMAGE2D|" +
        "_GLCOPYTEXSUBIMAGE1D|_GLCOPYTEXSUBIMAGE2D|_GLCULLFACE|_GLDELETELISTS|_GLDELETETEXTURES|_GLDEPTHFUNC|_GLDEPTHMASK|_GLDEPTHRANGE|" +
        "_GLDISABLE|_GLDISABLECLIENTSTATE|_GLDRAWARRAYS|_GLDRAWBUFFER|_GLDRAWELEMENTS|_GLDRAWPIXELS|_GLEDGEFLAG|_GLEDGEFLAGPOINTER|" +
        "_GLEDGEFLAGV|_GLENABLE|_GLENABLECLIENTSTATE|_GLEND|_GLENDLIST|_GLEVALCOORD1D|_GLEVALCOORD1DV|_GLEVALCOORD1F|" +
        "_GLEVALCOORD1FV|_GLEVALCOORD2D|_GLEVALCOORD2DV|_GLEVALCOORD2F|_GLEVALCOORD2FV|_GLEVALMESH1|_GLEVALMESH2|_GLEVALPOINT1|" +
        "_GLEVALPOINT2|_GLFEEDBACKBUFFER|_GLFINISH|_GLFLUSH|_GLFOGF|_GLFOGFV|_GLFOGI|_GLFOGIV|" +
        "_GLFRONTFACE|_GLFRUSTUM|_GLGENLISTS|_GLGENTEXTURES|_GLGETBOOLEANV|_GLGETCLIPPLANE|_GLGETDOUBLEV|_GLGETERROR|" +
        "_GLGETFLOATV|_GLGETINTEGERV|_GLGETLIGHTFV|_GLGETLIGHTIV|_GLGETMAPDV|_GLGETMAPFV|_GLGETMAPIV|_GLGETMATERIALFV|" +
        "_GLGETMATERIALIV|_GLGETPIXELMAPFV|_GLGETPIXELMAPUIV|_GLGETPIXELMAPUSV|_GLGETPOINTERV|_GLGETPOLYGONSTIPPLE|_GLGETSTRING|_GLGETTEXENVFV|" +
        "_GLGETTEXENVIV|_GLGETTEXGENDV|_GLGETTEXGENFV|_GLGETTEXGENIV|_GLGETTEXIMAGE|_GLGETTEXLEVELPARAMETERFV|_GLGETTEXLEVELPARAMETERIV|_GLGETTEXPARAMETERFV|" +
        "_GLGETTEXPARAMETERIV|_GLHINT|_GLINDEXD|_GLINDEXDV|_GLINDEXF|_GLINDEXFV|_GLINDEXI|_GLINDEXIV|" +
        "_GLINDEXMASK|_GLINDEXPOINTER|_GLINDEXS|_GLINDEXSV|_GLINDEXUB|_GLINDEXUBV|_GLINITNAMES|_GLINTERLEAVEDARRAYS|" +
        "_GLISENABLED|_GLISLIST|_GLISTEXTURE|_GLLIGHTF|_GLLIGHTFV|_GLLIGHTI|_GLLIGHTIV|_GLLIGHTMODELF|" +
        "_GLLIGHTMODELFV|_GLLIGHTMODELI|_GLLIGHTMODELIV|_GLLINESTIPPLE|_GLLINEWIDTH|_GLLISTBASE|_GLLOADIDENTITY|_GLLOADMATRIXD|" +
        "_GLLOADMATRIXF|_GLLOADNAME|_GLLOGICOP|_GLMAP1D|_GLMAP1F|_GLMAP2D|_GLMAP2F|_GLMAPGRID1D|" +
        "_GLMAPGRID1F|_GLMAPGRID2D|_GLMAPGRID2F|_GLMATERIALF|_GLMATERIALFV|_GLMATERIALI|_GLMATERIALIV|_GLMATRIXMODE|" +
        "_GLMULTMATRIXD|_GLMULTMATRIXF|_GLNEWLIST|_GLNORMAL3B|_GLNORMAL3BV|_GLNORMAL3D|_GLNORMAL3DV|_GLNORMAL3F|" +
        "_GLNORMAL3FV|_GLNORMAL3I|_GLNORMAL3IV|_GLNORMAL3S|_GLNORMAL3SV|_GLNORMALPOINTER|_GLORTHO|_GLPASSTHROUGH|" +
        "_GLPIXELMAPFV|_GLPIXELMAPUIV|_GLPIXELMAPUSV|_GLPIXELSTOREF|_GLPIXELSTOREI|_GLPIXELTRANSFERF|_GLPIXELTRANSFERI|_GLPIXELZOOM|" +
        "_GLPOINTSIZE|_GLPOLYGONMODE|_GLPOLYGONOFFSET|_GLPOLYGONSTIPPLE|_GLPOPATTRIB|_GLPOPCLIENTATTRIB|_GLPOPMATRIX|_GLPOPNAME|" +
        "_GLPRIORITIZETEXTURES|_GLPUSHATTRIB|_GLPUSHCLIENTATTRIB|_GLPUSHMATRIX|_GLPUSHNAME|_GLRASTERPOS2D|_GLRASTERPOS2DV|_GLRASTERPOS2F|" +
        "_GLRASTERPOS2FV|_GLRASTERPOS2I|_GLRASTERPOS2IV|_GLRASTERPOS2S|_GLRASTERPOS2SV|_GLRASTERPOS3D|_GLRASTERPOS3DV|_GLRASTERPOS3F|" +
        "_GLRASTERPOS3FV|_GLRASTERPOS3I|_GLRASTERPOS3IV|_GLRASTERPOS3S|_GLRASTERPOS3SV|_GLRASTERPOS4D|_GLRASTERPOS4DV|_GLRASTERPOS4F|" +
        "_GLRASTERPOS4FV|_GLRASTERPOS4I|_GLRASTERPOS4IV|_GLRASTERPOS4S|_GLRASTERPOS4SV|_GLREADBUFFER|_GLREADPIXELS|_GLRECTD|" +
        "_GLRECTDV|_GLRECTF|_GLRECTFV|_GLRECTI|_GLRECTIV|_GLRECTS|_GLRECTSV|_GLRENDER|" +
        "_GLRENDERMODE|_GLROTATED|_GLROTATEF|_GLSCALED|_GLSCALEF|_GLSCISSOR|_GLSELECTBUFFER|_GLSHADEMODEL|" +
        "_GLSTENCILFUNC|_GLSTENCILMASK|_GLSTENCILOP|_GLTEXCOORD1D|_GLTEXCOORD1DV|_GLTEXCOORD1F|_GLTEXCOORD1FV|_GLTEXCOORD1I|" +
        "_GLTEXCOORD1IV|_GLTEXCOORD1S|_GLTEXCOORD1SV|_GLTEXCOORD2D|_GLTEXCOORD2DV|_GLTEXCOORD2F|_GLTEXCOORD2FV|_GLTEXCOORD2I|" +
        "_GLTEXCOORD2IV|_GLTEXCOORD2S|_GLTEXCOORD2SV|_GLTEXCOORD3D|_GLTEXCOORD3DV|_GLTEXCOORD3F|_GLTEXCOORD3FV|_GLTEXCOORD3I|" +
        "_GLTEXCOORD3IV|_GLTEXCOORD3S|_GLTEXCOORD3SV|_GLTEXCOORD4D|_GLTEXCOORD4DV|_GLTEXCOORD4F|_GLTEXCOORD4FV|_GLTEXCOORD4I|" +
        "_GLTEXCOORD4IV|_GLTEXCOORD4S|_GLTEXCOORD4SV|_GLTEXCOORDPOINTER|_GLTEXENVF|_GLTEXENVFV|_GLTEXENVI|_GLTEXENVIV|" +
        "_GLTEXGEND|_GLTEXGENDV|_GLTEXGENF|_GLTEXGENFV|_GLTEXGENI|_GLTEXGENIV|_GLTEXIMAGE1D|_GLTEXIMAGE2D|" +
        "_GLTEXPARAMETERF|_GLTEXPARAMETERFV|_GLTEXPARAMETERI|_GLTEXPARAMETERIV|_GLTEXSUBIMAGE1D|_GLTEXSUBIMAGE2D|_GLTRANSLATED|_GLTRANSLATEF|" +
        "_GLUPERSPECTIVE|_GLVERTEX2D|_GLVERTEX2DV|_GLVERTEX2F|_GLVERTEX2FV|_GLVERTEX2I|_GLVERTEX2IV|_GLVERTEX2S|" +
        "_GLVERTEX2SV|_GLVERTEX3D|_GLVERTEX3DV|_GLVERTEX3F|_GLVERTEX3FV|_GLVERTEX3I|_GLVERTEX3IV|_GLVERTEX3S|" +
        "_GLVERTEX3SV|_GLVERTEX4D|_GLVERTEX4DV|_GLVERTEX4F|_GLVERTEX4FV|_GLVERTEX4I|_GLVERTEX4IV|_GLVERTEX4S|" +
        "_GLVERTEX4SV|_GLVERTEXPOINTER|_GLVIEWPORT"
    ).Split('|'));
    void Audit(List<Token> tokens) {
        if(tokens[0].Text=="DATA" || (tokens.Count>1 && Regex.IsMatch(tokens[0].Text,@"^\d+$") && tokens[1].Text=="DATA")) return;
        // Match whole code tokens only. Literals are blanked so PRINT examples,
        // comments and library filenames cannot accidentally become instructions.
        string code=String.Join(" ",tokens.Select(t=>t.Quoted ? "\"\"" : t.Text));
        var words=new HashSet<string>(tokens.Where(t=>!t.Quoted).Select(t=>t.Text));
        if(Regex.IsMatch(code,@"\bDECLARE\s+(?:(?:DYNAMIC|CUSTOMTYPE|STATIC)\s+)*LIBRARY\b"))
            Compatibility("NATIVE-LIBRARY","Native library/API declaration needs review. Supply a library or header built for the selected ARM target and pointer size; Windows DLLs and x86/x64 binaries cannot be reused directly.");
        if(words.Overlaps(OpenGlKeywords))
            Compatibility("DESKTOP-OPENGL","Desktop OpenGL calls are unsupported by this console builder. Replace them with supported QB64 drawing commands.");
        if(Regex.IsMatch(code,@"\$ CONSOLE : ONLY\b"))
            Compatibility("CONSOLE-ONLY","$CONSOLE:ONLY is unsupported by this graphical console builder. Use a graphical QB64 program.");
        if(words.Overlaps(new[]{"SHELL","_SHELLHIDE","CHAIN","RUN"}))
            Compatibility("EXTERNAL-PROGRAM","External command/program execution needs review. PC commands and executables may be absent or incompatible on the console; replace them or provide a target-compatible implementation.");
        if(words.Overlaps(new[]{"INP","OUT","WAIT","INTERRUPT","INTERRUPTX"}) || Regex.IsMatch(code,@"\b(?:CALL ABSOLUTE|DEF SEG)\b"))
            Compatibility("LEGACY-HARDWARE","Legacy PC port, interrupt or machine-code access is not portable to ARM consoles. Replace it with supported input/runtime operations.");
        if(words.Overlaps(new[]{"_WINDOWHANDLE","_SCREENPRINT","_SCREENIMAGE","_SCREENCLICK"}))
            Compatibility("DESKTOP-API","Desktop window/screen integration needs review on the console. Use the game's own graphics and input where possible.");
        // _INTEGER64, DOUBLE, _OFFSET and ordinary _MEM use are valid. Flag only
        // specific fixed-width pointer patterns, not every 64-bit data operation.
        if(Regex.IsMatch(code,@"\b(?:CLNG|CINT|_CV)\s*\([^\r\n]*\b_OFFSET\b") ||
           Regex.IsMatch(code,@"(?:^|\bTHEN |\bELSE |\bLET )[A-Z_][A-Z0-9_]*(?:&&|&|%)\s*=\s*(?:_OFFSET\b|[A-Z_][A-Z0-9_]*\.OFFSET\b)"))
            Compatibility("POINTER-WIDTH","A pointer is converted or assigned to a fixed-width integer. Review for truncation or an assumed 8-byte layout; store addresses as _OFFSET and derive sizes with LEN instead of assuming 4 or 8 bytes.");
        if(Regex.IsMatch(code,@"\b(?:_OFFSET|[A-Z_][A-Z0-9_]*\.OFFSET)\b") &&
           Regex.IsMatch(code,@"(?:\+|\-|\*|/|\\)\s*(?:4|8)\b"))
            Compatibility("POINTER-LAYOUT","Pointer arithmetic uses a literal 4 or 8. This may be an intentional data stride; check that it does not assume a pointer/record size. Use LEN of the actual type where appropriate.");
    }
    void Scan() {
        Stack<string> selects=new Stack<string>(); int inputReads=0;
        string pendingDecodeAlias=null,pendingDecodeFile=null;
        Dictionary<string,object> outerConstants=null;
        Dictionary<string,string> outerAliases=null;
        foreach(Statement st in statements) {
            Limit(); current=st; List<Token> t=Lex(st.Text); if(t.Count==0) continue;
            int decodePosition=DecodePosition(t,0,pendingDecodeFile==st.File ? pendingDecodeAlias : null);
            pendingDecodeAlias=null; pendingDecodeFile=null;
            if(t[0].Text=="IF" || t[0].Text=="ELSEIF") {
                Parser condition=new Parser(t,1); Expr subject; long first,last;
                Expr test=condition.Read();
                if(condition.Pos<t.Count && t[condition.Pos].Text=="THEN" && RangeBounds(test,out subject,out first,out last) &&
                   subject.Args.Count==0 && aliases.ContainsKey(subject.Op) &&
                   (!Input(subject).Contains("INKEY$") || Input(subject).StartsWith("ASC:"))) {
                    if(condition.Pos==t.Count-1) { pendingDecodeAlias=subject.Op; pendingDecodeFile=st.File; }
                    else decodePosition=DecodePosition(t,condition.Pos+1,subject.Op);
                }
            }
            Audit(t);
            if(t.Count>1 && t[0].Text=="ON" && t[1].Text=="KEY") Here("ON KEY event handling needs manual review.");
            if(t[0].Text=="SUB" || t[0].Text=="FUNCTION") {
                outerConstants=new Dictionary<string,object>(constants); outerAliases=new Dictionary<string,string>(aliases);
                aliases.Clear(); selects.Clear();
            } else if(t.Count>1 && t[0].Text=="END" && (t[1].Text=="SUB" || t[1].Text=="FUNCTION")) {
                if(outerConstants!=null) { constants.Clear(); foreach(var pair in outerConstants) constants[pair.Key]=pair.Value; }
                aliases.Clear(); if(outerAliases!=null) foreach(var pair in outerAliases) aliases[pair.Key]=pair.Value;
                selects.Clear(); outerConstants=null; outerAliases=null;
            }
            if(t[0].Text=="CONST") {
                int p=1; while(p+1<t.Count) { string name=t[p++].Text; if(t[p++].Text!="=")break; Parser parser=new Parser(t,p); Expr value=parser.Read(); object v=Value(value); if(v!=null) constants[name]=v; p=parser.Pos; if(p<t.Count && t[p].Text==",")p++; else break; }
                continue;
            }
            if(t.Count>2 && t[0].Text=="SELECT" && t[1].Text=="CASE") { Expr selector=new Parser(t,2).Read(); Walk(selector); selects.Push(Input(selector) ?? ""); continue; }
            if(t.Count>1 && t[0].Text=="END" && t[1].Text=="SELECT") { if(selects.Count>0)selects.Pop(); continue; }
            if(t[0].Text=="CASE" && selects.Count>0 && selects.Peek()!="") {
                string input=selects.Peek(); int p=1; int g=++group;
                while(p<t.Count && t[p].Text!="ELSE") {
                    Parser parser=new Parser(t,p); Expr expr=parser.Read(); object value=Value(expr); p=parser.Pos;
                    if(p<t.Count && t[p].Text=="TO") {
                        parser=new Parser(t,p+1); object end=Value(parser.Read()); p=parser.Pos;
                        if(value is long && end is long && (long)end>=(long)value && (long)end-(long)value<=64) { for(long n=(long)value;n<=(long)end;n++) Add(InputKey(input,n),"CASE range (each value may select a different action)",++group); }
                        else Here("Computed or large CASE range needs manual review.");
                    } else { string key=InputKey(input,value); if(key!=null)Add(key,"CASE alternative",g); else Here("Unresolved CASE input; review manually."); }
                    if(p<t.Count && t[p].Text==",")p++; else break;
                }
                continue;
            }
            // Preserve possible input aliases across control-flow branches. Fixed
            // resets/substitutions are informational; unresolved replacements warn.
            for(int i=0;i+2<t.Count;i++) {
                if(t[i].Quoted || t[i+1].Text!="=" || !Regex.IsMatch(t[i].Text,@"^[A-Z_][A-Z0-9_]*[$%&!#]?$")) continue;
                if(i>0 && t[i-1].Text!="THEN" && t[i-1].Text!="ELSE" && t[i-1].Text!="LET") continue;
                Expr rhs=new Parser(t,i+2).Read(); string input=Input(rhs);
                if(input!=null) { string old; if(aliases.TryGetValue(t[i].Text,out old) && old!=input) Here("Input alias changes type; review its comparisons."); aliases[t[i].Text]=input; }
                else if(aliases.ContainsKey(t[i].Text)) {
                    if(FixedInputValue(aliases[t[i].Text],Value(rhs)))
                        Note("Fixed input reset/substitution for "+t[i].Text+"; possible physical-key comparisons are retained conservatively.");
                    else Here("Input variable is reassigned from an unresolved or unsupported value; review its later comparisons.");
                }
            }
            // Parse expressions at statement keywords and punctuation boundaries. The
            // parser consumes entire expressions, so OR groups retain their structure.
            for(int p=0;p<t.Count;) {
                if(t[p].Quoted) { p++; continue; }
                if(p+1<t.Count && t[p+1].Text=="=" && (p==0 || t[p-1].Text=="THEN" || t[p-1].Text=="ELSE" || t[p-1].Text=="LET")) { p+=2; continue; }
                if(t[p].Text=="INKEY$" || t[p].Text=="_KEYHIT") inputReads++;
                if(new[]{"IF","ELSEIF","THEN","ELSE","WHILE","UNTIL","DO","LOOP","LET","PRINT","?","DIM","AS","SLEEP"}.Contains(t[p].Text)) { if(t[p].Text=="SLEEP")report.AnyKey=true; p++; continue; }
                Parser parser=new Parser(t,p); Expr expression=parser.Read(); Walk(expression,p==decodePosition); p=Math.Max(p+1,parser.Pos);
            }
            // An input read may be nested in an assignment/call consumed above.
            if(t.Any(x=>!x.Quoted && (x.Text=="INKEY$" || x.Text=="_KEYHIT"))) inputReads++;
        }
        if(inputReads>0 && report.Findings.Count==0 && !report.AnyKey) Warn("Keyboard input is read but no fixed keys were resolved. Review its data flow or configuration files.");
        if(report.Findings.Count==0 && !report.AnyKey && !report.MouseX && !report.MouseY) Warn("No fixed controls were identified. This does not prove that the program has no controls.");
    }
}
}
