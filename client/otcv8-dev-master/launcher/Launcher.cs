// OTCv8 Launcher - pobiera z VPS tylko te pliki klienta, ktore sie zmienily.
//
// Kompilacja: build-launcher.ps1 (csc.exe z .NET Framework 4.x - jest w kazdym Windows).
// Konfiguracja: launcher.ini obok exe (opcjonalny, domyslne wartosci ponizej w klasie Config).
//
// 1.2: motyw Flash osadzony w exe, wspolny wyglad launchera i instalacji.
// 1.1: kilka plikow pobieranych naraz, wybor klienta (DirectX/OpenGL), aktualnosci i linki
//      z serwera (news.php obok manifestu), ustawienia zapisywane w launcher.ini.

using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Windows.Forms;
using System.Reflection;
using System.Runtime.InteropServices;

[assembly: AssemblyTitle("OTCv8 Launcher")]
[assembly: AssemblyDescription("Launcher i aktualizator klienta OTCv8")]
[assembly: AssemblyProduct("OTCv8")]
[assembly: AssemblyCompany("OTCv8")]
[assembly: AssemblyCopyright("")]
[assembly: AssemblyVersion("1.3.2.0")]
[assembly: AssemblyFileVersion("1.3.2.0")]
[assembly: ComVisible(false)]

namespace OtcLauncher
{
    // ==================================================================
    // Minimalny parser JSON (bez zaleznosci zewnetrznych)
    // ==================================================================
    static class Json
    {
        public static object Parse(string s)
        {
            int i = 0;
            object v = ParseValue(s, ref i);
            SkipWs(s, ref i);
            return v;
        }

        static void SkipWs(string s, ref int i)
        {
            while (i < s.Length && (s[i] == ' ' || s[i] == '\t' || s[i] == '\r' || s[i] == '\n')) i++;
        }

        static object ParseValue(string s, ref int i)
        {
            SkipWs(s, ref i);
            if (i >= s.Length) throw new FormatException("Nieoczekiwany koniec JSON");
            char c = s[i];
            if (c == '{') return ParseObject(s, ref i);
            if (c == '[') return ParseArray(s, ref i);
            if (c == '"') return ParseString(s, ref i);
            if (c == 't' && s.Length - i >= 4 && s.Substring(i, 4) == "true") { i += 4; return true; }
            if (c == 'f' && s.Length - i >= 5 && s.Substring(i, 5) == "false") { i += 5; return false; }
            if (c == 'n' && s.Length - i >= 4 && s.Substring(i, 4) == "null") { i += 4; return null; }
            return ParseNumber(s, ref i);
        }

        static Dictionary<string, object> ParseObject(string s, ref int i)
        {
            var d = new Dictionary<string, object>(StringComparer.OrdinalIgnoreCase);
            i++; // {
            SkipWs(s, ref i);
            if (i < s.Length && s[i] == '}') { i++; return d; }
            while (true)
            {
                SkipWs(s, ref i);
                string key = ParseString(s, ref i);
                SkipWs(s, ref i);
                if (i >= s.Length || s[i] != ':') throw new FormatException("Oczekiwano ':' w JSON");
                i++;
                d[key] = ParseValue(s, ref i);
                SkipWs(s, ref i);
                if (i >= s.Length) throw new FormatException("Nieoczekiwany koniec obiektu JSON");
                if (s[i] == ',') { i++; continue; }
                if (s[i] == '}') { i++; return d; }
                throw new FormatException("Nieoczekiwany znak w obiekcie JSON: " + s[i]);
            }
        }

        static List<object> ParseArray(string s, ref int i)
        {
            var l = new List<object>();
            i++; // [
            SkipWs(s, ref i);
            if (i < s.Length && s[i] == ']') { i++; return l; }
            while (true)
            {
                l.Add(ParseValue(s, ref i));
                SkipWs(s, ref i);
                if (i >= s.Length) throw new FormatException("Nieoczekiwany koniec tablicy JSON");
                if (s[i] == ',') { i++; continue; }
                if (s[i] == ']') { i++; return l; }
                throw new FormatException("Nieoczekiwany znak w tablicy JSON: " + s[i]);
            }
        }

        static string ParseString(string s, ref int i)
        {
            if (s[i] != '"') throw new FormatException("Oczekiwano tekstu w JSON");
            i++;
            var sb = new StringBuilder();
            while (i < s.Length)
            {
                char c = s[i++];
                if (c == '"') return sb.ToString();
                if (c != '\\') { sb.Append(c); continue; }
                if (i >= s.Length) break;
                char e = s[i++];
                switch (e)
                {
                    case '"': sb.Append('"'); break;
                    case '\\': sb.Append('\\'); break;
                    case '/': sb.Append('/'); break;
                    case 'b': sb.Append('\b'); break;
                    case 'f': sb.Append('\f'); break;
                    case 'n': sb.Append('\n'); break;
                    case 'r': sb.Append('\r'); break;
                    case 't': sb.Append('\t'); break;
                    case 'u':
                        sb.Append((char)ushort.Parse(s.Substring(i, 4), NumberStyles.HexNumber, CultureInfo.InvariantCulture));
                        i += 4;
                        break;
                    default: throw new FormatException("Zly escape w JSON");
                }
            }
            throw new FormatException("Niedomkniety tekst w JSON");
        }

        static double ParseNumber(string s, ref int i)
        {
            int start = i;
            while (i < s.Length && "+-.eE0123456789".IndexOf(s[i]) >= 0) i++;
            return double.Parse(s.Substring(start, i - start), CultureInfo.InvariantCulture);
        }

        // --- pomocnicze gettery ---
        public static string Str(Dictionary<string, object> d, string key, string def)
        {
            object v;
            if (d != null && d.TryGetValue(key, out v) && v is string) return (string)v;
            return def;
        }

        public static long Num(Dictionary<string, object> d, string key, long def)
        {
            object v;
            if (d != null && d.TryGetValue(key, out v) && v is double) return (long)(double)v;
            return def;
        }

        public static bool Bool(Dictionary<string, object> d, string key, bool def)
        {
            object v;
            if (d != null && d.TryGetValue(key, out v))
            {
                if (v is bool) return (bool)v;
                if (v is double) return (double)v != 0;
            }
            return def;
        }
    }

    // ==================================================================
    // Konfiguracja z launcher.ini
    // ==================================================================
    class Config
    {
        public const string Version = "1.3.2";

        public string ManifestUrl = "https://uroborous.net/client/manifest.json";
        public string NewsUrl = "https://uroborous.net/client/news.php";   // pusty = bez panelu aktualnosci
        public string Exe = "otclient_dx.exe";                                    // wybrany klient (launcher zapisuje wybor)
        public string Clients = "DirectX=otclient_dx.exe|OpenGL=otclient_gl.exe"; // zapas, gdy manifest nie ma listy "clients"
        public string Args = "";
        public string Root = "";          // pusty = katalog launchera
        public bool AutoStart = false;    // 1 = uruchom klienta od razu po udanej aktualizacji
        public bool AutoClose = true;     // zamknij launcher po uruchomieniu klienta
        public int Parallel = 4;          // ile plikow pobierac naraz (1..8)
        public string Title = "OTCv8 Launcher";
        // Przyciski w naglowku. news.php moze je nadpisac (wtedy zmiana na serwerze wystarczy).
        public string Website = "https://uroborous.net/";
        public string Register = "https://uroborous.net/register.php";
        public string Discord = "";       // pusty = przycisk ukryty

        public static Config Load(string path)
        {
            var c = new Config();
            if (!File.Exists(path)) return c;
            try
            {
                foreach (string raw in File.ReadAllLines(path, Encoding.UTF8))
                {
                    string line = raw.Trim();
                    if (line.Length == 0 || line[0] == '#' || line[0] == ';' || line[0] == '[') continue;
                    int eq = line.IndexOf('=');
                    if (eq <= 0) continue;
                    string k = line.Substring(0, eq).Trim().ToLowerInvariant();
                    string v = line.Substring(eq + 1).Trim();
                    int n;
                    switch (k)
                    {
                        case "manifest": case "url": c.ManifestUrl = v; break;
                        case "news": c.NewsUrl = v; break;
                        case "exe": if (v.Length > 0) c.Exe = v; break;
                        case "clients": if (v.Length > 0) c.Clients = v; break;
                        case "args": c.Args = v; break;
                        case "root": c.Root = v; break;
                        case "autostart": c.AutoStart = IsTrue(v); break;
                        case "autoclose": c.AutoClose = IsTrue(v); break;
                        case "parallel": if (int.TryParse(v, out n)) c.Parallel = n; break;
                        case "title": if (v.Length > 0) c.Title = v; break;
                        case "website": c.Website = v; break;
                        case "register": c.Register = v; break;
                        case "discord": c.Discord = v; break;
                    }
                }
            }
            catch { }
            return c;
        }

        static bool IsTrue(string v)
        {
            v = v.Trim().ToLowerInvariant();
            return v == "1" || v == "true" || v == "yes" || v == "tak" || v == "on";
        }

        /// Zapisuje jeden klucz do launcher.ini (reszta pliku, komentarze itd. zostaja bez zmian).
        /// Uzywane do: root (pierwsze uruchomienie), exe (wybor klienta), autostart, autoclose.
        public static void Save(string iniPath, string key, string value, Config cfg)
        {
            try
            {
                var lines = new List<string>();
                if (File.Exists(iniPath))
                {
                    lines.AddRange(File.ReadAllLines(iniPath, Encoding.UTF8));
                }
                else
                {
                    lines.Add("# utworzone przez launcher");
                    lines.Add("manifest = " + cfg.ManifestUrl);
                    lines.Add("exe = " + cfg.Exe);
                }

                bool done = false;
                for (int i = 0; i < lines.Count; i++)
                {
                    string t = lines[i].Trim();
                    if (t.Length == 0 || t[0] == '#' || t[0] == ';' || t[0] == '[') continue;
                    int eq = t.IndexOf('=');
                    if (eq <= 0) continue;
                    if (t.Substring(0, eq).Trim().ToLowerInvariant() == key)
                    {
                        lines[i] = key + " = " + value;
                        done = true;
                    }
                }
                if (!done) lines.Add(key + " = " + value);
                File.WriteAllLines(iniPath, lines.ToArray(), new UTF8Encoding(false));
            }
            catch { }
        }
    }

    // ==================================================================
    // Wariant klienta do wyboru w launcherze (DirectX / OpenGL)
    // ==================================================================
    class ClientEntry
    {
        public string Name;
        public string Exe;

        public override string ToString() { return Name; }

        /// Format z launcher.ini: "DirectX=otclient_dx.exe|OpenGL=otclient_gl.exe"
        public static List<ClientEntry> Parse(string spec)
        {
            var list = new List<ClientEntry>();
            if (string.IsNullOrEmpty(spec)) return list;
            foreach (string part in spec.Split('|', ';'))
            {
                string p = part.Trim();
                if (p.Length == 0) continue;
                int eq = p.IndexOf('=');
                string name = eq > 0 ? p.Substring(0, eq).Trim() : p;
                string exe = eq > 0 ? p.Substring(eq + 1).Trim() : p;
                if (exe.Length == 0 || exe.IndexOfAny(new char[] { '/', '\\', ':' }) >= 0) continue;
                list.Add(new ClientEntry { Name = name.Length > 0 ? name : exe, Exe = exe });
            }
            return list;
        }
    }

    // ==================================================================
    // Wpis z manifestu
    // ==================================================================
    class Entry
    {
        public string Path;      // sciezka wzgledna, separator '/'
        public long Size;        // rozmiar oryginalu
        public string Sha256;    // suma oryginalu (hex, male litery)
        public bool Gz;          // czy na serwerze lezy dodatkowo <path>.gz
        public long GzSize;      // rozmiar .gz (do paska postepu)

        public long TransferSize { get { return Gz && GzSize > 0 ? GzSize : Size; } }
    }

    // ==================================================================
    // Cache sum kontrolnych - zeby nie liczyc SHA-256 z 500 MB przy kazdym starcie.
    // Uzywany z kilku watkow pobierajacych naraz, stad lock.
    // ==================================================================
    class HashCache
    {
        class Row { public long Size; public long Mtime; public string Sha; }

        readonly string _file;
        readonly Dictionary<string, Row> _rows = new Dictionary<string, Row>(StringComparer.OrdinalIgnoreCase);
        bool _dirty;

        public HashCache(string file)
        {
            _file = file;
            try
            {
                if (!File.Exists(file)) return;
                foreach (string line in File.ReadAllLines(file, Encoding.UTF8))
                {
                    string[] p = line.Split(new char[] { '|' }, 4);
                    if (p.Length != 4) continue;
                    _rows[p[3]] = new Row
                    {
                        Sha = p[0],
                        Size = long.Parse(p[1], CultureInfo.InvariantCulture),
                        Mtime = long.Parse(p[2], CultureInfo.InvariantCulture)
                    };
                }
            }
            catch { _rows.Clear(); }
        }

        public string Get(string relPath, long size, long mtime)
        {
            lock (_rows)
            {
                Row r;
                if (_rows.TryGetValue(relPath, out r) && r.Size == size && r.Mtime == mtime) return r.Sha;
                return null;
            }
        }

        public void Set(string relPath, long size, long mtime, string sha)
        {
            lock (_rows)
            {
                _rows[relPath] = new Row { Size = size, Mtime = mtime, Sha = sha };
                _dirty = true;
            }
        }

        public void Remove(string relPath)
        {
            lock (_rows)
            {
                if (_rows.Remove(relPath)) _dirty = true;
            }
        }

        public void Save()
        {
            lock (_rows)
            {
                if (!_dirty) return;
                try
                {
                    var sb = new StringBuilder();
                    foreach (var kv in _rows)
                        sb.Append(kv.Value.Sha).Append('|').Append(kv.Value.Size).Append('|')
                          .Append(kv.Value.Mtime).Append('|').Append(kv.Key).Append('\n');
                    // Windows nie pozwala nadpisac pliku z atrybutem "ukryty" - najpierw go zdejmujemy
                    if (File.Exists(_file))
                    {
                        try { File.SetAttributes(_file, FileAttributes.Normal); } catch { }
                    }
                    File.WriteAllText(_file, sb.ToString(), new UTF8Encoding(false));
                    try { File.SetAttributes(_file, FileAttributes.Hidden); } catch { }
                    _dirty = false;
                }
                catch { }
            }
        }
    }

