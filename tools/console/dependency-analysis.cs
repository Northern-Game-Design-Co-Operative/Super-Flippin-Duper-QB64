// Windows counterpart of dependencies.py. Offline, bounded; never executes BASIC.
using System;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Collections.Generic;
using System.Linq;
using System.Security.Cryptography;

namespace SfdDependencies {
public class Row {
    public string id,file,kind,expression,expected,host,include_source;
    public int line; public bool possible,nonportable;
}
public class Report {
    public int version=1; public string target,source,fingerprint;
    public List<Row> rows=new List<Row>(); public List<string> errors=new List<string>();
}
public class Token { public string Text; public Token(string text) { Text=text; } }
class Branch { public bool Parent,Unknown,Taken; }
public class Scanner {
    static Regex token=new Regex("\"(?:[^\"\\r\\n]|\"\")*\"|\\bREM\\b[^\\r\\n]*|'[^\\r\\n]*|[A-Za-z_][\\w$%&!#]*|\\d+|[^\\s]",RegexOptions.IgnoreCase);
    Dictionary<string,string> constants=new Dictionary<string,string>();
    Dictionary<string,int> counts=new Dictionary<string,int>();
    HashSet<string> active=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    List<string> semantic=new List<string>();
    Dictionary<string,string> loaded=new Dictionary<string,string>();
    IDictionary<string,string> includes;
    Report report; int bytes,files,tokens;
    public static string Hash(string value) { using(var sha=SHA256.Create()) return BitConverter.ToString(sha.ComputeHash(Encoding.UTF8.GetBytes(value))).Replace("-","").ToLowerInvariant(); }
    public static Report Analyze(string source,string target,IDictionary<string,string> includes) {
        var s=new Scanner(); s.report=new Report { source=Path.GetFullPath(source),target=target=="gamestation-go"?"go":target }; s.includes=includes;
        try { s.Load(s.report.source,"main",0); } catch(Exception e) { s.report.errors.Add(e.Message); }
        s.report.fingerprint=Hash(s.report.target+"\n"+String.Join("\n",s.report.rows.Select(r=>r.id+"\t"+(r.expected??""))));
        if(s.report.rows.Any(r=>r.expected==null && r.kind!="write" && r.kind!="probe")) s.report.fingerprint=Hash(s.report.fingerprint+"\ndynamic\n"+String.Join("\n",s.semantic));
        return s.report;
    }
    static List<Token> Lex(string text) {
        var ts=new List<Token>();
        foreach(Match m in token.Matches(text)) {
            string t=m.Value;
            if(t.StartsWith("'") || Regex.IsMatch(t,@"^REM\b",RegexOptions.IgnoreCase)) break;
            ts.Add(new Token(t));
        }
        return ts;
    }
    string Value(List<Token> ts) {
        if(ts.Count==0 || ts.Count%2==0) return null;
        var b=new StringBuilder();
        for(int i=0;i<ts.Count;i++) {
            string t=ts[i].Text,v;
            if(i%2==1) { if(t!="+") return null; }
            else if(t.StartsWith("\"")) b.Append(t.Substring(1,t.Length-2).Replace("\"\"","\""));
            else if(constants.TryGetValue(t.ToUpperInvariant(),out v)) b.Append(v);
            else return null;
            if(b.Length>65536) throw new Exception("Dependency constant expression exceeds 64 KiB limit.");
        }
        return b.ToString();
    }
    bool? Condition(string text) {
        text=text.Trim().ToUpperInvariant().Replace(" THEN","");
        var m=Regex.Match(text,@"^(NOT\s+)?(LINUX|WIN|WINDOWS|MAC|MACOSX|32BIT|64BIT)(?:\s*=\s*(TRUE|FALSE|0|1|-1))?$");
        if(!m.Success) return null;
        string name=m.Groups[2].Value;
        if((name=="32BIT" || name=="64BIT") && report.target!="go") return null;
        bool v=name=="LINUX" || (name=="32BIT" && report.target=="go");
        if(m.Groups[3].Value=="FALSE" || m.Groups[3].Value=="0") v=!v;
        if(m.Groups[1].Success) v=!v;
        return v;
    }
    Row Add(string key,string path,int line,string kind,List<Token> ts,string value,bool possible) {
        string expr=String.Join(" ",ts.Select(t=>t.Text));
        string identity=key+"\t"+kind+"\t"+expr;
        if(!counts.ContainsKey(identity)) counts[identity]=0;
        counts[identity]++;
        var r=new Row { id=Hash(identity+"\t"+counts[identity]),file=key,host=path,line=line,kind=kind,expression=expr,expected=value,possible=possible };
        if(value==null) foreach(var t in ts) {
            string v; if(!constants.TryGetValue(t.Text.ToUpperInvariant(),out v)) v=t.Text.StartsWith("\"")?t.Text.Substring(1,t.Text.Length-2):"";
            if(Regex.IsMatch(v,@"^(?:[A-Za-z]:|[/\\]|\.\.[/\\])")) r.nonportable=true;
        }
        report.rows.Add(r); return r;
    }
    void Load(string path,string key,int depth,bool inheritedUnknown=false) {
        if(active.Contains(path)) throw new Exception("Dependency include cycle: "+path);
        if(loaded.ContainsKey(key)) {if(loaded[key]!=path) throw new Exception("Conflicting mappings for repeated include: "+key);return;}
        if(depth>32 || files>=128) throw new Exception("Dependency include depth/file limit exceeded.");
        byte[] data=File.ReadAllBytes(path); bytes+=data.Length;
        if(data.Length>2*1024*1024 || bytes>8*1024*1024) throw new Exception("Dependency source size limit exceeded.");
        string content;
        try { content=new UTF8Encoding(false,true).GetString(data).TrimStart('\uFEFF'); }
        catch(DecoderFallbackException) { content=Encoding.GetEncoding(1252).GetString(data); }
        files++; active.Add(path);loaded[key]=path;
        var branches=new Stack<Branch>(); bool enabled=true; var pending=new List<Token>();
        string[] lines=Regex.Split(content,"\r\n|\n|\r");
        for(int n=0;n<lines.Length;n++) {
            string line=lines[n];
            var directive=Regex.Match(line,@"^\s*\$(IF|ELSEIF|ELSE|END[ -]+IF)\b(.*)",RegexOptions.IgnoreCase);
            if(directive.Success) {
                string kind=directive.Groups[1].Value.ToUpperInvariant(); bool? v=Condition(directive.Groups[2].Value);
                if(kind=="IF") { branches.Push(new Branch {Parent=enabled,Unknown=!v.HasValue,Taken=v==true}); enabled=enabled && v!=false; }
                else if(branches.Count==0) report.errors.Add("Unbalanced conditional in "+key);
                else if(kind.StartsWith("END")) enabled=branches.Pop().Parent;
                else { var b=branches.Peek(); if(kind=="ELSE") v=true; b.Unknown|=!v.HasValue; enabled=b.Parent && (b.Unknown || !b.Taken) && v!=false; b.Taken|=v==true; }
                continue;
            }
            if(!enabled) continue;
            bool possible=inheritedUnknown || branches.Any(b=>b.Unknown);
            var inc=Regex.Match(line,@"^\s*(?:'\s*|REM\s+)?\$INCLUDE\s*:\s*(['""])(.*?)\1",RegexOptions.IgnoreCase);
            if(inc.Success) {
                string name=inc.Groups[2].Value;
                var row=Add(key,path,n+1,"include",new List<Token>{new Token("\""+name+"\"")},name,possible);
                string candidate;
                if(!includes.TryGetValue(row.id,out candidate) || String.IsNullOrEmpty(candidate)) candidate=Path.GetFullPath(Path.Combine(Path.GetDirectoryName(path),name));
                row.include_source=candidate;
                if(File.Exists(candidate)) Load(candidate,key+"/"+name.Replace('\\','/'),depth+1,possible);
                else report.errors.Add("Missing include at "+key+":"+(n+1)+": "+name);
                continue;
            }
            if(Regex.IsMatch(line,@"^\s*(?:'\s*|REM\s+)?\$INCLUDE\b",RegexOptions.IgnoreCase)) {report.errors.Add("Unresolved include in "+key);continue;}
            var ts=Lex(line); if(pending.Count>0) ts=pending.Concat(ts).ToList();
            if(ts.Count>0 && ts[ts.Count-1].Text=="_") {ts.RemoveAt(ts.Count-1);pending=ts;continue;}
            pending=new List<Token>(); if(ts.Count==0) continue;
            semantic.Add(key+"\t"+String.Join(" ",ts.Select(t=>t.Text)));
            tokens+=ts.Count; if(tokens>1000000) throw new Exception("Dependency token limit exceeded.");
            if(ts[0].Text.ToUpperInvariant()=="CONST" && ts.Count>3 && ts[2].Text=="=") {
                string v=Value(ts.Skip(3).ToList()); if(v!=null && !possible) constants[ts[1].Text.ToUpperInvariant()]=v;
            }
            for(int i=0;i<ts.Count;i++) {
                string command=ts[i].Text.ToUpperInvariant(),kind=null;
                switch(command) {
                    case "_SNDOPEN": case "_SNDPLAYFILE": kind="sound";break;
                    case "_LOADIMAGE":kind="image";break; case "_LOADFONT":kind="font";break;
                    case "BLOAD":case "OPEN":kind="data";break;
                    case "_FILEEXISTS":case "_DIREXISTS":kind="probe";break;
                    case "KILL":case "MKDIR":case "RMDIR":case "BSAVE":kind="write";break;
                    case "CHDIR":kind="directory";break;
                }
                if(kind==null) continue;
                int j=i+1; if(j<ts.Count && ts[j].Text=="(") j++;
                int start=j,nesting=0;
                while(j<ts.Count) {
                    string word=ts[j].Text.ToUpperInvariant();
                    if(nesting==0 && new[]{",",")",":","FOR","AS","ELSE","THEN"}.Contains(word)) break;
                    if(word=="(") nesting++; if(word==")") nesting--; j++;
                }
                var args=ts.Skip(start).Take(j-start).ToList(); if(args.Count==0) continue;
                if(command=="OPEN") {
                    if(j<ts.Count && ts[j].Text==",") {
                        string mode=Value(args);int comma=j+1;while(comma<ts.Count && ts[comma].Text!=",") comma++;
                        if(comma>=ts.Count) {report.errors.Add("Unresolved legacy OPEN in "+key);continue;}
                        start=comma+1;j=start;
                        while(j<ts.Count && !new[]{",",":","ELSE"}.Contains(ts[j].Text.ToUpperInvariant())) j++;
                        args=ts.Skip(start).Take(j-start).ToList();if(args.Count==0) {report.errors.Add("Unresolved legacy OPEN in "+key);continue;}
                        mode=(mode??"").ToUpperInvariant();kind=(mode=="O" || mode=="A")?"write":mode=="I"?"data":"readwrite";
                    } else {
                        var tail=ts.Skip(j).Take(5).Select(t=>t.Text.ToUpperInvariant()).ToList();
                        if(tail.Contains("OUTPUT") || tail.Contains("APPEND")) kind="write";
                        else if(!tail.Contains("INPUT")) kind="readwrite";
                    }
                }
                Add(key,path,n+1,kind,args,Value(args),possible);
            }
        }
        if(branches.Count>0 || pending.Count>0) report.errors.Add("Unfinished conditional/continuation in "+key);
        active.Remove(path);
    }
}
}
