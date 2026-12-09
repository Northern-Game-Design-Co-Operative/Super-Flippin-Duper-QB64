using System;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

public sealed class DownloadFixture : IDisposable
{
    TcpListener listener;
    public byte[] Data = new byte[6 * 1024 * 1024 + 17];
    public int RangeRequests, FullRequests;
    public string Url;
    public DownloadFixture()
    {
        for (int i = 0; i < Data.Length; i++) Data[i] = (byte)(i % 251);
        listener = new TcpListener(IPAddress.Loopback, 0); listener.Start();
        Url = "http://127.0.0.1:" + ((IPEndPoint)listener.LocalEndpoint).Port;
        Task.Run(() => {
            try { while (true) { var client = listener.AcceptTcpClient(); Task.Run(() => Serve(client)); } }
            catch (SocketException) { } catch (ObjectDisposedException) { }
        });
    }
    void Serve(TcpClient client)
    {
        try {
            using (client)
            using (var stream = client.GetStream()) {
                var reader = new StreamReader(stream, Encoding.ASCII, false, 1024, true);
                string path = reader.ReadLine().Split(' ')[1];
                long first = 0, last = Data.Length - 1; bool range = false;
                string line;
                while (!string.IsNullOrEmpty(line = reader.ReadLine())) {
                    if (line.StartsWith("Range:", StringComparison.OrdinalIgnoreCase)) {
                        var numbers = line.Substring(line.IndexOf('=') + 1).Split('-');
                        first = long.Parse(numbers[0]); last = long.Parse(numbers[1]); range = true;
                    }
                }
                if (range) Interlocked.Increment(ref RangeRequests); else Interlocked.Increment(ref FullRequests);
                if (path == "/full") { range = false; first = 0; last = Data.Length - 1; }
                long length = last - first + 1;
                string headers = "HTTP/1.1 " + (range ? "206 Partial Content" : "200 OK") + "\r\nConnection: close\r\nContent-Length: " + length + "\r\n";
                if (range) headers += "Content-Range: bytes " + (first + (path == "/bad-range" ? 1 : 0)) + "-" + last + "/" + Data.Length + "\r\n";
                byte[] header = Encoding.ASCII.GetBytes(headers + "\r\n"); stream.Write(header, 0, header.Length);
                if (path == "/corrupt") {
                    byte[] bad = new byte[length]; stream.Write(bad, 0, bad.Length);
                } else if (path == "/truncated" && length > 1) {
                    stream.Write(Data, (int)first, (int)length / 2);
                } else stream.Write(Data, (int)first, (int)length);
            }
        } catch (IOException) { } catch (SocketException) { }
    }
    public void Dispose() { listener.Stop(); }
}