    // ==================================================================
    // Podpis aktualizacji
    //
    // Manifest (lista plikow z ich SHA-256) musi byc podpisany kluczem wydawcy. Bez tego
    // kazdy, kto podmieni pliki na serwerze, moglby podsunac graczom wlasne exe - launcher
    // ufal manifestowi tylko dlatego, ze lezal pod wlasciwym adresem.
    // ==================================================================
    static class UpdateKeys
    {
        // Klucze publiczne RSA (modul w base64; wykladnik 65537), ktorymi wolno podpisac
        // manifest. Klucz prywatny ma tylko wydawca (publish-client.py --sign-key).
        // Wymiana klucza: najpierw wydac launcher znajacy OBA, potem podpisywac nowym.
        static readonly string[] Moduli =
        {
            // Klucz wygenerowany 27.10.2026 po reinstalacji VPS (poprzedni przepadl).
            "nlQs9FD8QaVvO+tmzHR1SWSvge2BnVzSCVJd9LzMIt3pLQj9Ld6X2JyYFyBjNAjM+tN5f8vr74AyWcUoQp/rQ7UJ" +
            "KdFL5g4FCC6+ZIvvkahtNYGBvdLElVOwErCpq1Ci/dxu/M2uAzKqb6Tg3F6yfH+ETryMBBLmvWtrS4QnRqqBVf+E" +
            "LITTKgJ3LLTzHp9dIok9pkf9yQHw9ibqnEOxJDfKEPe0UH0Ls9PCjbbL/j8Uzk3y3TVG84cm3n+GZD0/lhsASy7J" +
            "LO5GmKrZNRHldLPEZblqE7PnPqhmb2iy4v/shUrfSXRkXzqmVrHMjStrhHiTW8CH6F/BrLk66qERjHAw6YAzs2fO" +
            "AR4VuYliEkFeBkHHs7JvudcA5eBIoClCWOMgCKOC71yHdNZedFSLQ5uNKXlIz/tThPgaHNbKF2erT4P9EJZaKPT7" +
            "JyNZW/MJ/4qOpmCmTuCmKC6rRcNiCqK518PEFJnPuSC3ttmeK1Poqkc6fmt6YSjxFs0SsNs5"
        };

        /// Podpis RSA-SHA256 (PKCS#1 v1.5) nad dokladnymi bajtami manifestu.
        public static bool Verify(byte[] data, byte[] signature)
        {
            if (data == null || signature == null || signature.Length == 0) return false;

            byte[] hash;
            using (var sha = SHA256.Create()) hash = sha.ComputeHash(data);
            string oid = CryptoConfig.MapNameToOID("SHA256");

            foreach (string modulus in Moduli)
            {
                try
                {
                    using (var rsa = new RSACryptoServiceProvider())
                    {
                        var key = new RSAParameters();
                        key.Modulus = Convert.FromBase64String(modulus);
                        key.Exponent = new byte[] { 1, 0, 1 };
                        rsa.ImportParameters(key);
                        if (rsa.VerifyHash(hash, oid, signature)) return true;
                    }
                }
                catch (CryptographicException) { }
            }
            return false;
        }
    }

    // ==================================================================
    // Serce launchera - sprawdzanie i pobieranie plikow
    // ==================================================================
    class Updater
    {
        public const int MaxRetries = 3;

        readonly Config _cfg;
        readonly string _root;
        readonly HashCache _cache;
        readonly string _tmpDir;
        readonly string _launcherName;

        int _manifestCount;      // ile plikow jest w manifescie (do kafelkow w oknie)

        volatile bool _cancel;   // uzytkownik zamknal okno / anulowal
        volatile bool _stop;     // jeden z plikow sie nie udal - reszta watkow ma sie zatrzymac

        // callbacki do UI (wolane z watku roboczego)
        public Action<string> OnStatus = delegate { };
        public Action<string> OnLog = delegate { };
        public Action<double, string> OnFileProgress = delegate { };   // 0..1, opis
        public Action<double, string> OnTotalProgress = delegate { };  // 0..1, opis
        public Action<string> OnSpeed = delegate { };                  // "3.2 MB/s" albo ""
        public Action<List<ClientEntry>> OnClients = delegate { };     // lista klientow z manifestu
        public Action<bool, string> OnFinished = delegate { };         // ok, komunikat
        public Action<Stats> OnStats = delegate { };                   // liczby dla kafelkow w oknie

        /// Stan aktualizacji w liczbach - okno robi z tego kafelki i kroki.
        public class Stats
        {
            public int Phase;           // 0 sprawdzanie, 1 pobieranie, 2 koniec
            public int FilesOnServer;   // ile plikow jest w manifescie
            public int FilesQueued;     // ile trzeba pobrac
            public int FilesDone;       // ile zrobione w biezacej fazie
            public long BytesDone;
            public long BytesTotal;
            public double Speed;        // bajtow na sekunde
            public double SecondsLeft;  // NaN = jeszcze nie wiadomo
        }

        public bool SelfUpdatePending { get; private set; }
        public string SelfUpdateNewFile { get; private set; }

        public Updater(Config cfg, string root)
        {
            _cfg = cfg;
            _root = root;
            _tmpDir = Path.Combine(_root, ".launcher-tmp");
            _cache = new HashCache(Path.Combine(_root, ".launcher-cache"));
            _launcherName = Path.GetFileName(Application.ExecutablePath);
        }

        public void Cancel() { _cancel = true; }

        void ThrowIfCancelled()
        {
            if (_cancel) throw new OperationCanceledException("Stopped by the player.");
            if (_stop) throw new OperationCanceledException("Stopped after another file failed.");
        }

        // ---------------- glowny przebieg ----------------
        public void Run()
        {
            try
            {
                Directory.CreateDirectory(_tmpDir);
                try { File.SetAttributes(_tmpDir, FileAttributes.Hidden | FileAttributes.Directory); } catch { }

                OnStatus("Contacting the update server...");
                OnFileProgress(0, "");
                OnTotalProgress(0, "");
                OnSpeed("");

                var manifest = FetchManifest();
                var entries = ReadEntries(manifest);
                _manifestCount = entries.Count;
                string baseUrl = ResolveBaseUrl(manifest);
                bool deleteExtra = Json.Bool(manifest, "delete_extra", false);
                var managedDirs = ReadManagedDirs(manifest);
                OnClients(ReadClients(manifest));

                OnLog(string.Format("Manifest: {0} files, version {1}",
                    entries.Count, Json.Num(manifest, "version", 0)));

                // --- 1. co trzeba pobrac ---
                OnStatus("Checking local files...");
                var todo = new List<Entry>();
                long todoBytes = 0;
                for (int i = 0; i < entries.Count; i++)
                {
                    ThrowIfCancelled();
                    Entry e = entries[i];
                    OnTotalProgress((double)i / Math.Max(1, entries.Count), "checking " + e.Path);
                    if (NeedsDownload(e))
                    {
                        todo.Add(e);
                        todoBytes += e.TransferSize;
                    }
                    // Co kilkanascie plikow - inaczej sam raport kosztuje wiecej niz sprawdzanie.
                    if ((i & 15) == 0 || i == entries.Count - 1)
                        OnStats(new Stats
                        {
                            Phase = 0,
                            FilesOnServer = entries.Count,
                            FilesQueued = todo.Count,
                            FilesDone = i + 1,
                            SecondsLeft = Double.NaN
                        });
                }
                _cache.Save();

                if (todo.Count == 0)
                {
                    OnStats(new Stats
                    {
                        Phase = 2,
                        FilesOnServer = entries.Count,
                        FilesDone = entries.Count,
                        SecondsLeft = Double.NaN
                    });
                    OnTotalProgress(1, "done");
                    OnFileProgress(0, "");
                    if (deleteExtra) RemoveExtraFiles(entries, managedDirs);
                    OnStatus("The client is up to date.");
                    OnFinished(true, "The client is up to date.");
                    return;
                }

                // --- 2. pobieranie (kilka plikow naraz) ---
                DownloadAll(baseUrl, todo, todoBytes);

                // --- 3. sprzatanie ---
                if (deleteExtra) RemoveExtraFiles(entries, managedDirs);
                CleanTmp();
                _cache.Save();

                OnFileProgress(0, "");
                OnTotalProgress(1, "done");
                OnSpeed("");
                OnStats(new Stats
                {
                    Phase = 2,
                    FilesOnServer = entries.Count,
                    FilesQueued = todo.Count,
                    FilesDone = todo.Count,
                    BytesDone = todoBytes,
                    BytesTotal = todoBytes,
                    SecondsLeft = Double.NaN
                });

                if (SelfUpdatePending)
                {
                    OnStatus("Launcher updated - restarting...");
                    OnFinished(true, "SELFUPDATE");
                    return;
                }

                OnStatus(string.Format("Updated {0} files.", todo.Count));
                OnFinished(true, string.Format("Updated {0} files.", todo.Count));
            }
            catch (OperationCanceledException)
            {
                _cache.Save();
                OnSpeed("");
                OnStatus("Stopped.");
                OnFinished(false, "Stopped by the player.");
            }
            catch (Exception ex)
            {
                _cache.Save();
                OnSpeed("");
                OnStatus("Update error.");
                OnLog("ERROR: " + ex.Message);
                OnFinished(false, ex.Message);
            }
        }

        // ---------------- manifest ----------------
        /// Podpis lezy obok manifestu: <adres manifestu>.sig (base64).
        static string SignatureUrl(string manifestUrl)
        {
            int q = manifestUrl.IndexOf('?');
            return q < 0 ? manifestUrl + ".sig" : manifestUrl.Substring(0, q) + ".sig" + manifestUrl.Substring(q);
        }

        /// Pobiera manifest razem z podpisem i oddaje jego tresc tylko wtedy, gdy podpis
        /// pasuje do wkompilowanego klucza wydawcy. Publikacja podmienia oba pliki jeden po
        /// drugim, wiec trafienie miedzy nie konczy sie zwyklym ponowieniem proby.
        string DownloadSignedManifest(string url)
        {
            byte[] raw = Http.GetBytes(url);
            byte[] signature;
            try
            {
                signature = Convert.FromBase64String(Encoding.ASCII.GetString(Http.GetBytes(SignatureUrl(url))).Trim());
            }
            catch (FormatException)
            {
                throw new Exception("The update list has no valid signature.");
            }
            catch (WebException)
            {
                throw new Exception("The update list has no signature.");
            }

            if (!UpdateKeys.Verify(raw, signature))
                throw new Exception("The update list is not signed by the game's publisher.");

            return Encoding.UTF8.GetString(raw);
        }

        /// Podpisany, ale starszy manifest to proba cofniecia gracza do dawnej wersji
        /// (np. z naprawiona juz luka). Numer wersji to czas publikacji, wiec tylko rosnie.
        void CheckNotOlderThanSeen(Dictionary<string, object> manifest)
        {
            long version = Json.Num(manifest, "version", 0);
            string path = Path.Combine(_root, ".launcher-version");
            long seen = 0;
            try
            {
                if (File.Exists(path))
                    long.TryParse(File.ReadAllText(path).Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out seen);
            }
            catch { }

            if (version < seen)
                throw new Exception("The server offered an older update than the one already installed.\n" +
                                    "Nothing was downloaded. Please try again later.");

            if (version > seen)
            {
                try { File.WriteAllText(path, version.ToString(CultureInfo.InvariantCulture)); } catch { }
            }
        }

        Dictionary<string, object> FetchManifest()
        {
            string url = _cfg.ManifestUrl;
            // cache-buster, zeby proxy/przegladarkowe cache nie podaly starego manifestu
            url += (url.IndexOf('?') >= 0 ? "&" : "?") + "t=" + DateTime.UtcNow.Ticks.ToString(CultureInfo.InvariantCulture);

            string text = null;
            Exception last = null;
            for (int attempt = 1; attempt <= MaxRetries; attempt++)
            {
                ThrowIfCancelled();
                try { text = DownloadSignedManifest(url); break; }
                catch (Exception ex)
                {
                    last = ex;
                    OnLog(string.Format("Could not download the manifest (attempt {0}/{1}): {2}",
                        attempt, MaxRetries, ex.Message));
                    Thread.Sleep(700 * attempt);
                }
            }
            if (text == null)
                throw new Exception("Could not download the file list from the server.\n" +
                                    (last != null ? last.Message : "") +
                                    "\nAddress: " + _cfg.ManifestUrl);

            Dictionary<string, object> obj;
            try { obj = Json.Parse(text) as Dictionary<string, object>; }
            catch (FormatException)
            {
                // ZnoteX na nieznany adres odpowiada strona HTML (200), nie 404
                throw new Exception("The server replied with something that is not a manifest (HTML instead of JSON?).\n" +
                                    "Check the address: " + _cfg.ManifestUrl);
            }
            if (obj == null) throw new Exception("The manifest has a wrong format (a JSON object was expected).");
            string err = Json.Str(obj, "error", null);
            if (!string.IsNullOrEmpty(err)) throw new Exception("The server reported an error: " + err);
            CheckNotOlderThanSeen(obj);
            return obj;
        }

        List<Entry> ReadEntries(Dictionary<string, object> manifest)
        {
            object filesObj;
            if (!manifest.TryGetValue("files", out filesObj) || !(filesObj is List<object>))
                throw new Exception("The manifest has no file list.");

            var list = new List<Entry>();
            foreach (object o in (List<object>)filesObj)
            {
                var d = o as Dictionary<string, object>;
                if (d == null) continue;
                string p = Json.Str(d, "path", null);
                string sha = Json.Str(d, "sha256", null);
                if (string.IsNullOrEmpty(p) || string.IsNullOrEmpty(sha)) continue;
                p = p.Replace('\\', '/').TrimStart('/');
                if (!SafeRelPath(p))
                {
                    OnLog("Skipped a suspicious path: " + p);
                    continue;
                }
                list.Add(new Entry
                {
                    Path = p,
                    Size = Json.Num(d, "size", 0),
                    Sha256 = sha.ToLowerInvariant(),
                    Gz = Json.Bool(d, "gz", false),
                    GzSize = Json.Num(d, "gzsize", 0)
                });
            }
            if (list.Count == 0) throw new Exception("The manifest is empty.");
            return list;
        }

        string ResolveBaseUrl(Dictionary<string, object> manifest)
        {
            string b = Json.Str(manifest, "base_url", null);
            Uri manifestUri = new Uri(_cfg.ManifestUrl);
            Uri baseUri = string.IsNullOrEmpty(b)
                ? new Uri(manifestUri, "files/")          // domyslnie <katalog manifestu>/files/
                : new Uri(manifestUri, b);
            string s = baseUri.ToString();
            if (!s.EndsWith("/")) s += "/";
            return s;
        }

        List<string> ReadManagedDirs(Dictionary<string, object> manifest)
        {
            var dirs = new List<string>();
            object o;
            if (manifest.TryGetValue("managed_dirs", out o) && o is List<object>)
                foreach (object x in (List<object>)o)
                {
                    string s = x as string;
                    if (!string.IsNullOrEmpty(s) && SafeRelPath(s)) dirs.Add(s.Replace('\\', '/').Trim('/'));
                }
            return dirs;
        }

        /// "clients": [{"name": "DirectX", "exe": "otclient_dx.exe"}, ...] - lista wariantow klienta.
        /// Pusta lista = manifest jej nie ma, UI zostaje przy tej z launcher.ini.
        List<ClientEntry> ReadClients(Dictionary<string, object> manifest)
        {
            var list = new List<ClientEntry>();
            object o;
            if (manifest.TryGetValue("clients", out o) && o is List<object>)
                foreach (object x in (List<object>)o)
                {
                    var d = x as Dictionary<string, object>;
                    if (d == null) continue;
                    string exe = Json.Str(d, "exe", null);
                    string name = Json.Str(d, "name", null);
                    if (string.IsNullOrEmpty(exe) || !SafeRelPath(exe) || exe.IndexOf('/') >= 0) continue;
                    list.Add(new ClientEntry { Name = string.IsNullOrEmpty(name) ? exe : name, Exe = exe });
                }
            return list;
        }

        // Sciezka z serwera nie moze uciec poza katalog klienta.
        static bool SafeRelPath(string p)
        {
            if (string.IsNullOrEmpty(p)) return false;
            p = p.Replace('\\', '/');
            if (p.IndexOf(':') >= 0) return false;                       // C:\ , \\?\ , itp.
            if (p.StartsWith("/") || p.StartsWith("\\")) return false;   // sciezka absolutna
            foreach (string seg in p.Split('/'))
                if (seg == ".." || seg == "." || seg.Trim().Length == 0
                    || seg != seg.TrimEnd(' ', '.')) return false;
            if (p.IndexOfAny(Path.GetInvalidPathChars()) >= 0) return false;
            return true;
        }

