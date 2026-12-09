using System;
using System.IO;
using System.Net;
using System.Security.Cryptography;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using System.Collections.Generic;

// No installed Python, curl, package manager or third-party DLL is needed on Windows.
public static class Qb64Download
{
    public static readonly System.Collections.Concurrent.ConcurrentQueue<string> Messages = new System.Collections.Concurrent.ConcurrentQueue<string>();
    public static Task Start(string[] urls, string hash, string destination)
    { return Task.Run(() => Download(urls, hash, destination)); }

    static HttpWebResponse Open(string url, long first, long last)
    {
        var request = (HttpWebRequest)WebRequest.Create(url);
        request.UserAgent = "Super-Flippin-Duper-QB64";
        request.Timeout = 15000; request.ReadWriteTimeout = 15000;
        request.AutomaticDecompression = DecompressionMethods.None;
        if (first >= 0) request.AddRange(first, last);
        return (HttpWebResponse)request.GetResponse();
    }
    static long Range(HttpWebResponse response, long first, long last)
    {
        var match = Regex.Match(response.Headers["Content-Range"] ?? "", @"^bytes (\d+)-(\d+)/(\d+)$");
        if (response.StatusCode != HttpStatusCode.PartialContent || !match.Success ||
            long.Parse(match.Groups[1].Value) != first || long.Parse(match.Groups[2].Value) != last)
            throw new IOException("Server refused the requested byte range.");
        return long.Parse(match.Groups[3].Value);
    }
    public static bool Verified(string path, string hash)
    {
        if (!File.Exists(path)) return false;
        using (var input = File.OpenRead(path))
        using (var digest = SHA256.Create())
            return BitConverter.ToString(digest.ComputeHash(input)).Replace("-", "").Equals(hash, StringComparison.OrdinalIgnoreCase);
    }
    public static void Download(string[] urls, string hash, string destination)
    {
        if (!Regex.IsMatch(hash, "^[a-fA-F0-9]{64}$")) throw new ArgumentException("A pinned SHA-256 is required.");
        ServicePointManager.SecurityProtocol |= SecurityProtocolType.Tls12;
        ServicePointManager.DefaultConnectionLimit = 16;
        if (Verified(destination, hash)) { Messages.Enqueue("Using verified cached download."); return; }
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(destination)));
        string temporary = destination + ".parts-" + Guid.NewGuid().ToString("N");
        Directory.CreateDirectory(temporary);
        try
        {
            var sources = new List<string>(); long total = 0;
            Parallel.ForEach(urls, new ParallelOptions { MaxDegreeOfParallelism = 8 }, url => {
                try {
                    using (var response = Open(url, 0, 0)) {
                        long size = Range(response, 0, 0);
                        using (var input = response.GetResponseStream())
                            if (input.ReadByte() < 0 || input.ReadByte() != -1) throw new IOException("Bad probe length.");
                        lock (sources) { if (total == 0) total = size; if (size == total) sources.Add(url); }
                    }
                } catch (Exception) { }
            });
            string assembled = Path.Combine(temporary, "complete");
            bool complete = false;
            if (sources.Count > 0)
            {
                try {
                    Messages.Enqueue("Parallel download: " + sources.Count + " source(s), up to 8 connections.");
                    const int chunk = 2 * 1024 * 1024;
                    int count = checked((int)((total + chunk - 1) / chunk)); long received = 0;
                    Parallel.For(0, count, new ParallelOptions { MaxDegreeOfParallelism = 8 }, index => {
                        long first = (long)index * chunk, last = Math.Min(total - 1, first + chunk - 1);
                        string part = Path.Combine(temporary, index.ToString());
                        for (int attempt = 0; ; attempt++) {
                            try {
                                using (var response = Open(sources[(index + attempt) % sources.Count], first, last)) {
                                    if (Range(response, first, last) != total) throw new IOException("Inconsistent source length.");
                                    using (var input = response.GetResponseStream())
                                    using (var output = File.Create(part)) {
                                        var buffer = new byte[65536]; long written = 0; int size;
                                        while ((size = input.Read(buffer, 0, buffer.Length)) > 0) {
                                            written += size;
                                            if (written > last - first + 1) throw new IOException("Oversized segment.");
                                            output.Write(buffer, 0, size);
                                        }
                                        if (written != last - first + 1) throw new IOException("Truncated segment.");
                                    }
                                }
                                long done = Interlocked.Add(ref received, last - first + 1);
                                Messages.Enqueue("QB64_DOWNLOAD: " + Math.Min(99, done * 100 / total) + " " + done + " " + total);
                                break;
                            } catch (Exception) { if (attempt >= sources.Count + 1) throw; }
                        }
                    });
                    using (var output = File.Create(assembled))
                        for (int i = 0; i < count; i++)
                            using (var input = File.OpenRead(Path.Combine(temporary, i.ToString()))) input.CopyTo(output);
                    complete = Verified(assembled, hash);
                } catch (Exception error) { Messages.Enqueue("Segment retry exhausted: " + error.Message); }
            }
            // Some CDNs ignore Range. A verified full transfer is a necessary fallback.
            if (!complete)
            {
                Messages.Enqueue("Range transfer unavailable or invalid; retrying a verified full download.");
                foreach (string url in urls) {
                    try {
                        using (var response = Open(url, -1, -1))
                        using (var input = response.GetResponseStream())
                        using (var output = File.Create(assembled)) input.CopyTo(output);
                        if (Verified(assembled, hash)) { complete = true; break; }
                    } catch (Exception) { }
                }
            }
            if (!complete) throw new IOException("Download failed SHA-256 verification or all servers failed.");
            if (File.Exists(destination)) File.Replace(assembled, destination, null);
            else File.Move(assembled, destination);
            Messages.Enqueue("Verified download: " + Path.GetFileName(destination));
        }
        finally { Directory.Delete(temporary, true); }
    }
}