        string FullPath(string rel)
        {
            return Path.Combine(_root, rel.Replace('/', Path.DirectorySeparatorChar));
        }

        // ---------------- porownanie z lokalnym stanem ----------------
        bool NeedsDownload(Entry e)
        {
            bool isSelf = string.Equals(Path.GetFileName(e.Path), _launcherName, StringComparison.OrdinalIgnoreCase)
                          && e.Path.IndexOf('/') < 0;
            string dest = isSelf ? Application.ExecutablePath : FullPath(e.Path);

            var fi = new FileInfo(dest);
            if (!fi.Exists) return true;
            if (fi.Length != e.Size) return true;

            long mtime = fi.LastWriteTimeUtc.Ticks;
            string cached = _cache.Get(e.Path, fi.Length, mtime);
            if (cached == null)
            {
                cached = Hash.File(dest);
                _cache.Set(e.Path, fi.Length, mtime, cached);
            }
            return !string.Equals(cached, e.Sha256, StringComparison.OrdinalIgnoreCase);
        }

        // ---------------- pobieranie wielu plikow naraz ----------------
        // Kilka polaczen naraz: setki malych plikow z modules/ schodza wielokrotnie szybciej
        // niz jedno po drugim (kazdy plik to osobne zapytanie HTTP, a czas idzie na opoznienie,
        // nie na przepustowosc). Duze pliki ida pierwsze, male dopelniaja koncowke.
        void DownloadAll(string baseUrl, List<Entry> todo, long todoBytes)
        {
            int workers = Math.Max(1, Math.Min(8, _cfg.Parallel));
            workers = Math.Min(workers, todo.Count);
            OnLog(string.Format("To download: {0} files ({1}), {2} connections at once",
                todo.Count, Fmt.Size(todoBytes), workers));

            todo.Sort(delegate (Entry a, Entry b) { return b.TransferSize.CompareTo(a.TransferSize); });

            var queue = new Queue<Entry>(todo);
            var inflight = new Dictionary<Entry, long>();   // plik w trakcie -> ile juz pobrano
            long doneBytes = 0;
            int doneCount = 0;
            Exception failure = null;
            object sync = queue;

            var threads = new List<Thread>();
            for (int w = 0; w < workers; w++)
            {
                var t = new Thread(delegate ()
                {
                    while (true)
                    {
                        Entry e;
                        lock (sync)
                        {
                            if (_cancel || _stop || queue.Count == 0) return;
                            e = queue.Dequeue();
                            inflight[e] = 0;
                        }
                        try
                        {
                            DownloadOne(baseUrl, e, delegate (long got, long total, double sp)
                            {
                                lock (sync) inflight[e] = got;
                            });
                            lock (sync)
                            {
                                inflight.Remove(e);
                                doneBytes += e.TransferSize;
                                doneCount++;
                            }
                            OnLog("OK: " + e.Path);
                        }
                        catch (OperationCanceledException) { return; }
                        catch (Exception ex)
                        {
                            lock (sync) { if (failure == null) failure = ex; }
                            _stop = true;   // pozostale watki koncza przy najblizszym callbacku
                            return;
                        }
                    }
                });
                t.IsBackground = true;
                t.Name = "download-" + w;
                threads.Add(t);
                t.Start();
            }

            // Postep raportuje tylko ten watek - UI dostaje rowny strumien zdarzen
            // zamiast zalewu z kazdego polaczenia z osobna.
            var sw = Stopwatch.StartNew();
            long lastBytes = 0, lastMs = 0, lastSave = 0;
            double speed = 0;
            long totalAll = Math.Max(1, todoBytes);
            string lastStatus = null, lastSpeed = null;
            while (true)
            {
                bool alive = false;
                foreach (Thread t in threads) if (t.IsAlive) { alive = true; break; }

                long cur;
                int dc, active;
                Entry big = null;
                long bigGot = 0;
                lock (sync)
                {
                    cur = doneBytes;
                    dc = doneCount;
                    active = inflight.Count;
                    foreach (var kv in inflight)
                    {
                        cur += kv.Value;
                        if (big == null || kv.Key.TransferSize > big.TransferSize) { big = kv.Key; bigGot = kv.Value; }
                    }
                }

                long ms = sw.ElapsedMilliseconds;
                if (ms - lastMs >= 1000)
                {
                    speed = (cur - lastBytes) * 1000.0 / Math.Max(1, ms - lastMs);
                    lastBytes = cur;
                    lastMs = ms;
                }

                if (big != null)
                {
                    long bt = Math.Max(1, big.TransferSize);
                    OnFileProgress((double)bigGot / bt,
                        big.Path + "   " + Fmt.Size(bigGot) + " / " + Fmt.Size(big.TransferSize)
                        + (active > 1 ? string.Format("   (+{0} more)", active - 1) : ""));
                }
                OnTotalProgress((double)Math.Min(cur, todoBytes) / totalAll,
                    string.Format("{0} / {1}", Fmt.Size(cur), Fmt.Size(todoBytes)));
                OnStats(new Stats
                {
                    Phase = 1,
                    FilesOnServer = _manifestCount,
                    FilesQueued = todo.Count,
                    FilesDone = dc,
                    BytesDone = Math.Min(cur, todoBytes),
                    BytesTotal = todoBytes,
                    Speed = speed,
                    SecondsLeft = speed > 1 ? (todoBytes - cur) / speed : Double.NaN
                });
                string sp = Fmt.Speed(speed);
                if (sp != lastSpeed) { OnSpeed(sp); lastSpeed = sp; }
                string st = string.Format("Downloading: {0} of {1} files", dc, todo.Count);
                if (st != lastStatus) { OnStatus(st); lastStatus = st; }

                if (ms - lastSave >= 5000) { _cache.Save(); lastSave = ms; }
                if (!alive) break;
                Thread.Sleep(150);
            }

            OnSpeed("");
            if (_cancel) throw new OperationCanceledException("Stopped by the player.");
            if (failure != null) throw new Exception(failure.Message);
        }

        // ---------------- pobieranie jednego pliku ----------------
        delegate void ProgressCb(long got, long total, double speed);

        void DownloadOne(string baseUrl, Entry e, ProgressCb progress)
        {
            bool isSelf = string.Equals(Path.GetFileName(e.Path), _launcherName, StringComparison.OrdinalIgnoreCase)
                          && e.Path.IndexOf('/') < 0;

            string dest = isSelf ? Application.ExecutablePath + ".new" : FullPath(e.Path);
            // ?v=<suma> - inna suma to inny adres, wiec zadne proxy po drodze nie odda starej wersji
            string url = baseUrl + Http.EncodePath(e.Path) + (e.Gz ? ".gz" : "")
                       + "?v=" + e.Sha256.Substring(0, Math.Min(12, e.Sha256.Length));
            string part = Path.Combine(_tmpDir, Hash.Text(e.Path) + ".part");

            Exception last = null;
            for (int attempt = 1; attempt <= MaxRetries; attempt++)
            {
                ThrowIfCancelled();
                try
                {
                    Http.Download(url, part, e.TransferSize, delegate (long got, long total, double speed)
                    {
                        ThrowIfCancelled();
                        progress(got, total > 0 ? total : e.TransferSize, speed);
                    });

                    string sha = e.Gz ? Unpack.GunzipAndHash(part, part + ".out") : Hash.File(part);
                    string ready = e.Gz ? part + ".out" : part;

                    if (!string.Equals(sha, e.Sha256, StringComparison.OrdinalIgnoreCase))
                        throw new IOException("Wrong checksum for " + e.Path);

                    string dir = Path.GetDirectoryName(dest);
                    if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                    Replace(ready, dest);

                    if (e.Gz) SafeDelete(part);

                    if (isSelf)
                    {
                        SelfUpdatePending = true;
                        SelfUpdateNewFile = dest;
                    }
                    else
                    {
                        var fi = new FileInfo(dest);
                        _cache.Set(e.Path, fi.Length, fi.LastWriteTimeUtc.Ticks, e.Sha256);
                    }
                    return;
                }
                catch (OperationCanceledException) { throw; }
                catch (Exception ex)
                {
                    last = ex;
                    OnLog(string.Format("{0} - proba {1}/{2} nieudana: {3}", e.Path, attempt, MaxRetries, ex.Message));
                    SafeDelete(part);          // przy blednej sumie zaczynamy od zera
                    SafeDelete(part + ".out");
                    if (attempt < MaxRetries) Thread.Sleep(800 * attempt);
                }
            }
            throw new Exception("Could not download the file: " + e.Path + "\n" + (last != null ? last.Message : ""));
        }

        static void Replace(string src, string dest)
        {
            for (int i = 0; i < 12; i++)   // plik moze byc chwilowo zablokowany (antywirus)
            {
                try
                {
                    if (File.Exists(dest))
                    {
                        try { File.SetAttributes(dest, FileAttributes.Normal); } catch { }
                        File.Delete(dest);
                    }
                    File.Move(src, dest);
                    return;
                }
                catch (IOException) { Thread.Sleep(250); }
                catch (UnauthorizedAccessException) { Thread.Sleep(250); }
            }
            // ostatnia proba - niech wyjatek poleci wyzej
            if (File.Exists(dest)) File.Delete(dest);
            File.Move(src, dest);
        }

        static void SafeDelete(string p)
        {
            try { if (File.Exists(p)) File.Delete(p); } catch { }
        }

        // ---------------- usuwanie plikow spoza manifestu ----------------
        void RemoveExtraFiles(List<Entry> entries, List<string> managedDirs)
        {
            if (managedDirs == null || managedDirs.Count == 0) return;

            var keep = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (Entry e in entries) keep.Add(e.Path);

            foreach (string rel in managedDirs)
            {
                string dir = FullPath(rel);
                if (!Directory.Exists(dir)) continue;
                string[] files;
                try { files = Directory.GetFiles(dir, "*", SearchOption.AllDirectories); }
                catch { continue; }

                foreach (string f in files)
                {
                    string r = f.Substring(_root.Length).TrimStart(Path.DirectorySeparatorChar, '/').Replace('\\', '/');
                    if (keep.Contains(r)) continue;
                    try
                    {
                        File.SetAttributes(f, FileAttributes.Normal);
                        File.Delete(f);
                        _cache.Remove(r);
                        OnLog("Removed a file that is not on the server: " + r);
                    }
                    catch { }
                }

                RemoveEmptyDirs(dir, false);
            }
        }

        /// Kasuje puste podkatalogi (sam katalog nadrzedny zostaje).
        static void RemoveEmptyDirs(string dir, bool removeSelf)
        {
            try
            {
                foreach (string sub in Directory.GetDirectories(dir)) RemoveEmptyDirs(sub, true);
                if (removeSelf && Directory.GetFileSystemEntries(dir).Length == 0) Directory.Delete(dir);
            }
            catch { }
        }

        void CleanTmp()
        {
            try
            {
                foreach (string f in Directory.GetFiles(_tmpDir)) SafeDelete(f);
            }
            catch { }
        }
    }

    // ==================================================================
    // Aktualnosci i linki z serwera (news.php obok manifestu)
    // ==================================================================
    class NewsItem
    {
        public long Id;
        public string Title = "";
        public string Text = "";
        public string Author = "";
        public DateTime Date;
    }

    class NewsFeed
    {
        public string Title = "";
        public string Website = "";
        public string Register = "";
        public string Discord = "";
        public List<NewsItem> Items = new List<NewsItem>();

        static readonly DateTime Epoch = new DateTime(1970, 1, 1, 0, 0, 0, DateTimeKind.Utc);

        public static NewsFeed Fetch(string url)
        {
            url += (url.IndexOf('?') >= 0 ? "&" : "?") + "t=" + DateTime.UtcNow.Ticks.ToString(CultureInfo.InvariantCulture);
            string text = Http.GetString(url);
            Dictionary<string, object> obj;
            try { obj = Json.Parse(text) as Dictionary<string, object>; }
            catch (FormatException) { throw new Exception("The news.php answer is not JSON (wrong address?)."); }
            if (obj == null) throw new Exception("Zly format odpowiedzi serwera.");
            string err = Json.Str(obj, "error", null);
            if (!string.IsNullOrEmpty(err)) throw new Exception(err);

            var f = new NewsFeed
            {
                Title = Json.Str(obj, "title", ""),
                Website = Json.Str(obj, "website", ""),
                Register = Json.Str(obj, "register", ""),
                Discord = Json.Str(obj, "discord", "")
            };

            object arr;
            if (obj.TryGetValue("news", out arr) && arr is List<object>)
                foreach (object o in (List<object>)arr)
                {
                    var d = o as Dictionary<string, object>;
                    if (d == null) continue;
                    f.Items.Add(new NewsItem
                    {
                        Id = Json.Num(d, "id", 0),
                        Title = Json.Str(d, "title", ""),
                        Text = Json.Str(d, "text", ""),
                        Author = Json.Str(d, "author", ""),
                        Date = Epoch.AddSeconds(Json.Num(d, "date", 0)).ToLocalTime()
                    });
                }
            return f;
        }
    }

    // ==================================================================
    // HTTP
    // ==================================================================
    static class Http
    {
        static Http()
        {
            ServicePointManager.DefaultConnectionLimit = 16;   // kilka pobran naraz + manifest + news
            ServicePointManager.Expect100Continue = false;
            try
            {
                // TLS 1.2 (i 1.1/1.0 jako zapas) - potrzebne, gdy manifest stoi za https
                ServicePointManager.SecurityProtocol =
                    (SecurityProtocolType)3072 | (SecurityProtocolType)768 | SecurityProtocolType.Tls;
            }
            catch { }
        }

        static HttpWebRequest NewRequest(string url)
        {
            var req = (HttpWebRequest)WebRequest.Create(url);
            req.UserAgent = "OTCv8Launcher/1.1";
            req.Proxy = null;                    // bez autodetekcji proxy - duzo szybszy start
            req.Timeout = 20000;
            req.ReadWriteTimeout = 60000;
            req.KeepAlive = true;
            req.AllowAutoRedirect = true;
            req.CachePolicy = new System.Net.Cache.RequestCachePolicy(
                System.Net.Cache.RequestCacheLevel.NoCacheNoStore);
            return req;
        }

        /// Cala odpowiedz w pamieci - dla manifestu i jego podpisu. Limit chroni przed
        /// odpowiedzia, ktora nigdy sie nie konczy.
        public static byte[] GetBytes(string url)
        {
            const int MaxBytes = 32 * 1024 * 1024;
            var req = NewRequest(url);
            using (var resp = (HttpWebResponse)req.GetResponse())
            using (var stream = resp.GetResponseStream())
            using (var ms = new MemoryStream())
            {
                var buffer = new byte[65536];
                int n;
                while ((n = stream.Read(buffer, 0, buffer.Length)) > 0)
                {
                    if (ms.Length + n > MaxBytes) throw new Exception("The server reply is too large.");
                    ms.Write(buffer, 0, n);
                }
                return ms.ToArray();
            }
        }

        public static string GetString(string url)
        {
            var req = NewRequest(url);
            using (var resp = (HttpWebResponse)req.GetResponse())
            using (var sr = new StreamReader(resp.GetResponseStream(), Encoding.UTF8))
                return sr.ReadToEnd();
        }

        public delegate void ProgressCb(long got, long total, double speed);

        /// Pobiera url do pliku part; jesli part juz istnieje - wznawia (HTTP Range).
        public static void Download(string url, string part, long expectedSize, ProgressCb progress)
        {
            long offset = 0;
            if (File.Exists(part))
            {
                var fi = new FileInfo(part);
                if (expectedSize > 0 && fi.Length >= expectedSize) File.Delete(part);  // smiec z poprzedniej proby
                else offset = fi.Length;
            }

            var req = NewRequest(url);
            if (offset > 0) req.AddRange(offset);

            using (var resp = (HttpWebResponse)req.GetResponse())
            {
                bool partial = resp.StatusCode == HttpStatusCode.PartialContent;
                if (offset > 0 && !partial) offset = 0;   // serwer nie wspiera Range - od poczatku

                long total = resp.ContentLength > 0 ? resp.ContentLength + (partial ? offset : 0) : expectedSize;

                using (Stream net = resp.GetResponseStream())
                using (var fs = new FileStream(part, offset > 0 ? FileMode.Append : FileMode.Create,
                                               FileAccess.Write, FileShare.None, 1 << 16))
                {
                    byte[] buf = new byte[1 << 16];
                    long got = offset;
                    var sw = Stopwatch.StartNew();
                    long lastBytes = 0;
                    long lastTick = 0;
                    double speed = 0;
                    int n;
                    while ((n = net.Read(buf, 0, buf.Length)) > 0)
                    {
                        fs.Write(buf, 0, n);
                        got += n;
                        long ms = sw.ElapsedMilliseconds;
                        if (ms - lastTick >= 200)
                        {
                            speed = (got - offset - lastBytes) * 1000.0 / Math.Max(1, ms - lastTick);
                            lastBytes = got - offset;
                            lastTick = ms;
                            progress(got, total, speed);
                        }
                    }
                    progress(got, total > 0 ? total : got, speed);

                    if (total > 0 && got != total)
                        throw new IOException(string.Format("Incomplete file ({0} of {1} bytes)", got, total));
                }
            }
        }

        /// Koduje sciezke do URL zachowujac '/'
        public static string EncodePath(string relPath)
        {
            var sb = new StringBuilder();
            foreach (string seg in relPath.Split('/'))
            {
                if (sb.Length > 0) sb.Append('/');
                sb.Append(Uri.EscapeDataString(seg));
            }
            return sb.ToString();
        }
    }

    // ==================================================================
    // SHA-256 i gzip
    // ==================================================================
    static class Hash
    {
        static SHA256 Create()
        {
            try { return new SHA256CryptoServiceProvider(); }   // sprzetowe SHA, duzo szybsze
            catch { return SHA256.Create(); }
        }

        public static string File(string path)
        {
            using (var sha = Create())
            using (var fs = new FileStream(path, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 20))
            {
                byte[] buf = new byte[1 << 20];
                int n;
                while ((n = fs.Read(buf, 0, buf.Length)) > 0) sha.TransformBlock(buf, 0, n, null, 0);
                sha.TransformFinalBlock(new byte[0], 0, 0);
                return Hex(sha.Hash);
            }
        }

        public static string Text(string s)
        {
            using (var sha = Create())
                return Hex(sha.ComputeHash(Encoding.UTF8.GetBytes(s)));
        }

        public static string Hex(byte[] b)
        {
            var sb = new StringBuilder(b.Length * 2);
            foreach (byte x in b) sb.Append(x.ToString("x2", CultureInfo.InvariantCulture));
            return sb.ToString();
        }
    }

    static class Unpack
    {
        /// Rozpakowuje gz do dst i zwraca SHA-256 rozpakowanej zawartosci.
        public static string GunzipAndHash(string gzPath, string dst)
        {
            using (var sha = new SHA256CryptoServiceProvider())
            using (var src = new FileStream(gzPath, FileMode.Open, FileAccess.Read, FileShare.Read, 1 << 16))
            using (var gz = new GZipStream(src, CompressionMode.Decompress))
            using (var outFs = new FileStream(dst, FileMode.Create, FileAccess.Write, FileShare.None, 1 << 20))
            {
                byte[] buf = new byte[1 << 20];
                int n;
                while ((n = gz.Read(buf, 0, buf.Length)) > 0)
                {
                    outFs.Write(buf, 0, n);
                    sha.TransformBlock(buf, 0, n, null, 0);
                }
                sha.TransformFinalBlock(new byte[0], 0, 0);
                return Hash.Hex(sha.Hash);
            }
        }
    }

    static class Fmt
    {
        public static string Size(long b)
        {
            if (b < 1024) return b + " B";
            if (b < 1024L * 1024) return (b / 1024.0).ToString("0.0", CultureInfo.InvariantCulture) + " KB";
            if (b < 1024L * 1024 * 1024) return (b / 1048576.0).ToString("0.0", CultureInfo.InvariantCulture) + " MB";
            return (b / 1073741824.0).ToString("0.00", CultureInfo.InvariantCulture) + " GB";
        }

        public static string Speed(double bytesPerSec)
        {
            if (bytesPerSec <= 0) return "";
            return Size((long)bytesPerSec) + "/s";
        }

        /// Czas do konca pobierania; "-" gdy jeszcze nie wiadomo.
        public static string Duration(double seconds)
        {
            if (Double.IsNaN(seconds) || Double.IsInfinity(seconds) || seconds <= 0) return "-";
            if (seconds > 24 * 3600) return "-";
            int total = (int)Math.Round(seconds);
            if (total < 60) return total.ToString(CultureInfo.InvariantCulture) + " s";
            int hours = total / 3600, minutes = (total % 3600) / 60, rest = total % 60;
            if (hours > 0)
                return hours.ToString(CultureInfo.InvariantCulture) + " h " +
                       minutes.ToString(CultureInfo.InvariantCulture) + " min";
            return minutes.ToString(CultureInfo.InvariantCulture) + " min " +
                   rest.ToString(CultureInfo.InvariantCulture) + " s";
        }
    }

    // ==================================================================
    // Pasek postepu
    // ==================================================================
    class Bar : Control
    {
        double _value;
        string _caption = "";

        public Color From = Color.FromArgb(214, 150, 44);
        public Color To = FlashTheme.GoldColor;

        public Bar()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.Opaque, true);
            Height = 12;
        }

        public double Value
        {
            get { return _value; }
            set { _value = Math.Max(0, Math.Min(1, value)); Invalidate(); }
        }

        public string Caption
        {
            get { return _caption; }
            set { _caption = value == null ? "" : value; Invalidate(); }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            FlashTheme.ControlBackground(g, this);
            float scale = FlashTheme.Scale(g);
            FlashTheme.Progress(g, ClientRectangle, _value, scale, From, To);
            if (_caption.Length > 0 && Height >= FlashTheme.Px(16, scale))
                FlashTheme.Center(g, _caption, Font, ClientRectangle, FlashTheme.TextColor);
        }
    }

    // Duza liczba procent przy pasku - czyta stan prosto z paska,
    // wiec nie ma dwoch zrodel tej samej wartosci.
    class PercentView : Control
    {
        public Bar Source;
        public Font BigFont, SignFont, CapsFont;
        public string Caption = "COMPLETED";

        public PercentView()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.Opaque, true);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            FlashTheme.ControlBackground(g, this);
            float scale = FlashTheme.Scale(g);
            double value = Source == null ? 0 : Source.Value;
            string number = ((int)Math.Floor(value * 100 + 0.0001)).ToString(CultureInfo.InvariantCulture);
            Font big = BigFont != null ? BigFont : Font;
            Font sign = SignFont != null ? SignFont : Font;
            Font caps = CapsFont != null ? CapsFont : Font;

            TextFormatFlags flags = TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix;
            Size numberSize = TextRenderer.MeasureText(g, number, big, new Size(int.MaxValue, int.MaxValue), flags);
            Size signSize = TextRenderer.MeasureText(g, "%", sign, new Size(int.MaxValue, int.MaxValue), flags);
            int spacing = FlashTheme.Px(1.4f, scale);
            int capsWidth = FlashTheme.SpacedWidth(g, Caption, caps, spacing);
            int capsHeight = TextRenderer.MeasureText(g, Caption, caps, new Size(int.MaxValue, int.MaxValue),
                                                      flags).Height;
            int rowWidth = numberSize.Width + signSize.Width + FlashTheme.Px(2, scale);
            int gap = FlashTheme.Px(1, scale);
            // Liczba i podpis to jeden blok - inaczej podpis wychodzi poza dolna krawedz.
            int top = Math.Max(0, (Height - numberSize.Height - capsHeight - gap) / 2);

            int x = Width - rowWidth;
            TextRenderer.DrawText(g, number, big, new Point(x, top), FlashTheme.GoldColor, flags);
            TextRenderer.DrawText(g, "%", sign, new Point(x + numberSize.Width + FlashTheme.Px(2, scale),
                top + numberSize.Height - signSize.Height - FlashTheme.Px(3, scale)), FlashTheme.GoldDeepColor, flags);
            FlashTheme.Spaced(g, Caption, caps, Math.Max(0, Width - capsWidth),
                new Rectangle(0, top + numberSize.Height + gap, Width, capsHeight),
                Color.FromArgb(150, 168, 166), spacing);
        }
    }

    // Trzy kroki aktualizacji: sprawdzanie -> pobieranie -> gotowe.
    class StepStrip : Control
    {
        public string[] Steps = new string[] { "Verify", "Download", "Ready" };
        public Glyph[] Icons = new Glyph[] { Glyph.Refresh, Glyph.Download, Glyph.Play };
        public int Current;
        public bool Failed;

        public StepStrip()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.Opaque, true);
        }

        public void SetCurrent(int index, bool failed)
        {
            Current = index;
            Failed = failed;
            Invalidate();
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            FlashTheme.ControlBackground(g, this);
            float scale = FlashTheme.Scale(g);
            int count = Steps.Length;
            if (count < 2) return;

            int dot = FlashTheme.Px(26, scale);
            int labelH = FlashTheme.Px(16, scale);
            int margin = dot / 2 + FlashTheme.Px(4, scale);
            int span = Math.Max(1, Width - margin * 2);
            int top = 0;

            for (int i = 0; i < count - 1; i++)
            {
                int a = margin + span * i / (count - 1);
                int b = margin + span * (i + 1) / (count - 1);
                Color line = i < Current ? FlashTheme.GoldDeepColor : Color.FromArgb(44, 60, 64);
                using (SolidBrush brush = new SolidBrush(line))
                    g.FillRectangle(brush, a + dot / 2 + FlashTheme.Px(6, scale), top + dot / 2,
                        Math.Max(1, b - a - dot - FlashTheme.Px(12, scale)), Math.Max(1, FlashTheme.Px(2, scale)));
            }

            for (int i = 0; i < count; i++)
            {
                int cx = margin + span * i / (count - 1);
                Rectangle box = new Rectangle(cx - dot / 2, top, dot, dot);
                bool done = i < Current;
                bool active = i == Current;
                Color accent = Failed && active ? FlashTheme.RedColor : FlashTheme.GoldColor;

                if (done)
                {
                    FlashTheme.Fill(g, box, dot, Color.FromArgb(46, 38, 18));
                    FlashTheme.Outline(g, box, dot, FlashTheme.GoldDeepColor, 1f);
                    FlashTheme.Icon(g, Glyph.Check, Rectangle.Inflate(box, -FlashTheme.Px(7, scale),
                        -FlashTheme.Px(7, scale)), FlashTheme.GoldColor, scale);
                }
                else if (active)
                {
                    FlashTheme.Fill(g, box, dot, accent);
                    FlashTheme.Icon(g, Failed ? Glyph.Warning : Icons[i], Rectangle.Inflate(box,
                        -FlashTheme.Px(6, scale), -FlashTheme.Px(6, scale)), Color.FromArgb(24, 20, 8), scale);
                }
                else
                {
                    FlashTheme.Fill(g, box, dot, Color.FromArgb(18, 26, 29));
                    FlashTheme.Outline(g, box, dot, FlashTheme.BorderColor, 1f);
                    FlashTheme.Icon(g, Icons[i], Rectangle.Inflate(box, -FlashTheme.Px(7, scale),
                        -FlashTheme.Px(7, scale)), FlashTheme.FaintColor, scale);
                }

                Color text = active ? (Failed ? FlashTheme.RedColor : FlashTheme.TextColor)
                                    : done ? FlashTheme.MutedColor : FlashTheme.FaintColor;
                int labelW = Math.Max(1, Math.Min(Width, span / (count - 1)));
                int labelX = Math.Max(0, Math.Min(Width - labelW, cx - labelW / 2));
                Rectangle label = new Rectangle(labelX, box.Bottom + FlashTheme.Px(4, scale), labelW, labelH);
                FlashTheme.Center(g, Steps[i], Font, label, text);
            }
        }
    }

    // Kafelek z jedna liczba (predkosc, czas, ilosc danych).
    class StatCard : FlashPanel
    {
        public Glyph Kind = Glyph.Dot;
        public string Caption = "";
        public Color Accent = FlashTheme.GoldColor;

        protected override void OnPaint(PaintEventArgs e)
        {
            base.OnPaint(e);
            Graphics g = e.Graphics;
            float scale = FlashTheme.Scale(g);
            int pad = FlashTheme.Px(14, scale);
            int chip = FlashTheme.Px(30, scale);
            Rectangle box = new Rectangle(pad, (Height - chip) / 2, chip, chip);
            FlashTheme.Fill(g, box, FlashTheme.Px(6, scale), Color.FromArgb(36, Accent));
            FlashTheme.Icon(g, Kind, Rectangle.Inflate(box, -FlashTheme.Px(7, scale), -FlashTheme.Px(7, scale)),
                            Accent, scale);
            Rectangle caption = new Rectangle(box.Right + FlashTheme.Px(11, scale), FlashTheme.Px(12, scale),
                Math.Max(1, Width - box.Right - FlashTheme.Px(20, scale)), FlashTheme.Px(14, scale));
            FlashTheme.Spaced(g, Caption.ToUpperInvariant(), Font, caption.X, caption,
                              FlashTheme.FaintColor, FlashTheme.Px(1.2f, scale));
        }
    }

    // Naglowek strony: ikona, tytul, podtytul i znaczek stanu po prawej.
    class PageHead : Control
    {
        public Glyph Kind = Glyph.Download;
        public string Title = "", Subtitle = "", Pill = "";
        public Color PillColor = FlashTheme.GoldColor;
        public Font TitleFont, SubtitleFont, PillFont;

        public PageHead()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer |
                     ControlStyles.UserPaint | ControlStyles.ResizeRedraw | ControlStyles.Opaque, true);
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            FlashTheme.ControlBackground(g, this);
            float scale = FlashTheme.Scale(g);
            int chip = FlashTheme.Px(40, scale);
            Rectangle box = new Rectangle(0, (Height - chip) / 2, chip, chip);
            FlashTheme.Fill(g, box, FlashTheme.Px(8, scale), Color.FromArgb(40, FlashTheme.GoldColor));
            FlashTheme.Outline(g, box, FlashTheme.Px(8, scale), Color.FromArgb(70, FlashTheme.GoldColor), 1f);
            FlashTheme.Icon(g, Kind, Rectangle.Inflate(box, -FlashTheme.Px(10, scale), -FlashTheme.Px(10, scale)),
                            FlashTheme.GoldColor, scale);

            int right = Width;
            if (!string.IsNullOrEmpty(Pill))
            {
                Font pillFont = PillFont != null ? PillFont : Font;
                int spacing = FlashTheme.Px(1.4f, scale);
                int textWidth = FlashTheme.SpacedWidth(g, Pill, pillFont, spacing);
                int pillH = FlashTheme.Px(22, scale);
                Rectangle pill = new Rectangle(Width - textWidth - FlashTheme.Px(22, scale),
                    (Height - pillH) / 2, textWidth + FlashTheme.Px(20, scale), pillH);
                FlashTheme.Fill(g, pill, pillH / 2, Color.FromArgb(38, PillColor));
                FlashTheme.Outline(g, pill, pillH / 2, Color.FromArgb(120, PillColor), 1f);
                FlashTheme.Spaced(g, Pill, pillFont, pill.X + FlashTheme.Px(10, scale), pill, PillColor, spacing);
                right = pill.Left - FlashTheme.Px(12, scale);
            }

            int textLeft = box.Right + FlashTheme.Px(13, scale);
            int width = Math.Max(1, right - textLeft);
            Font title = TitleFont != null ? TitleFont : Font;
            Font sub = SubtitleFont != null ? SubtitleFont : Font;
            int titleH = FlashTheme.Px(22, scale);
            int subH = FlashTheme.Px(16, scale);
            int top = (Height - titleH - subH) / 2;
            FlashTheme.Left(g, Title, title, new Rectangle(textLeft, top, width, titleH), FlashTheme.TextColor);
            FlashTheme.Left(g, Subtitle, sub, new Rectangle(textLeft, top + titleH, width, subH), FlashTheme.MutedColor);
        }
    }

    // ==================================================================
    // Okno glowne
    // ==================================================================
    class MainForm : FlashForm, IMessageFilter
    {
        readonly Config _cfg;
        readonly string _root;
        readonly string _ini;

        // Uklad w pikselach logicznych (100% DPI); S() przelicza na ekran gracza.
        const int WinW = 920, WinH = 600, TitleH = 38, SideW = 186, Pad = 18, BandH = 72;

        Font _fBody, _fSmall, _fTiny, _fCaps, _fSemi, _fTitle, _fBig, _fSign, _fMono, _fBrand;

        TitleBar _titleBar;
        FlashBand _side, _band;
        NavItem[] _nav;
        PageHead _head;
        ShellPanel _pageUpdate, _pageNews, _pageSettings;
        FlashPanel _cardProgress, _cardActivity;
        StatCard _cardSpeed, _cardEta, _cardData;
        PercentView _percent;
        StepStrip _steps;

        Label _status, _speed, _eta, _downloaded, _fileInfo, _pathLabel;
        Bar _fileBar, _totalBar;
        NewsList _newsList;
        TextView _newsText;
        ListBox _log;
        ComboBox _clientBox, _parallelBox;
        CheckBox _autoStart, _autoClose;
        Button _play;
        FlashButton _recheck, _openFolder, _linkSite, _linkRegister, _linkDiscord;

        Hero _hero;
        int _heroH;                    // wysokosc paska z grafika (0 = brak launcher-banner.png)
        string _cardTitle = "", _cardSub = "", _filesLine = "";
        int _logScroll;                // o ile wierszy gracz cofnal sie w logu
        string _pillText = "";
        Color _pillColor = FlashTheme.GoldColor;
        int _page;

        string _siteUrl;               // do otwierania wpisu (index.php?view=<id>)
        bool _clientsFromManifest;     // lista z manifestu ma pierwszenstwo przed ta z ini
        bool _fillingClients;
        bool _busy;
        bool _cancelled;               // gracz sam zatrzymal aktualizacje
        bool _launching;
        Process _launchProcess;
        System.Windows.Forms.Timer _launchTimer;

        Updater _updater;
        Thread _worker;

        public MainForm(Config cfg, string root, string ini)
        {
            _cfg = cfg;
            _root = root;
            _ini = ini;
            _siteUrl = cfg.Website;
            BuildUi();
            FillClients(ClientEntry.Parse(cfg.Clients), false);
            Application.AddMessageFilter(this);
            Shown += delegate { StartCheck(); StartNews(); };
            FormClosing += delegate { if (_updater != null) _updater.Cancel(); StopLaunchMonitor(); };
            FormClosed += delegate { Application.RemoveMessageFilter(this); };
        }

        // Skalowanie pod DPI ekranu (aplikacja jest per-monitor DPI aware,
        // wiec wspolrzedne w pikselach trzeba przeliczyc samemu).
        float _sc = 1f;

        int S(int v) { return (int)Math.Round(v * _sc); }

        void BuildUi()
        {
            using (Graphics g = CreateGraphics()) _sc = g.DpiX / 96f;

            Text = _cfg.Title + " Launcher";
            AutoScaleMode = AutoScaleMode.None;
            LoadBanner();
            ClientSize = new Size(S(WinW), S(WinH) + _heroH);
            StartPosition = FormStartPosition.CenterScreen;

            _fBody = new Font("Segoe UI", 9f);
            _fSmall = new Font("Segoe UI", 8.25f);
            _fTiny = new Font("Segoe UI", 7.5f);
            _fCaps = new Font("Segoe UI Semibold", 7.5f, FontStyle.Bold);
            _fSemi = new Font("Segoe UI Semibold", 9f, FontStyle.Bold);
            _fTitle = new Font("Segoe UI Semibold", 12f, FontStyle.Bold);
            _fBig = new Font("Segoe UI", 25f, FontStyle.Regular);
            _fSign = new Font("Segoe UI", 12f, FontStyle.Regular);
            _fMono = new Font("Consolas", 8.25f);
            _fBrand = new Font("Segoe UI Semibold", 10.5f, FontStyle.Bold);
            Font = _fBody;

            try
            {
                string ico = Path.Combine(_root, "launcher.ico");
                if (File.Exists(ico)) Icon = new Icon(ico);
                else Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath);
            }
            catch { }

            BuildTitleBar();
            BuildSidebar();
            BuildHead();
            BuildUpdatePage();
            BuildNewsPage();
            BuildSettingsPage();
            BuildBand();
            SetPhase(0, "Checking for updates", "");
            ShowPage(0);
        }

        // ---------------- pasek tytulu ----------------
        void BuildTitleBar()
        {
            _titleBar = new TitleBar
            {
                Bounds = new Rectangle(0, 0, ClientSize.Width, S(TitleH)),
                Caption = _cfg.Title.ToUpperInvariant(),
                Subtitle = "LAUNCHER",
                CaptionFont = _fBrand,
                SubtitleFont = _fCaps
            };
            Controls.Add(_titleBar);

            int w = S(46);
            var close = new WindowButton
            {
                Bounds = new Rectangle(_titleBar.Width - w, 0, w, S(TitleH)),
                Kind = Glyph.Close,
                HoverColor = Color.FromArgb(178, 54, 42)
            };
            close.Click += delegate { Close(); };
            _titleBar.Controls.Add(close);

            var minimize = new WindowButton
            {
                Bounds = new Rectangle(_titleBar.Width - w * 2, 0, w, S(TitleH)),
                Kind = Glyph.Minimize
            };
            minimize.Click += delegate { WindowState = FormWindowState.Minimized; };
            _titleBar.Controls.Add(minimize);
        }

        // ---------------- lewa kolumna ----------------
        void BuildSidebar()
        {
            _side = new FlashBand
            {
                Bounds = new Rectangle(0, S(TitleH), S(SideW), ClientSize.Height - S(TitleH)),
                Fill = FlashTheme.SidebarColor,
                BackColor = FlashTheme.SidebarColor,
                RightRule = true
            };
            _side.Paint += DrawBrand;
            Controls.Add(_side);

            string[] names = { "Update", "News", "Settings" };
            Glyph[] icons = { Glyph.Download, Glyph.News, Glyph.Sliders };
            _nav = new NavItem[names.Length];
            for (int i = 0; i < names.Length; i++)
            {
                int index = i;
                _nav[i] = new NavItem
                {
                    Text = names[i],
                    Kind = icons[i],
                    Font = _fBody,
                    Bounds = new Rectangle(0, S(130 + i * 48), S(SideW) - 1, S(42))
                };
                _nav[i].Click += delegate { ShowPage(index); };
                _side.Controls.Add(_nav[i]);
            }

            _side.Controls.Add(new FlashHeader
            {
                Text = "Links",
                Font = _fCaps,
                ForeColor = FlashTheme.FaintColor,
                BackColor = FlashTheme.SidebarColor,
                Bounds = new Rectangle(S(20), S(292), S(146), S(16))
            });

            _linkSite = MakeLink("Website", _cfg.Website, Glyph.Globe, 0);
            _linkRegister = MakeLink("Register", _cfg.Register, Glyph.User, 1);
            _linkDiscord = MakeLink("Discord", _cfg.Discord, Glyph.Chat, 2);
            LayoutLinks();
        }

        void DrawBrand(object sender, PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            float scale = FlashTheme.Scale(g);
            int side = S(52);
            Rectangle ring = new Rectangle((_side.Width - side) / 2, S(26), side, side);
            FlashTheme.Fill(g, ring, side, Color.FromArgb(26, 38, 41));
            FlashTheme.Outline(g, ring, side, Color.FromArgb(120, FlashTheme.GoldColor), FlashTheme.Px(1.4f, scale));
            string initial = string.IsNullOrEmpty(_cfg.Title) ? "U" : _cfg.Title.Substring(0, 1).ToUpperInvariant();
            using (Font mark = new Font("Georgia", 20f, FontStyle.Bold))
                FlashTheme.Center(g, initial, mark, ring, FlashTheme.GoldColor);

            string name = (_cfg.Title == null ? "" : _cfg.Title).ToUpperInvariant();
            int spacing = FlashTheme.Px(1.6f, scale);
            int width = FlashTheme.SpacedWidth(g, name, _fBrand, spacing);
            FlashTheme.Spaced(g, name, _fBrand, Math.Max(S(8), (_side.Width - width) / 2),
                new Rectangle(0, ring.Bottom + S(10), _side.Width, S(18)), FlashTheme.TextColor, spacing);

            int labelWidth = FlashTheme.SpacedWidth(g, "GAME LAUNCHER", _fTiny, spacing);
            FlashTheme.Spaced(g, "GAME LAUNCHER", _fTiny, Math.Max(S(8), (_side.Width - labelWidth) / 2),
                new Rectangle(0, ring.Bottom + S(28), _side.Width, S(14)), FlashTheme.FaintColor, spacing);

            FlashTheme.Hairline(g, S(20), S(272), _side.Width - S(40), Color.FromArgb(32, 46, 50));

            Rectangle footer = new Rectangle(0, _side.Height - S(46), _side.Width, S(16));
            FlashTheme.Center(g, "Launcher " + Config.Version, _fTiny, footer, FlashTheme.FaintColor);
            FlashTheme.Center(g, "\u00A9 " + DateTime.Now.Year.ToString(CultureInfo.InvariantCulture) + "  " + _cfg.Title,
                _fTiny, new Rectangle(0, _side.Height - S(28), _side.Width, S(16)), Color.FromArgb(70, 84, 86));
        }

        FlashButton MakeLink(string text, string url, Glyph kind, int index)
        {
            var b = new FlashButton
            {
                Text = text,
                Kind = kind,
                Look = ButtonLook.Ghost,
                AlignLeft = true,
                Font = _fBody,
                ForeColor = FlashTheme.MutedColor,
                BackColor = FlashTheme.SidebarColor,
                Bounds = new Rectangle(S(14), S(314 + index * 36), S(SideW - 28), S(32)),
                Tag = url == null ? "" : url
            };
            b.Click += delegate { OpenUrl(b.Tag as string); };
            _side.Controls.Add(b);
            return b;
        }

        /// Linki bez adresu sa ukryte, reszta zjezdza do gory.
        void LayoutLinks()
        {
            FlashButton[] order = { _linkSite, _linkRegister, _linkDiscord };
            int slot = 0;
            foreach (FlashButton b in order)
            {
                string url = b.Tag as string;
                bool show = !string.IsNullOrEmpty(url);
                b.Visible = show;
                if (!show) continue;
                b.Top = S(314 + slot * 36);
                slot++;
            }
        }

        // ---------------- naglowek strony ----------------
        void BuildHead()
        {
            _head = new PageHead
            {
                Bounds = new Rectangle(S(SideW + Pad), S(TitleH + 16), S(WinW - SideW - Pad * 2), S(54)),
                TitleFont = _fTitle,
                SubtitleFont = _fSmall,
                PillFont = _fCaps,
                Font = _fBody
            };
            Controls.Add(_head);
        }

        // Opcjonalna grafika launcher-banner.png obok exe - okno rosnie o jej pasek.
        void LoadBanner()
        {
            string path = Path.Combine(_root, "launcher-banner.png");
            if (!File.Exists(path)) return;
            try
            {
                _hero = new Hero { Picture = Image.FromFile(path) };
                _heroH = S(84);
            }
            catch { _hero = null; _heroH = 0; }
        }

        Rectangle PageBounds()
        {
            return new Rectangle(S(SideW + Pad), S(TitleH + 82), S(WinW - SideW - Pad * 2),
                                 ClientSize.Height - S(TitleH + 82) - S(BandH) - S(8));
        }

        // Karty aktualizacji zaczynaja sie pod paskiem z grafika.
        int CardTop(int y)
        {
            return _heroH + S(y);
        }

        // ---------------- strona: aktualizacja ----------------
        void BuildUpdatePage()
        {
            Rectangle page = PageBounds();
            _pageUpdate = new ShellPanel { Bounds = page };
            Controls.Add(_pageUpdate);

            int cw = page.Width;
            if (_hero != null)
            {
                _hero.Bounds = new Rectangle(0, 0, cw, _heroH - S(12));
                _pageUpdate.Controls.Add(_hero);
            }
            _cardProgress = new FlashPanel { Bounds = new Rectangle(0, CardTop(0), cw, S(164)) };
            _cardProgress.Paint += DrawProgressCard;
            _pageUpdate.Controls.Add(_cardProgress);

            _totalBar = new Bar { Bounds = new Rectangle(S(20), S(80), cw - S(40), S(12)) };
            _cardProgress.Controls.Add(_totalBar);

            _percent = new PercentView
            {
                Bounds = new Rectangle(cw - S(206), S(8), S(186), S(64)),
                Source = _totalBar,
                BigFont = _fBig,
                SignFont = _fSign,
                CapsFont = _fCaps,
                Caption = "COMPLETED"
            };
            _cardProgress.Controls.Add(_percent);

            _steps = new StepStrip
            {
                Bounds = new Rectangle(S(20), S(104), cw - S(40), S(44)),
                Font = _fSmall
            };
            _cardProgress.Controls.Add(_steps);

            int gap = S(12);
            int sw = (cw - gap * 2) / 3;
            _cardSpeed = MakeStat("Speed", Glyph.Bolt, new Rectangle(0, CardTop(176), sw, S(66)), FlashTheme.GoldColor);
            _cardEta = MakeStat("Time left", Glyph.Clock, new Rectangle(sw + gap, CardTop(176), sw, S(66)),
                                Color.FromArgb(120, 190, 220));
            _cardData = MakeStat("Downloaded", Glyph.Package,
                new Rectangle((sw + gap) * 2, CardTop(176), cw - (sw + gap) * 2, S(66)), FlashTheme.GreenColor);
            _speed = MakeStatValue(_cardSpeed, "-");
            _eta = MakeStatValue(_cardEta, "-");
            _downloaded = MakeStatValue(_cardData, "-");

            _cardActivity = new FlashPanel
            {
                Bounds = new Rectangle(0, CardTop(254), cw, page.Height - CardTop(254))
            };
            _cardActivity.Paint += DrawActivityCard;
            _pageUpdate.Controls.Add(_cardActivity);

            int aw = _cardActivity.Width;
            // Etykieta trzyma tekst, rysuje go karta - tak samo jak wpisy logu.
            _fileInfo = new Label
            {
                Text = "",
                Bounds = new Rectangle(S(16), S(34), aw - S(32), S(16)),
                Visible = false
            };
            _cardActivity.Controls.Add(_fileInfo);

            _fileBar = new Bar
            {
                Bounds = new Rectangle(S(16), S(54), aw - S(32), S(6)),
                From = Color.FromArgb(72, 108, 112),
                To = Color.FromArgb(126, 176, 168)
            };
            _cardActivity.Controls.Add(_fileBar);

            // Lista trzyma wpisy, ale sie nie pokazuje: rysuje je sama karta.
            // Natywny ListBox wystawilby w ciemnym panelu jasny suwak Windows.
            _log = new ListBox
            {
                Bounds = new Rectangle(S(12), S(68), aw - S(24), _cardActivity.Height - S(80)),
                Visible = false,
                DrawMode = DrawMode.OwnerDrawFixed,
                ItemHeight = S(17),
                IntegralHeight = false,
                Font = _fSmall
            };
            _cardActivity.Controls.Add(_log);
        }

        StatCard MakeStat(string caption, Glyph kind, Rectangle bounds, Color accent)
        {
            var card = new StatCard
            {
                Bounds = bounds,
                Caption = caption,
                Kind = kind,
                Accent = accent,
                Font = _fCaps
            };
            _pageUpdate.Controls.Add(card);
            return card;
        }

        Label MakeStatValue(StatCard card, string text)
        {
            var label = new Label
            {
                Text = text,
                Bounds = new Rectangle(S(55), S(30), card.Width - S(69), S(24)),
                Font = _fSemi,
                ForeColor = FlashTheme.TextColor,
                BackColor = FlashTheme.CardColor,
                AutoEllipsis = true
            };
            card.Controls.Add(label);
            return label;
        }

        void DrawProgressCard(object sender, PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            FlashTheme.Left(g, _cardTitle, _fTitle, new Rectangle(S(20), S(14), _cardProgress.Width - S(230), S(24)),
                            FlashTheme.TextColor);
            FlashTheme.Left(g, _cardSub, _fSmall, new Rectangle(S(20), S(40), _cardProgress.Width - S(230), S(18)),
                            FlashTheme.MutedColor);
        }

        void DrawActivityCard(object sender, PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            float scale = FlashTheme.Scale(g);
            FlashTheme.Spaced(g, "ACTIVITY", _fCaps, S(16), new Rectangle(0, S(10), _cardActivity.Width, S(16)),
                              FlashTheme.FaintColor, FlashTheme.Px(1.4f, scale));
            FlashTheme.Right(g, _filesLine, _fTiny,
                new Rectangle(S(16), S(10), _cardActivity.Width - S(32), S(16)), FlashTheme.FaintColor);
            FlashTheme.Hairline(g, S(16), S(30), _cardActivity.Width - S(32), Color.FromArgb(34, 48, 52));
            string file = _fileInfo.Text;
            FlashTheme.Left(g, file.Length > 0 ? file : "waiting for the update server...", _fSmall,
                new Rectangle(S(16), S(34), _cardActivity.Width - S(32), S(18)),
                file.Length > 0 ? FlashTheme.MutedColor : FlashTheme.FaintColor);
            DrawLogRows(g);
        }

        Rectangle LogArea()
        {
            int top = S(68);
            return new Rectangle(S(12), top, _cardActivity.Width - S(24),
                                 Math.Max(S(17), _cardActivity.Height - top - S(10)));
        }

        int LogRowCount()
        {
            return Math.Max(1, LogArea().Height / S(17));
        }

        void DrawLogRows(Graphics g)
        {
            Rectangle area = LogArea();
            int rowHeight = S(17);
            int rows = LogRowCount();
            int count = _log.Items.Count;
            int first = Math.Max(0, count - rows - _logScroll);
            for (int i = 0; i < rows && first + i < count; i++)
            {
                string text = _log.Items[first + i].ToString();
                string time = "", body = text;
                int split = text.IndexOf("  ", StringComparison.Ordinal);
                if (split > 0)
                {
                    time = text.Substring(0, split);
                    body = text.Substring(split + 2);
                }
                int y = area.Y + i * rowHeight;
                Rectangle stamp = new Rectangle(area.X + S(4), y, S(62), rowHeight);
                FlashTheme.Left(g, time, _fMono, stamp, Color.FromArgb(78, 94, 96));
                Rectangle row = new Rectangle(stamp.Right + S(6), y,
                    Math.Max(1, area.Right - stamp.Right - S(10)), rowHeight);
                Color color = body.StartsWith("ERROR", StringComparison.Ordinal) ? FlashTheme.RedColor
                            : body.StartsWith("OK: ", StringComparison.Ordinal) ? Color.FromArgb(118, 150, 132)
                            : FlashTheme.MutedColor;
                FlashTheme.Left(g, body, _fSmall, row, color);
            }
            if (_logScroll > 0)
                FlashTheme.Right(g, "scrolled back - wheel down to follow", _fTiny,
                    new Rectangle(area.X, area.Bottom - S(14), area.Width - S(6), S(14)),
                    Color.FromArgb(96, 112, 112));
        }

        // Kolko myszy obslugujemy sami: inaczej lista klientow (natywny ComboBox) lapie je,
        // gdy ma zaznaczenie, i zmienia klienta zamiast przewijac to, nad czym stoi kursor.
        public bool PreFilterMessage(ref Message m)
        {
            if (m.Msg != 0x020A || !ContainsFocus) return false;   // WM_MOUSEWHEEL
            int lines = (short)((m.WParam.ToInt64() >> 16) & 0xFFFF) / 120;
            if (lines == 0) return false;
            Point point = Control.MousePosition;
            if (!RectangleToScreen(ClientRectangle).Contains(point)) return false;

            Control target = FindTarget(this, point);
            ScrollView view = target as ScrollView;
            if (view != null)
            {
                view.ScrollBy(lines);
                return true;
            }
            if (_page == 0 && _cardActivity != null
                && _pageUpdate.RectangleToScreen(_cardActivity.Bounds).Contains(point))
            {
                int limit = Math.Max(0, _log.Items.Count - LogRowCount());
                _logScroll = Math.Max(0, Math.Min(limit, _logScroll + lines));
                _cardActivity.Invalidate();
                return true;
            }
            // Nad zwinieta lista rozwijana kolko ma nie robic nic.
            ComboBox combo = target as ComboBox;
            return combo != null && !combo.DroppedDown;
        }

        static Control FindTarget(Control parent, Point screenPoint)
        {
            foreach (Control child in parent.Controls)
            {
                if (!child.Visible) continue;
                if (!child.RectangleToScreen(child.ClientRectangle).Contains(screenPoint)) continue;
                Control deeper = FindTarget(child, screenPoint);
                return deeper != null ? deeper : child;
            }
            return null;
        }

        // ---------------- strona: aktualnosci ----------------
        void BuildNewsPage()
        {
            Rectangle page = PageBounds();
            _pageNews = new ShellPanel { Bounds = page, Visible = false };
            Controls.Add(_pageNews);

            int listW = S(290);
            var listCard = new FlashPanel
            {
                Bounds = new Rectangle(0, 0, listW, page.Height),
                Padding = new Padding(S(6))
            };
            _pageNews.Controls.Add(listCard);

            _newsList = new NewsList
            {
                Dock = DockStyle.Fill,
                BackColor = FlashTheme.CardColor,
                ForeColor = FlashTheme.TextColor,
                RowHeight = S(44),
                Font = _fBody
            };
            _newsList.DrawRow = DrawNewsRow;
            _newsList.SelectedIndexChanged += delegate { ShowSelectedNews(); };
            _newsList.DoubleClick += delegate { OpenSelectedNews(); };
            _newsList.Items.Add(string.IsNullOrEmpty(_cfg.NewsUrl) ? "News are turned off." : "Loading news...");
            listCard.Controls.Add(_newsList);

            var textCard = new FlashPanel
            {
                Bounds = new Rectangle(listW + S(12), 0, page.Width - listW - S(12), page.Height),
                Padding = new Padding(S(12))
            };
            _pageNews.Controls.Add(textCard);

            _newsText = new TextView
            {
                Dock = DockStyle.Fill,
                BackColor = FlashTheme.CardColor,
                ForeColor = FlashTheme.TextColor,
                Font = new Font("Segoe UI", 9.5f)
            };
            textCard.Controls.Add(_newsText);
        }

        // ---------------- strona: ustawienia ----------------
        void BuildSettingsPage()
        {
            Rectangle page = PageBounds();
            _pageSettings = new ShellPanel { Bounds = page, Visible = false };
            Controls.Add(_pageSettings);
            int cw = page.Width;

            var startup = new FlashPanel { Bounds = new Rectangle(0, 0, cw, S(112)) };
            startup.Paint += delegate (object s, PaintEventArgs e)
            {
                CardCaption(e.Graphics, startup, "Startup", "What happens after the client files are ready");
            };
            _pageSettings.Controls.Add(startup);

            _autoStart = MakeCheck("Start the game automatically", new Rectangle(S(20), S(50), S(300), S(22)),
                                   _cfg.AutoStart);
            _autoStart.CheckedChanged += delegate
            {
                _cfg.AutoStart = _autoStart.Checked;
                Config.Save(_ini, "autostart", _cfg.AutoStart ? "1" : "0", _cfg);
            };
            startup.Controls.Add(_autoStart);

            _autoClose = MakeCheck("Close the launcher after the game starts",
                                   new Rectangle(S(20), S(78), S(340), S(22)), _cfg.AutoClose);
            _autoClose.CheckedChanged += delegate
            {
                _cfg.AutoClose = _autoClose.Checked;
                Config.Save(_ini, "autoclose", _cfg.AutoClose ? "1" : "0", _cfg);
            };
            startup.Controls.Add(_autoClose);

            var install = new FlashPanel { Bounds = new Rectangle(0, S(124), cw, S(112)) };
            install.Paint += delegate (object s, PaintEventArgs e)
            {
                CardCaption(e.Graphics, install, "Game files", "Folder the launcher keeps up to date");
            };
            _pageSettings.Controls.Add(install);

            _pathLabel = new Label
            {
                Text = _root,
                Bounds = new Rectangle(S(20), S(56), cw - S(220), S(20)),
                Font = _fSmall,
                ForeColor = FlashTheme.MutedColor,
                BackColor = FlashTheme.CardColor,
                AutoEllipsis = true
            };
            install.Controls.Add(_pathLabel);

            _openFolder = new FlashButton
            {
                Text = "Open folder",
                Kind = Glyph.Folder,
                Look = ButtonLook.Outline,
                Font = _fBody,
                Bounds = new Rectangle(cw - S(180), S(54), S(160), S(36))
            };
            _openFolder.Click += delegate { OpenFolder(); };
            install.Controls.Add(_openFolder);

            var network = new FlashPanel { Bounds = new Rectangle(0, S(248), cw, S(112)) };
            network.Paint += delegate (object s, PaintEventArgs e)
            {
                CardCaption(e.Graphics, network, "Download", "More connections help with many small files");
                FlashTheme.Left(e.Graphics, _cfg.ManifestUrl, _fTiny,
                    new Rectangle(S(200), S(62), network.Width - S(220), S(20)), Color.FromArgb(84, 100, 102));
            };
            _pageSettings.Controls.Add(network);

            _parallelBox = new FlashComboBox
            {
                Bounds = new Rectangle(S(20), S(56), S(160), S(36)),
                Font = _fBody,
                ItemHeight = S(22)
            };
            for (int i = 1; i <= 8; i++)
                _parallelBox.Items.Add(i.ToString(CultureInfo.InvariantCulture) +
                    (i == 1 ? " connection" : " connections"));
            _parallelBox.SelectedIndex = Math.Max(0, Math.Min(7, _cfg.Parallel - 1));
            _parallelBox.SelectedIndexChanged += delegate
            {
                _cfg.Parallel = _parallelBox.SelectedIndex + 1;
                Config.Save(_ini, "parallel", _cfg.Parallel.ToString(CultureInfo.InvariantCulture), _cfg);
            };
            network.Controls.Add(_parallelBox);
        }

        void CardCaption(Graphics g, Control card, string title, string subtitle)
        {
            float scale = FlashTheme.Scale(g);
            FlashTheme.Spaced(g, title.ToUpperInvariant(), _fCaps, S(20),
                new Rectangle(0, S(14), card.Width, S(16)), FlashTheme.GoldColor, FlashTheme.Px(1.4f, scale));
            FlashTheme.Left(g, subtitle, _fTiny, new Rectangle(S(20), S(30), card.Width - S(40), S(16)),
                            FlashTheme.FaintColor);
        }

        CheckBox MakeCheck(string text, Rectangle bounds, bool value)
        {
            return new FlashCheckBox
            {
                Text = text,
                Bounds = bounds,
                Checked = value,
                Font = _fBody,
                ForeColor = FlashTheme.TextColor,
                BackColor = FlashTheme.CardColor
            };
        }

        // ---------------- pasek na dole ----------------
        void BuildBand()
        {
            _band = new FlashBand
            {
                Bounds = new Rectangle(S(SideW), ClientSize.Height - S(BandH),
                                       ClientSize.Width - S(SideW), S(BandH)),
                Fill = Color.FromArgb(12, 18, 20),
                BackColor = Color.FromArgb(12, 18, 20),
                TopRule = true
            };
            Controls.Add(_band);

            int top = (S(BandH) - S(40)) / 2;
            _clientBox = new FlashComboBox
            {
                Bounds = new Rectangle(S(Pad), top, S(150), S(40)),
                Font = _fBody,
                ItemHeight = S(22),
                BackColor = Color.FromArgb(12, 18, 20)
            };
            _clientBox.DrawItem += DrawComboItem;
            _clientBox.SelectedIndexChanged += delegate { ClientChanged(); };
            _band.Controls.Add(_clientBox);

            _recheck = new FlashButton
            {
                Text = "Check again",
                Kind = Glyph.Refresh,
                Look = ButtonLook.Outline,
                Font = _fBody,
                BackColor = Color.FromArgb(12, 18, 20),
                Bounds = new Rectangle(S(Pad + 162), top, S(152), S(40))
            };
            _recheck.Click += delegate { if (_busy) CancelCheck(); else StartCheck(); };
            _band.Controls.Add(_recheck);

            _play = new FlashButton
            {
                Text = "PLAY",
                Kind = Glyph.Play,
                Look = ButtonLook.Primary,
                Font = new Font("Segoe UI Semibold", 11f, FontStyle.Bold),
                BackColor = Color.FromArgb(12, 18, 20),
                Bounds = new Rectangle(_band.Width - S(Pad) - S(170), top, S(170), S(40)),
                Enabled = false
            };
            _play.Click += delegate { Play(); };
            _band.Controls.Add(_play);

            int statusLeft = S(Pad + 330);
            _status = new Label
            {
                Text = "Starting...",
                Bounds = new Rectangle(statusLeft, top, Math.Max(S(60), _play.Left - S(14) - statusLeft), S(40)),
                Font = _fSmall,
                ForeColor = FlashTheme.MutedColor,
                BackColor = Color.FromArgb(12, 18, 20),
                TextAlign = ContentAlignment.MiddleLeft,
                AutoEllipsis = true
            };
            _band.Controls.Add(_status);
        }

        // ---------------- strony ----------------
        void ShowPage(int page)
        {
            _page = page;
            for (int i = 0; i < _nav.Length; i++) _nav[i].Active = i == page;
            _pageUpdate.Visible = page == 0;
            _pageNews.Visible = page == 1;
            _pageSettings.Visible = page == 2;
            UpdateHead();
        }

        void UpdateHead()
        {
            if (_page == 1)
            {
                _head.Kind = Glyph.News;
                _head.Title = "News";
                _head.Subtitle = "Latest posts from the website";
            }
            else if (_page == 2)
            {
                _head.Kind = Glyph.Sliders;
                _head.Title = "Settings";
                _head.Subtitle = "Launcher options, saved in launcher.ini";
            }
            else
            {
                _head.Kind = Glyph.Download;
                _head.Title = "Update";
                _head.Subtitle = "Client files are verified and downloaded here";
            }
            _head.Pill = _pillText;
            _head.PillColor = _pillColor;
            _head.Invalidate();
        }

        // Faza: 0 sprawdzanie, 1 pobieranie, 2 gotowe, 3 blad, 4 uruchamianie.
        void SetPhase(int phase, string title, string sub)
        {
            switch (phase)
            {
                case 1: _pillText = "DOWNLOADING"; _pillColor = FlashTheme.GoldColor; break;
                case 2: _pillText = "UP TO DATE"; _pillColor = FlashTheme.GreenColor; break;
                case 3: _pillText = "ERROR"; _pillColor = FlashTheme.RedColor; break;
                case 4: _pillText = "STARTING"; _pillColor = FlashTheme.GreenColor; break;
                case 5: _pillText = "STOPPED"; _pillColor = FlashTheme.MutedColor; break;
                default: _pillText = "CHECKING"; _pillColor = Color.FromArgb(120, 190, 220); break;
            }
            _steps.SetCurrent(phase == 0 || phase == 5 ? 0 : phase == 1 ? 1 : 2, phase == 3);
            _cardTitle = title;
            _cardSub = sub;
            _cardProgress.Invalidate();
            UpdateHead();
        }

        void ApplyStats(Updater.Stats s)
        {
            if (s.Phase == 0)
            {
                SetPhase(0, "Checking client files", s.FilesOnServer > 0
                    ? string.Format(CultureInfo.InvariantCulture, "{0} of {1} files checked", s.FilesDone, s.FilesOnServer)
                    : "");
                _filesLine = s.FilesOnServer > 0
                    ? string.Format(CultureInfo.InvariantCulture, "{0} files on server", s.FilesOnServer) : "";
                _eta.Text = "-";
                _downloaded.Text = "-";
            }
            else if (s.Phase == 1)
            {
                SetPhase(1, "Downloading update", string.Format(CultureInfo.InvariantCulture,
                    "{0} of {1} files   \u00B7   {2} of {3}", s.FilesDone, s.FilesQueued,
                    Fmt.Size(s.BytesDone), Fmt.Size(s.BytesTotal)));
                _filesLine = string.Format(CultureInfo.InvariantCulture, "{0} files on server   \u00B7   {1} to download",
                    s.FilesOnServer, s.FilesQueued);
                _eta.Text = Fmt.Duration(s.SecondsLeft);
                _downloaded.Text = Fmt.Size(s.BytesDone);
            }
            else
            {
                _filesLine = s.FilesOnServer > 0
                    ? string.Format(CultureInfo.InvariantCulture, "{0} files on server", s.FilesOnServer) : "";
                if (s.BytesDone > 0) _downloaded.Text = Fmt.Size(s.BytesDone);
                _eta.Text = "-";
            }
            _cardActivity.Invalidate();
        }

        static void OpenUrl(string url)
        {
            if (string.IsNullOrEmpty(url)) return;
            if (!url.StartsWith("http://", StringComparison.OrdinalIgnoreCase)
                && !url.StartsWith("https://", StringComparison.OrdinalIgnoreCase)) return;
            try { Process.Start(new ProcessStartInfo(url) { UseShellExecute = true }); }
            catch { }
        }

        void OpenFolder()
        {
            try { Process.Start(new ProcessStartInfo(_root) { UseShellExecute = true }); }
            catch (Exception ex) { AddLog("Cannot open the folder: " + ex.Message); }
        }

        // ---------------- aktualnosci ----------------
        void StartNews()
        {
            string url = _cfg.NewsUrl;
            if (string.IsNullOrEmpty(url)) return;

            var t = new Thread(delegate ()
            {
                try
                {
                    NewsFeed f = NewsFeed.Fetch(url);
                    UI(delegate { ApplyFeed(f); });
                }
                catch (Exception ex)
                {
                    UI(delegate
                    {
                        _newsList.Items.Clear();
                        _newsList.Items.Add("News could not be loaded.");
                        _newsList.Reset();
                        _newsText.Text = ex.Message;
                    });
                }
            });
            t.IsBackground = true;
            t.Start();
        }

        void ApplyFeed(NewsFeed f)
        {
            // linki z serwera maja pierwszenstwo przed ini, ale pusty = zostaw co bylo
            if (!string.IsNullOrEmpty(f.Website)) { _siteUrl = f.Website; _linkSite.Tag = f.Website; }
            if (!string.IsNullOrEmpty(f.Register)) _linkRegister.Tag = f.Register;
            if (!string.IsNullOrEmpty(f.Discord)) _linkDiscord.Tag = f.Discord;
            LayoutLinks();
            if (!string.IsNullOrEmpty(f.Title))
            {
                _cfg.Title = f.Title;
                _titleBar.Caption = f.Title.ToUpperInvariant();
                _titleBar.Invalidate();
                _side.Invalidate();
                Text = f.Title + " Launcher";
            }

            _newsList.Items.Clear();
            foreach (NewsItem n in f.Items) _newsList.Items.Add(n);
            if (f.Items.Count == 0) _newsList.Items.Add("No news yet.");
            _newsList.Reset();
            if (f.Items.Count > 0) _newsList.SelectedIndex = 0;
        }

        void DrawNewsRow(Graphics g, Rectangle bounds, object item, bool selected, bool hover)
        {
            using (SolidBrush back = new SolidBrush(selected ? FlashTheme.CardHiColor
                : hover ? Color.FromArgb(28, 39, 43) : FlashTheme.CardColor))
                g.FillRectangle(back, bounds);

            var n = item as NewsItem;
            Rectangle row = new Rectangle(bounds.X + S(12), bounds.Y + S(4),
                                          bounds.Width - S(34), bounds.Height - S(8));
            if (n == null)
            {
                FlashTheme.Left(g, item.ToString(), _fSmall, row, FlashTheme.MutedColor);
                return;
            }
            if (selected)
            {
                int barW = S(3);
                FlashTheme.Fill(g, new Rectangle(bounds.X + S(2), bounds.Y + S(6), barW,
                    Math.Max(1, bounds.Height - S(12))), barW, FlashTheme.GoldColor);
            }
            FlashTheme.Left(g, n.Title, _fSemi, new Rectangle(row.X, row.Y, row.Width, S(19)),
                            selected ? FlashTheme.GoldColor : FlashTheme.TextColor);
            FlashTheme.Left(g, n.Date.ToString("yyyy-MM-dd") + (n.Author.Length > 0 ? "   \u00B7   " + n.Author : ""),
                _fTiny, new Rectangle(row.X, row.Y + S(19), row.Width, S(15)), FlashTheme.FaintColor);
            FlashTheme.Hairline(g, bounds.X + S(12), bounds.Bottom - 1, bounds.Width - S(24),
                                Color.FromArgb(32, 46, 50));
        }

        void ShowSelectedNews()
        {
            var n = _newsList.SelectedItem as NewsItem;
            if (n == null) return;
            _newsText.Text = n.Text.Length > 0 ? n.Text : "(no content)";
        }

        void OpenSelectedNews()
        {
            var n = _newsList.SelectedItem as NewsItem;
            if (n == null || string.IsNullOrEmpty(_siteUrl)) return;
            string u = _siteUrl;
            if (!u.EndsWith("/")) u += "/";
            OpenUrl(u + "?view=" + n.Id.ToString(CultureInfo.InvariantCulture));
        }

        // ---------------- wybor klienta ----------------
        void FillClients(List<ClientEntry> list, bool fromManifest)
        {
            if (list == null || list.Count == 0) return;
            if (_clientsFromManifest && !fromManifest) return;
            _clientsFromManifest = fromManifest;

            _fillingClients = true;
            try
            {
                _clientBox.Items.Clear();
                int sel = -1;
                for (int i = 0; i < list.Count; i++)
                {
                    _clientBox.Items.Add(list[i]);
                    if (string.Equals(list[i].Exe, _cfg.Exe, StringComparison.OrdinalIgnoreCase)) sel = i;
                }
                if (sel < 0)
                {
                    sel = 0;
                    _cfg.Exe = list[0].Exe;   // wybrany w ini klient zniknal z listy - bierzemy pierwszy
                }
                _clientBox.SelectedIndex = sel;
            }
            finally { _fillingClients = false; }
            UpdatePlayEnabled();
        }

        void DrawComboItem(object sender, DrawItemEventArgs e)
        {
            bool sel = (e.State & DrawItemState.Selected) != 0;
            using (SolidBrush back = new SolidBrush(sel ? Color.FromArgb(34, 48, 52) : FlashTheme.PanelColor))
                e.Graphics.FillRectangle(back, e.Bounds);
            if (e.Index < 0 || e.Index >= _clientBox.Items.Count) return;
            Rectangle row = new Rectangle(e.Bounds.X + S(10), e.Bounds.Y, e.Bounds.Width - S(12), e.Bounds.Height);
            FlashTheme.Left(e.Graphics, _clientBox.Items[e.Index].ToString(), e.Font, row,
                            sel ? FlashTheme.GoldColor : FlashTheme.TextColor);
        }

        void ClientChanged()
        {
            if (_fillingClients) return;
            var c = _clientBox.SelectedItem as ClientEntry;
            if (c == null) return;
            _cfg.Exe = c.Exe;
            Config.Save(_ini, "exe", c.Exe, _cfg);
            UpdatePlayEnabled();
        }

        void UpdatePlayEnabled()
        {
            _play.Enabled = !_busy && !_launching && File.Exists(Path.Combine(_root, _cfg.Exe));
        }

        // ---------------- watek aktualizacji ----------------
        void StartCheck()
        {
            if (_launching || (_worker != null && _worker.IsAlive)) return;

            _busy = true;
            _cancelled = false;
            _play.Enabled = false;
            _recheck.Text = "Cancel";
            _recheck.Kind = Glyph.Cancel;
            _recheck.Enabled = true;
            _log.Items.Clear();
            _logScroll = 0;
            _fileBar.Value = 0;
            _fileBar.Caption = "";
            _totalBar.Value = 0;
            _totalBar.Caption = "";
            _fileInfo.Text = "";
            _speed.Text = "-";
            _eta.Text = "-";
            _downloaded.Text = "-";
            _filesLine = "";
            SetPhase(0, "Checking for updates", "Contacting the update server...");
            _percent.Invalidate();

            _updater = new Updater(_cfg, _root);
            _updater.OnStatus = s => UI(() => _status.Text = s);
            _updater.OnLog = s => UI(() => AddLog(s));
            _updater.OnSpeed = s => UI(() => _speed.Text = s.Length > 0 ? s : "-");
            _updater.OnClients = list => UI(() => FillClients(list, true));
            _updater.OnStats = st => UI(() => ApplyStats(st));
            _updater.OnFileProgress = (v, t) => UI(() =>
            {
                _fileBar.Value = v;
                _fileInfo.Text = t;
                _cardActivity.Invalidate();
            });
            _updater.OnTotalProgress = (v, t) => UI(() =>
            {
                _totalBar.Value = v;
                _percent.Invalidate();
            });
            _updater.OnFinished = (ok, msg) => UI(() => Finished(ok, msg));

            _worker = new Thread(_updater.Run) { IsBackground = true };
            _worker.Start();
        }

        void CancelCheck()
        {
            if (_updater == null) return;
            _cancelled = true;
            _recheck.Enabled = false;
            _status.Text = "Stopping...";
            _updater.Cancel();
        }

        void Finished(bool ok, string msg)
        {
            _busy = false;
            _recheck.Text = "Check again";
            _recheck.Kind = Glyph.Refresh;
            _recheck.Enabled = true;
            _fileInfo.Text = "";
            _fileBar.Value = 0;
            _speed.Text = "-";
            _eta.Text = "-";

            if (ok && msg == "SELFUPDATE")
            {
                AddLog("New launcher version - restarting.");
                RestartWithNewLauncher();
                return;
            }

            AddLog(msg);
            UpdatePlayEnabled();   // gra offline mimo bledu, jesli exe juz jest
            if (ok)
            {
                SetPhase(2, "Ready to play", msg);
                _play.Focus();
                if (_cfg.AutoStart) Play();
            }
            else if (_cancelled)
            {
                SetPhase(5, "Update stopped", "Press Check again when you want to continue.");
                _status.Text = "Update stopped.";
            }
            else
            {
                SetPhase(3, "Update failed", msg);
                _status.Text = "Error: " + msg;
            }
            _cancelled = false;
            _percent.Invalidate();
        }

        void AddLog(string s)
        {
            if (string.IsNullOrEmpty(s)) return;
            _log.Items.Add(DateTime.Now.ToString("HH:mm:ss") + "  " + s);
            if (_log.Items.Count > 400)
            {
                _log.Items.RemoveAt(0);
                if (_logScroll > 0) _logScroll--;
            }
            if (_cardActivity != null) _cardActivity.Invalidate();
        }

        void UI(Action a)
        {
            if (IsDisposed || !IsHandleCreated) return;
            try { BeginInvoke(a); } catch { }
        }

        // ---------------- uruchamianie klienta ----------------
        void StopLaunchMonitor()
        {
            if (_launchTimer != null) { _launchTimer.Stop(); _launchTimer.Dispose(); _launchTimer = null; }
            // Dispose oddaje uchwyt, nie zatrzymuje gry.
            if (_launchProcess != null) { _launchProcess.Dispose(); _launchProcess = null; }
            _launching = false;
        }

        void LogLaunch(string message)
        {
            AddLog(message);
            try
            {
                File.AppendAllText(Path.Combine(_root, "launcher-start.log"),
                    DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + "  " + message + Environment.NewLine);
            }
            catch { } // plik diagnostyczny nie moze blokowac startu gry
        }

        void LaunchFailed(string message)
        {
            StopLaunchMonitor();
            _recheck.Enabled = true;
            _clientBox.Enabled = true;
            UpdatePlayEnabled();
            _status.Text = "The game client did not start.";
            SetPhase(3, "The game client did not start", message);
            LogLaunch(message);
            MessageBox.Show(this, message + "\n\nDetails: launcher-start.log in the client folder.",
                "Starting the client", MessageBoxButtons.OK, MessageBoxIcon.Error);
        }

        void Play()
        {
            if (_busy || _launching) return;
            string exe = Path.Combine(_root, _cfg.Exe);
            if (!File.Exists(exe))
            {
                MessageBox.Show(this, "Client file not found:\n" + exe,
                    "Error", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }
            try
            {
                _launching = true;
                UpdatePlayEnabled();
                _recheck.Enabled = false;
                _clientBox.Enabled = false;
                _status.Text = "Starting the client...";
                SetPhase(4, "Starting the game", "Launching " + _cfg.Exe);
                LogLaunch("Start: " + exe + " | folder: " + _root);
                _launchProcess = Process.Start(new ProcessStartInfo(exe)
                {
                    WorkingDirectory = _root,
                    Arguments = _cfg.Args,
                    UseShellExecute = false
                });
                if (_launchProcess == null) throw new Exception("The system did not return a client process.");
                var elapsed = Stopwatch.StartNew();
                _launchTimer = new System.Windows.Forms.Timer { Interval = 250 };
                _launchTimer.Tick += delegate
                {
                    try
                    {
                        _launchProcess.Refresh();
                        if (_launchProcess.HasExited)
                        {
                            int code = _launchProcess.ExitCode;
                            LaunchFailed("The client closed before its window appeared. Code: " + code
                                + " (0x" + code.ToString("X8") + ").");
                            return;
                        }
                        if (_launchProcess.MainWindowHandle != IntPtr.Zero)
                        {
                            LogLaunch("Client window is open. PID: " + _launchProcess.Id);
                            StopLaunchMonitor();
                            _recheck.Enabled = true;
                            _clientBox.Enabled = true;
                            UpdatePlayEnabled();
                            _status.Text = "The game is running.";
                            SetPhase(2, "The game is running", "Have fun!");
                            if (_cfg.AutoClose) Close();
                            return;
                        }
                        if (elapsed.ElapsedMilliseconds >= 30000)
                        {
                            LogLaunch("The client process is running, but no window appeared after 30 s. PID: "
                                + _launchProcess.Id);
                            StopLaunchMonitor();
                            _recheck.Enabled = true;
                            _clientBox.Enabled = true;
                            UpdatePlayEnabled();
                            _status.Text = "The client is running, but no window was detected.";
                        }
                    }
                    catch (Exception ex) { LaunchFailed("Cannot check the client start: " + ex.Message); }
                };
                _launchTimer.Start();
            }
            catch (Exception ex) { LaunchFailed("The client could not be started: " + ex.Message); }
        }

        // ---------------- podmiana wlasnego exe ----------------
        void RestartWithNewLauncher()
        {
            try
            {
                string self = Application.ExecutablePath;
                string neu = self + ".new";
                string cmd = Path.Combine(Path.GetTempPath(), "otcv8-launcher-update.cmd");

                var sb = new StringBuilder();
                sb.AppendLine("@echo off");
                sb.AppendLine("setlocal");
                sb.AppendLine(":wait");
                sb.AppendLine("ping -n 2 127.0.0.1 >nul");
                sb.AppendLine("move /y \"" + neu + "\" \"" + self + "\" >nul 2>&1");
                sb.AppendLine("if errorlevel 1 goto wait");
                sb.AppendLine("start \"\" \"" + self + "\"");
                sb.AppendLine("del \"%~f0\"");
                File.WriteAllText(cmd, sb.ToString(), Encoding.Default);

                Process.Start(new ProcessStartInfo(cmd)
                {
                    WindowStyle = ProcessWindowStyle.Hidden,
                    CreateNoWindow = true,
                    UseShellExecute = true
                });
                Close();
            }
            catch (Exception ex)
            {
                AddLog("The launcher could not replace itself: " + ex.Message);
                UpdatePlayEnabled();
            }
        }
    }

    // ==================================================================
    // Pierwsze uruchomienie - gdzie postawic klienta
    // ==================================================================
    class InstallForm : FlashForm
    {
        const long NeededBytes = 600L * 1024 * 1024;   // klient ~526 MB + zapas

        TextBox _path;
        Label _space;
        Font _fBody, _fSmall, _fCaps, _fTitle, _fBrand;
        float _sc = 1f;

        int S(int v) { return (int)Math.Round(v * _sc); }

        public string SelectedPath { get { return _path.Text.Trim(); } }

        /// Zwraca wybrany katalog albo null, gdy gracz anulowal.
        public static string Ask(string proposed, string title)
        {
            using (var f = new InstallForm(proposed, title))
                return f.ShowDialog() == DialogResult.OK ? f.SelectedPath : null;
        }

        /// Czy w katalogu lezy tylko sam launcher (i jego pliki pomocnicze)?
        /// Jesli tak - mozna instalowac na miejscu, bez ostrzezenia.
        public static bool IsLauncherOnly(string dir)
        {
            try
            {
                string self = Path.GetFileName(Application.ExecutablePath).ToLowerInvariant();
                foreach (string p in Directory.GetFileSystemEntries(dir))
                {
                    string n = Path.GetFileName(p).ToLowerInvariant();
                    if (n == self || n == self + ".new" || n == "launcher.ini" || n == "launcher.ico"
                        || n == "launcher-banner.png" || n == "desktop.ini" || n.StartsWith(".launcher")) continue;
                    return false;
                }
                return true;
            }
            catch { return false; }
        }

        InstallForm(string proposed, string title)
        {
            using (Graphics g = CreateGraphics()) _sc = g.DpiX / 96f;

            _fBody = new Font("Segoe UI", 9f);
            _fSmall = new Font("Segoe UI", 8.25f);
            _fCaps = new Font("Segoe UI Semibold", 7.5f, FontStyle.Bold);
            _fTitle = new Font("Segoe UI Semibold", 12f, FontStyle.Bold);
            _fBrand = new Font("Segoe UI Semibold", 10.5f, FontStyle.Bold);

            Text = title + " - setup";
            AutoScaleMode = AutoScaleMode.None;
            ClientSize = new Size(S(580), S(304));
            StartPosition = FormStartPosition.CenterScreen;
            Font = _fBody;
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

            var bar = new TitleBar
            {
                Bounds = new Rectangle(0, 0, ClientSize.Width, S(38)),
                Caption = (title == null ? "" : title).ToUpperInvariant(),
                Subtitle = "SETUP",
                CaptionFont = _fBrand,
                SubtitleFont = _fCaps
            };
            Controls.Add(bar);

            int w = S(46);
            var close = new WindowButton
            {
                Bounds = new Rectangle(bar.Width - w, 0, w, S(38)),
                Kind = Glyph.Close,
                HoverColor = Color.FromArgb(178, 54, 42)
            };
            close.Click += delegate { DialogResult = DialogResult.Cancel; };
            bar.Controls.Add(close);

            Paint += DrawText;

            var pathCard = new FlashPanel
            {
                Bounds = new Rectangle(S(24), S(142), S(400), S(42)),
                Padding = new Padding(S(10))
            };
            Controls.Add(pathCard);

            _path = new TextBox
            {
                Text = proposed,
                Dock = DockStyle.Fill,
                BackColor = FlashTheme.CardColor,
                ForeColor = FlashTheme.TextColor,
                BorderStyle = BorderStyle.None,
                Font = new Font("Segoe UI", 9.5f)
            };
            _path.TextChanged += delegate { UpdateSpace(); };
            pathCard.Controls.Add(_path);

            var browse = new FlashButton
            {
                Text = "Browse",
                Kind = Glyph.Folder,
                Look = ButtonLook.Outline,
                Font = _fBody,
                Bounds = new Rectangle(S(436), S(142), S(120), S(42))
            };
            browse.Click += delegate { Browse(); };
            Controls.Add(browse);

            _space = new Label
            {
                Bounds = new Rectangle(S(24), S(194), S(532), S(18)),
                Font = _fSmall,
                ForeColor = FlashTheme.MutedColor,
                BackColor = FlashTheme.ShellColor,
                AutoEllipsis = true
            };
            Controls.Add(_space);

            var ok = new FlashButton
            {
                Text = "INSTALL",
                Kind = Glyph.Download,
                Look = ButtonLook.Primary,
                Font = new Font("Segoe UI Semibold", 10f, FontStyle.Bold),
                Bounds = new Rectangle(S(396), S(228), S(160), S(44))
            };
            ok.Click += delegate { Accept(); };
            Controls.Add(ok);

            var cancel = new FlashButton
            {
                Text = "Cancel",
                Look = ButtonLook.Outline,
                Font = _fBody,
                Bounds = new Rectangle(S(264), S(228), S(120), S(44))
            };
            cancel.Click += delegate { DialogResult = DialogResult.Cancel; };
            Controls.Add(cancel);

            AcceptButton = ok;
            CancelButton = cancel;
            UpdateSpace();
        }

        void DrawText(object sender, PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            float scale = FlashTheme.Scale(g);
            int chip = S(40);
            Rectangle box = new Rectangle(S(24), S(62), chip, chip);
            FlashTheme.Fill(g, box, S(8), Color.FromArgb(40, FlashTheme.GoldColor));
            FlashTheme.Outline(g, box, S(8), Color.FromArgb(70, FlashTheme.GoldColor), 1f);
            FlashTheme.Icon(g, Glyph.Folder, Rectangle.Inflate(box, -S(10), -S(10)), FlashTheme.GoldColor, scale);

            FlashTheme.Left(g, "Where should the client be installed?", _fTitle,
                new Rectangle(S(78), S(62), S(470), S(22)), FlashTheme.TextColor);
            FlashTheme.Left(g, "The whole client lands in this folder (about 530 MB).", _fSmall,
                new Rectangle(S(78), S(84), S(470), S(18)), FlashTheme.MutedColor);
            FlashTheme.Left(g, "An empty folder works best - data\\, modules\\ and the game files go there.", _fSmall,
                new Rectangle(S(78), S(102), S(470), S(18)), FlashTheme.MutedColor);
            FlashTheme.Spaced(g, "INSTALL FOLDER", _fCaps, S(24), new Rectangle(0, S(122), S(300), S(16)),
                              FlashTheme.FaintColor, FlashTheme.Px(1.4f, scale));
        }

        void Browse()
        {
            using (var d = new FolderBrowserDialog())
            {
                d.Description = "Choose a folder for the game client";
                d.ShowNewFolderButton = true;
                try
                {
                    string cur = SelectedPath;
                    while (cur.Length > 0 && !Directory.Exists(cur)) cur = Path.GetDirectoryName(cur) ?? "";
                    if (cur.Length > 0) d.SelectedPath = cur;
                }
                catch { }
                if (d.ShowDialog(this) == DialogResult.OK) _path.Text = d.SelectedPath;
            }
        }

        void UpdateSpace()
        {
            try
            {
                string r = Path.GetPathRoot(Path.GetFullPath(SelectedPath));
                var di = new DriveInfo(r);
                long free = di.AvailableFreeSpace;
                _space.Text = string.Format("Free space on {0}  {1}{2}", r, Fmt.Size(free),
                    free < NeededBytes ? "   -   that may not be enough!" : "");
                _space.ForeColor = free < NeededBytes ? FlashTheme.RedColor : FlashTheme.MutedColor;
            }
            catch
            {
                _space.Text = "";
            }
        }

        void Accept()
        {
            string p = SelectedPath;
            if (p.Length == 0)
            {
                MessageBox.Show(this, "Please choose a folder.", "Setup",
                    MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }
            try
            {
                p = Path.GetFullPath(p);
                Directory.CreateDirectory(p);
            }
            catch (Exception ex)
            {
                MessageBox.Show(this, "The folder could not be created:\n" + ex.Message, "Setup",
                    MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }

            // ostrzezenie, gdy ktos wskaze pulpit albo inny katalog pelen swoich plikow
            // (pliki samego launchera sie nie licza - instalacja "w miejscu" to normalny przypadek)
            try
            {
                if (!IsLauncherOnly(p)
                    && !File.Exists(Path.Combine(p, "init.lua"))
                    && !Directory.Exists(Path.Combine(p, "data")))
                {
                    var r = MessageBox.Show(this,
                        "The folder\n" + p + "\nis not empty - the client files will be placed directly in it.\n\nContinue?",
                        "Setup", MessageBoxButtons.YesNo, MessageBoxIcon.Warning);
                    if (r != DialogResult.Yes) return;
                }
            }
            catch { }

            _path.Text = p;
            DialogResult = DialogResult.OK;
        }
    }

    static class Program
    {
        [STAThread]
        static void Main(string[] args)
        {
            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            string appDir = Path.GetDirectoryName(Application.ExecutablePath);
            string ini = Path.Combine(appDir, "launcher.ini");
            var cfg = Config.Load(ini);

            // parametry z linii polecen maja pierwszenstwo:  --manifest=... --exe=... --autostart
            bool rootFromArgs = false;
            int n;
            foreach (string a in args)
            {
                if (a.StartsWith("--manifest=", StringComparison.OrdinalIgnoreCase)) cfg.ManifestUrl = a.Substring(11);
                else if (a.StartsWith("--news=", StringComparison.OrdinalIgnoreCase)) cfg.NewsUrl = a.Substring(7);
                else if (a.StartsWith("--exe=", StringComparison.OrdinalIgnoreCase)) cfg.Exe = a.Substring(6);
                else if (a.StartsWith("--root=", StringComparison.OrdinalIgnoreCase)) { cfg.Root = a.Substring(7); rootFromArgs = true; }
                else if (a.StartsWith("--parallel=", StringComparison.OrdinalIgnoreCase) && int.TryParse(a.Substring(11), out n)) cfg.Parallel = n;
                else if (a.Equals("--autostart", StringComparison.OrdinalIgnoreCase)) cfg.AutoStart = true;
            }

            bool rootGiven = !string.IsNullOrEmpty(cfg.Root);
            string root = rootGiven
                ? (Path.IsPathRooted(cfg.Root) ? cfg.Root : Path.GetFullPath(Path.Combine(appDir, cfg.Root)))
                : appDir;

            // Pierwsze uruchomienie: launcher lezy sam (np. na pulpicie), a obok nie ma klienta.
            // Pytamy, gdzie go postawic, zeby nie rozsypac tysiaca plikow po pulpicie.
            if (!rootGiven && !rootFromArgs && !LooksLikeClient(root, cfg.Exe))
            {
                string proposed = InstallForm.IsLauncherOnly(appDir)
                    ? appDir
                    : Path.Combine(appDir, "OTCv8");

                string chosen = InstallForm.Ask(proposed, cfg.Title);
                if (chosen == null) return;          // anulowane
                root = chosen;
                if (!string.Equals(root.TrimEnd('\\'), appDir.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase))
                    Config.Save(ini, "root", root, cfg);
            }

            try { Directory.CreateDirectory(root); }
            catch (Exception ex)
            {
                MessageBox.Show("The client folder could not be created:\n" + root + "\n\n" + ex.Message,
                    "Error", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }

            // sprzatanie po poprzednim self-update
            try
            {
                string leftover = Application.ExecutablePath + ".new";
                if (File.Exists(leftover)) File.Delete(leftover);
            }
            catch { }

            Application.Run(new MainForm(cfg, root, ini));
        }

        /// Czy w tym katalogu stoi juz klient?
        static bool LooksLikeClient(string dir, string exe)
        {
            try
            {
                return File.Exists(Path.Combine(dir, "init.lua"))
                    || Directory.Exists(Path.Combine(dir, "data"))
                    || Directory.Exists(Path.Combine(dir, "modules"))
                    || (!string.IsNullOrEmpty(exe) && File.Exists(Path.Combine(dir, exe)));
            }
            catch { return false; }
        }

    }
}
