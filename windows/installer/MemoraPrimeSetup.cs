using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Memora Prime")]
[assembly: AssemblyDescription("Installateur de Memora Prime")]
[assembly: AssemblyCompany("Memora Prime")]
[assembly: AssemblyProduct("Memora Prime")]
[assembly: AssemblyCopyright("Memora Prime")]
[assembly: System.Runtime.InteropServices.ComVisible(false)]

namespace MemoraPrimeSetup
{
    internal static class Installer
    {
        public const string AppName = "Memora Prime";
        public const string AppExeName = "mnemo_app.exe";
        public const string AppProcessName = "mnemo_app";
        public const string UninstallerName = "uninstall.exe";
        public const string RegApp = @"Software\Memora Prime";
        public const string RegInstallations = @"Software\Memora Prime\Installations";
        public const string RegUninstallBase = @"Software\Microsoft\Windows\CurrentVersion\Uninstall";
        public const string RegUninstall = RegUninstallBase + @"\Memora Prime";

        public sealed class Installation
        {
            public string Dir;
            public string Version;
            public Installation(string dir, string version)
            {
                Dir = dir;
                Version = version;
            }
        }

        public static string CurrentVersion()
        {
            object[] attrs = Assembly.GetExecutingAssembly().GetCustomAttributes(typeof(AssemblyInformationalVersionAttribute), false);
            if (attrs.Length > 0)
            {
                string v = ((AssemblyInformationalVersionAttribute)attrs[0]).InformationalVersion;
                if (!string.IsNullOrEmpty(v)) return v;
            }
            Version ver = Assembly.GetExecutingAssembly().GetName().Version;
            return ver == null ? "" : ver.ToString(3);
        }

        public static string DefaultInstallDir()
        {
            return Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), @"Programs\Memora Prime");
        }

        // Dossier choisi librement par l'utilisateur : on refuse seulement la racine
        // d'un lecteur et les dossiers système (le contenu du dossier cible est remplacé à l'installation).
        public static bool IsValidInstallDir(string dir)
        {
            if (string.IsNullOrEmpty(dir)) return false;
            string full;
            try { full = Path.GetFullPath(dir.Trim().Trim('"')); } catch { return false; }
            full = full.TrimEnd('\\');
            string root = Path.GetPathRoot(full);
            if (string.IsNullOrEmpty(root)) return false;
            if (string.Equals(full, root.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase)) return false;
            string leaf = Path.GetFileName(full);
            if (string.IsNullOrEmpty(leaf) || leaf == "." || leaf == "..") return false;

            Environment.SpecialFolder[] interdits = new Environment.SpecialFolder[] {
                Environment.SpecialFolder.Windows, Environment.SpecialFolder.System, Environment.SpecialFolder.ProgramFiles,
                Environment.SpecialFolder.ProgramFilesX86, Environment.SpecialFolder.LocalApplicationData,
                Environment.SpecialFolder.ApplicationData, Environment.SpecialFolder.UserProfile,
                Environment.SpecialFolder.DesktopDirectory, Environment.SpecialFolder.MyDocuments
            };
            string[] systeme = new string[] {
                Environment.GetFolderPath(Environment.SpecialFolder.Windows),
                Environment.GetFolderPath(Environment.SpecialFolder.System)
            };
            foreach (Environment.SpecialFolder sf in interdits)
            {
                string f = Environment.GetFolderPath(sf);
                if (string.IsNullOrEmpty(f)) continue;
                string ff = f.TrimEnd('\\');
                if (string.Equals(full, ff, StringComparison.OrdinalIgnoreCase)) return false;
                if (string.Equals(full, Path.Combine(ff, "Programs"), StringComparison.OrdinalIgnoreCase)) return false;
            }
            foreach (string f in systeme)
            {
                if (string.IsNullOrEmpty(f)) continue;
                string ff = f.TrimEnd('\\');
                if (full.StartsWith(ff + "\\", StringComparison.OrdinalIgnoreCase)) return false;
            }
            return true;
        }

        public static bool IsPreviousInstall(string dir)
        {
            try
            {
                if (string.IsNullOrEmpty(dir) || !Directory.Exists(dir)) return false;
                if (File.Exists(Path.Combine(dir, UninstallerName))) return true;
                return File.Exists(Path.Combine(dir, AppExeName)) && File.Exists(Path.Combine(dir, "flutter_windows.dll"));
            }
            catch { return false; }
        }

        // Un dossier ne peut recevoir l'installation sur place que s'il n'existe pas, s'il est
        // vide, ou s'il contient déjà Memora Prime (mise à jour en place).
        public static bool DossierDisponible(string dir)
        {
            try
            {
                if (string.IsNullOrEmpty(dir)) return false;
                if (!Directory.Exists(dir)) return true;
                if (IsPreviousInstall(dir)) return true;
                return Directory.GetFileSystemEntries(dir).Length == 0;
            }
            catch { return false; }
        }

        // Dossier final : un dossier non vide qui n'est pas une installation Memora Prime
        // reçoit un nouveau sous-dossier « Memora Prime » (ou « Memora Prime (2) », etc.).
        public static string DossierCible(string dir)
        {
            string choisi = NormaliserDossier(dir);
            if (!IsValidInstallDir(choisi)) return null;
            if (DossierDisponible(choisi)) return choisi;
            for (int i = 1; i < 100; i++)
            {
                string nom = i == 1 ? AppName : AppName + " (" + i + ")";
                string candidat = Path.Combine(choisi, nom);
                if (DossierDisponible(candidat)) return candidat;
            }
            return null;
        }

        public static bool IsSafeInstallDir(string dir)
        {
            if (!IsValidInstallDir(dir)) return false;
            return DossierDisponible(NormaliserDossier(dir));
        }

        public static string ResolveInstallDir(string dirOverride)
        {
            if (!string.IsNullOrEmpty(dirOverride)) return NormaliserDossier(dirOverride);
            string reg = ReadInstallDir();
            string regNorm = NormaliserDossier(reg);
            if (IsValidInstallDir(regNorm) && Directory.Exists(regNorm)) return regNorm;
            return DefaultInstallDir();
        }

        public static string NormaliserDossier(string dir)
        {
            if (string.IsNullOrEmpty(dir)) return "";
            try
            {
                string full = Path.GetFullPath(dir.Trim().Trim('"'));
                // Une racine de lecteur ("C:\") est gardée telle quelle : la retirer donnerait
                // "C:", que GetFullPath résoudrait vers le dossier courant du lecteur.
                if (string.Equals(full, Path.GetPathRoot(full), StringComparison.OrdinalIgnoreCase)) return full;
                return full.TrimEnd('\\');
            }
            catch { return dir.Trim(); }
        }

        private static string ReadInstallDir()
        {
            try
            {
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(RegApp))
                {
                    if (k != null) return k.GetValue("InstallDir") as string;
                }
            }
            catch { }
            return null;
        }

        public static string NormaliserVersion(string v)
        {
            if (string.IsNullOrEmpty(v)) return "";
            v = v.Trim();
            int plus = v.IndexOf('+');
            if (plus >= 0) v = v.Substring(0, plus);
            return v;
        }

        private static void DecouperVersion(string v, out int[] nombres, out string suffixe)
        {
            v = NormaliserVersion(v);
            suffixe = "";
            int tiret = v.IndexOf('-');
            string noyau = tiret >= 0 ? v.Substring(0, tiret) : v;
            if (tiret >= 0) suffixe = v.Substring(tiret + 1);
            string[] parts = noyau.Split('.');
            nombres = new int[parts.Length];
            for (int i = 0; i < parts.Length; i++)
            {
                int n = 0;
                int.TryParse(parts[i], out n);
                nombres[i] = n;
            }
        }

        // Renvoie < 0 si a est plus ancienne que b, 0 si identiques, > 0 si a est plus récente.
        // Une version finale (« 1.9.0 ») est plus récente qu'une version suffixée (« 1.9.0-test »).
        public static int ComparerVersions(string a, string b)
        {
            int[] na;
            int[] nb;
            string sa;
            string sb;
            DecouperVersion(a, out na, out sa);
            DecouperVersion(b, out nb, out sb);
            int len = Math.Max(na.Length, nb.Length);
            for (int i = 0; i < len; i++)
            {
                int x = i < na.Length ? na[i] : 0;
                int y = i < nb.Length ? nb[i] : 0;
                if (x != y) return x < y ? -1 : 1;
            }
            if (sa.Length == 0 && sb.Length == 0) return 0;
            if (sa.Length == 0) return 1;
            if (sb.Length == 0) return -1;
            return string.Compare(sa, sb, StringComparison.OrdinalIgnoreCase);
        }

        // Version réellement installée : lue dans l'exécutable présent dans le dossier,
        // ce qui reste juste même si l'application a été mise à jour sans passer par l'installateur.
        public static string VersionDuDossier(string dir)
        {
            try
            {
                string exe = Path.Combine(dir, AppExeName);
                if (File.Exists(exe))
                {
                    FileVersionInfo fvi = FileVersionInfo.GetVersionInfo(exe);
                    string v = NormaliserVersion(fvi.ProductVersion);
                    if (!string.IsNullOrEmpty(v)) return v;
                }
            }
            catch { }
            return "";
        }

        public static string CleInstallation(string dir)
        {
            string n = NormaliserDossier(dir).ToLowerInvariant();
            ulong h = 14695981039346656037UL;
            foreach (char c in n)
            {
                h ^= c;
                h *= 1099511628211UL;
            }
            return h.ToString("x16");
        }

        private static void AjouterInstallation(List<Installation> res, HashSet<string> vus, string dir)
        {
            if (string.IsNullOrEmpty(dir) || vus.Contains(dir)) return;
            if (!IsValidInstallDir(dir) || !IsPreviousInstall(dir)) return;
            string v = VersionDuDossier(dir);
            if (string.IsNullOrEmpty(v)) return;
            vus.Add(dir);
            res.Add(new Installation(dir, v));
        }

        // Toutes les installations Memora Prime connues et encore présentes sur le disque.
        public static List<Installation> Installations()
        {
            List<Installation> res = new List<Installation>();
            HashSet<string> vus = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            try
            {
                using (RegistryKey racine = Registry.CurrentUser.OpenSubKey(RegInstallations))
                {
                    if (racine != null)
                    {
                        foreach (string nom in racine.GetSubKeyNames())
                        {
                            using (RegistryKey k = racine.OpenSubKey(nom))
                            {
                                if (k == null) continue;
                                AjouterInstallation(res, vus, NormaliserDossier(k.GetValue("InstallDir") as string));
                            }
                        }
                    }
                }
            }
            catch { }
            // Installation enregistrée par une version précédente de l'installateur (clé unique)
            AjouterInstallation(res, vus, NormaliserDossier(ReadInstallDir()));
            return res;
        }

        public static Installation Trouver(List<Installation> liste, string dir)
        {
            foreach (Installation i in liste)
            {
                if (string.Equals(i.Dir, dir, StringComparison.OrdinalIgnoreCase)) return i;
            }
            return null;
        }

        public static Installation PlusRecente(List<Installation> liste)
        {
            Installation best = null;
            foreach (Installation i in liste)
            {
                if (best == null || ComparerVersions(i.Version, best.Version) > 0) best = i;
            }
            return best;
        }

        public static bool IsAppRunning()
        {
            Process[] procs = Process.GetProcessesByName(AppProcessName);
            bool running = procs.Length > 0;
            foreach (Process p in procs)
            {
                try { p.Dispose(); } catch { }
            }
            return running;
        }

        public static void DoInstall(string dir, string version, IProgress<int> progress)
        {
            dir = NormaliserDossier(dir);
            if (!IsValidInstallDir(dir)) throw new InvalidOperationException("Dossier d'installation refusé : " + dir);
            if (Directory.Exists(dir) && !IsSafeInstallDir(dir))
                throw new InvalidOperationException("Le dossier choisi contient déjà des fichiers qui n'appartiennent pas à " + AppName + " : " + dir);

            // Mise à jour en place : le contenu de ce dossier est remplacé.
            // Les autres installations et les données de l'application (%APPDATA%) ne sont jamais touchées.
            if (Directory.Exists(dir)) DeleteDirectoryRobust(dir);
            Directory.CreateDirectory(dir);

            Report(progress, 0);
            ExtractPayload(dir, progress);
            WriteUninstaller(dir);
            CreateShortcuts(dir);
            WriteRegistry(dir, version);
            Report(progress, 100);
        }

        private static void ExtractPayload(string dir, IProgress<int> progress)
        {
            using (Stream res = Assembly.GetExecutingAssembly().GetManifestResourceStream("payload.zip"))
            {
                if (res == null) throw new InvalidOperationException("Archive de l'application introuvable dans l'installateur.");
                using (ZipArchive zip = new ZipArchive(res, ZipArchiveMode.Read))
                {
                    long total = 0;
                    foreach (ZipArchiveEntry e in zip.Entries)
                    {
                        if (!IsDirectoryEntry(e)) total += e.Length;
                    }

                    long done = 0;
                    string rootFull = dir + "\\";
                    byte[] buffer = new byte[131072];
                    foreach (ZipArchiveEntry e in zip.Entries)
                    {
                        string rel = e.FullName.Replace('/', '\\').TrimStart('\\');
                        if (rel.Length == 0) continue;
                        string target = Path.GetFullPath(Path.Combine(dir, rel));
                        if (IsDirectoryEntry(e))
                        {
                            if (!(target + "\\").StartsWith(rootFull, StringComparison.OrdinalIgnoreCase))
                                throw new InvalidDataException("Chemin invalide dans l'archive : " + e.FullName);
                            Directory.CreateDirectory(target);
                            continue;
                        }
                        if (!target.StartsWith(rootFull, StringComparison.OrdinalIgnoreCase))
                            throw new InvalidDataException("Chemin invalide dans l'archive : " + e.FullName);
                        Directory.CreateDirectory(Path.GetDirectoryName(target));
                        using (Stream src = e.Open())
                        using (FileStream dst = new FileStream(target, FileMode.Create, FileAccess.Write, FileShare.None, buffer.Length))
                        {
                            int n;
                            while ((n = src.Read(buffer, 0, buffer.Length)) > 0)
                            {
                                dst.Write(buffer, 0, n);
                                done += n;
                                if (progress != null && total > 0)
                                {
                                    int pct = (int)(done * 99 / total);
                                    if (pct > 99) pct = 99;
                                    progress.Report(pct);
                                }
                            }
                        }
                    }
                }
            }
        }

        private static bool IsDirectoryEntry(ZipArchiveEntry e)
        {
            return e.FullName.EndsWith("/") || e.FullName.EndsWith("\\");
        }

        private static void WriteUninstaller(string dir)
        {
            using (Stream res = Assembly.GetExecutingAssembly().GetManifestResourceStream("uninstaller.bin"))
            {
                if (res == null) throw new InvalidOperationException("Désinstalleur introuvable dans l'installateur.");
                using (FileStream f = new FileStream(Path.Combine(dir, UninstallerName), FileMode.Create, FileAccess.Write, FileShare.None))
                {
                    res.CopyTo(f);
                }
            }
        }

        private static void CreateShortcuts(string dir)
        {
            string exe = Path.Combine(dir, AppExeName);
            try
            {
                string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), AppName);
                Directory.CreateDirectory(folder);
                CreateShortcut(Path.Combine(folder, AppName + ".lnk"), exe, dir);
                string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                if (!string.IsNullOrEmpty(desktop))
                    CreateShortcut(Path.Combine(desktop, AppName + ".lnk"), exe, dir);
            }
            catch
            {
                // Un raccourci impossible ne doit pas annuler l'installation.
            }
        }

        private static void CreateShortcut(string lnkPath, string targetPath, string workDir)
        {
            Type shellType = Type.GetTypeFromProgID("WScript.Shell");
            if (shellType == null) return;
            object shell = Activator.CreateInstance(shellType);
            object sc = shellType.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { lnkPath });
            Type scType = sc.GetType();
            scType.InvokeMember("TargetPath", BindingFlags.SetProperty, null, sc, new object[] { targetPath });
            scType.InvokeMember("WorkingDirectory", BindingFlags.SetProperty, null, sc, new object[] { workDir });
            scType.InvokeMember("IconLocation", BindingFlags.SetProperty, null, sc, new object[] { targetPath + ",0" });
            scType.InvokeMember("Description", BindingFlags.SetProperty, null, sc, new object[] { AppName });
            scType.InvokeMember("Save", BindingFlags.InvokeMethod, null, sc, null);
        }

        private static string CleUninstallPour(string dir)
        {
            // Réutilise la clé « Applications installées » qui pointe déjà vers ce dossier.
            try
            {
                using (RegistryKey u = Registry.CurrentUser.OpenSubKey(RegUninstallBase))
                {
                    if (u != null)
                    {
                        foreach (string nom in u.GetSubKeyNames())
                        {
                            if (!nom.StartsWith(AppName, StringComparison.OrdinalIgnoreCase)) continue;
                            using (RegistryKey k = u.OpenSubKey(nom))
                            {
                                if (k == null) continue;
                                string loc = NormaliserDossier(k.GetValue("InstallLocation") as string);
                                if (string.Equals(loc, dir, StringComparison.OrdinalIgnoreCase))
                                    return RegUninstallBase + "\\" + nom;
                            }
                        }
                    }
                }
            }
            catch { }
            // Sinon : première clé libre « Memora Prime », puis « Memora Prime (2) », etc.
            for (int i = 1; i < 100; i++)
            {
                string nom = i == 1 ? AppName : AppName + " (" + i + ")";
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(RegUninstallBase + "\\" + nom))
                {
                    if (k == null) return RegUninstallBase + "\\" + nom;
                }
            }
            return RegUninstall;
        }

        private static void WriteRegistry(string dir, string version)
        {
            string exe = Path.Combine(dir, AppExeName);
            string uninst = Path.Combine(dir, UninstallerName);

            // Liste des installations : une entrée par dossier installé.
            using (RegistryKey r = Registry.CurrentUser.CreateSubKey(RegInstallations))
            using (RegistryKey k = r.CreateSubKey(CleInstallation(dir)))
            {
                k.SetValue("InstallDir", dir);
                k.SetValue("Version", version);
            }
            // Clé historique : dernier dossier installé (proposé par défaut au lancement suivant).
            using (RegistryKey k = Registry.CurrentUser.CreateSubKey(RegApp))
            {
                k.SetValue("InstallDir", dir);
                k.SetValue("Version", version);
            }
            // Entrée « Applications installées » propre à ce dossier.
            using (RegistryKey k = Registry.CurrentUser.CreateSubKey(CleUninstallPour(dir)))
            {
                k.SetValue("DisplayName", AppName);
                k.SetValue("DisplayVersion", version);
                k.SetValue("Publisher", AppName);
                k.SetValue("DisplayIcon", exe);
                k.SetValue("InstallLocation", dir);
                k.SetValue("UninstallString", "\"" + uninst + "\"");
                k.SetValue("QuietUninstallString", "\"" + uninst + "\" /S");
                k.SetValue("NoModify", 1, RegistryValueKind.DWord);
                k.SetValue("NoRepair", 1, RegistryValueKind.DWord);
                k.SetValue("EstimatedSize", EstimateSizeKb(dir), RegistryValueKind.DWord);
            }
        }

        private static int EstimateSizeKb(string dir)
        {
            long total = 0;
            try
            {
                foreach (string f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories))
                {
                    try { total += new FileInfo(f).Length; } catch { }
                }
            }
            catch { }
            int kb = (int)(total / 1024);
            return kb > 0 ? kb : 1;
        }

        public static void DeleteDirectoryRobust(string dir)
        {
            Exception last = null;
            for (int attempt = 0; attempt < 4; attempt++)
            {
                try
                {
                    if (!Directory.Exists(dir)) return;
                    foreach (string f in Directory.GetFiles(dir, "*", SearchOption.AllDirectories))
                    {
                        try { File.SetAttributes(f, FileAttributes.Normal); } catch { }
                    }
                    Directory.Delete(dir, true);
                    return;
                }
                catch (Exception ex)
                {
                    last = ex;
                    Thread.Sleep(250);
                }
            }
            if (last != null) throw last;
        }

        private static void Report(IProgress<int> progress, int value)
        {
            if (progress != null) progress.Report(value);
        }
    }

    internal static class Program
    {
        [STAThread]
        private static int Main(string[] args)
        {
            bool silent = false;
            string dirOverride = null;
            foreach (string raw in args)
            {
                string a = raw.Trim();
                if (a.Equals("/S", StringComparison.OrdinalIgnoreCase)
                    || a.Equals("/silent", StringComparison.OrdinalIgnoreCase)
                    || a.Equals("--silent", StringComparison.OrdinalIgnoreCase))
                {
                    silent = true;
                }
                else if (a.StartsWith("/DIR=", StringComparison.OrdinalIgnoreCase))
                {
                    dirOverride = a.Substring(5).Trim('"');
                }
            }

            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            string version = Installer.CurrentVersion();
            string dir = Installer.ResolveInstallDir(dirOverride);
            if (!string.IsNullOrEmpty(dirOverride))
            {
                string cible = Installer.DossierCible(dir);
                if (cible != null) dir = cible;
            }
            if (!Installer.IsSafeInstallDir(dir))
            {
                if (!silent) MessageBox.Show("Dossier d'installation invalide :\n" + dir, Installer.AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 3;
            }
            if (Installer.IsAppRunning())
            {
                if (!silent)
                    MessageBox.Show(Installer.AppName + " est ouvert. Ferme l'application puis relance l'installation pour appliquer la mise à jour.", Installer.AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return 2;
            }

            if (silent)
            {
                try
                {
                    Installer.DoInstall(dir, version, null);
                    return 0;
                }
                catch (Exception ex)
                {
                    try { File.WriteAllText(Path.Combine(Path.GetTempPath(), "MemoraPrime-Setup-erreur.log"), ex.ToString()); } catch { }
                    return 1;
                }
            }

            SetupForm form = new SetupForm(dir, version);
            Application.Run(form);
            return form.ExitCode;
        }
    }

    internal sealed class SetupForm : Form
    {
        private enum Step { Welcome, Installing, Done }

        private static readonly Color Teal = Color.FromArgb(0x16, 0x6B, 0x5A);
        private static readonly Color TealFonce = Color.FromArgb(0x0E, 0x4F, 0x43);
        private static readonly Color TealSurvol = Color.FromArgb(0x12, 0x58, 0x4A);
        private static readonly Color Fond = Color.FromArgb(0xF7, 0xF8, 0xF6);
        private static readonly Color Texte = Color.FromArgb(0x18, 0x21, 0x1E);
        private static readonly Color TexteAttenue = Color.FromArgb(0x67, 0x71, 0x6D);
        private static readonly Color Bordure = Color.FromArgb(0xE6, 0xE9, 0xE5);

        private string installDir;
        private readonly string version;
        private Step step = Step.Welcome;

        private Label headingLabel;
        private Label bodyLabel;
        private TextBox dirBox;
        private Button browseButton;
        private Label noteLabel;
        private Label statusLabel;
        private TealProgressBar progressBar;
        private Label percentLabel;
        private CheckBox launchCheck;
        private Button primaryButton;
        private Button cancelButton;

        public int ExitCode { get; private set; }

        public SetupForm(string installDir, string version)
        {
            this.installDir = installDir;
            this.version = version;
            ExitCode = 1;

            Text = "Installation de " + Installer.AppName;
            Font = new Font("Segoe UI", 9.75f, FontStyle.Regular, GraphicsUnit.Point);
            ClientSize = new Size(540, 372);
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            StartPosition = FormStartPosition.CenterScreen;
            BackColor = Fond;
            AutoScaleMode = AutoScaleMode.None;
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

            BuildUi();
            ApplyStep();
        }

        private void BuildUi()
        {
            GradientPanel banner = new GradientPanel();
            banner.Location = new Point(0, 0);
            banner.Size = new Size(540, 96);
            banner.Anchor = AnchorStyles.Top | AnchorStyles.Left | AnchorStyles.Right;
            Controls.Add(banner);

            try
            {
                using (Icon ico = Icon.ExtractAssociatedIcon(Application.ExecutablePath))
                {
                    if (ico != null)
                    {
                        PictureBox logo = new PictureBox();
                        logo.Image = ico.ToBitmap();
                        logo.SizeMode = PictureBoxSizeMode.StretchImage;
                        logo.BackColor = Color.Transparent;
                        logo.Location = new Point(30, 30);
                        logo.Size = new Size(36, 36);
                        banner.Controls.Add(logo);
                    }
                }
            }
            catch { }

            Label title = new Label();
            title.Text = Installer.AppName;
            title.Font = new Font("Segoe UI", 22f, FontStyle.Bold, GraphicsUnit.Point);
            title.ForeColor = Color.White;
            title.BackColor = Color.Transparent;
            title.AutoSize = true;
            title.Location = new Point(80, 16);
            banner.Controls.Add(title);

            Label subtitle = new Label();
            subtitle.Text = "Installation — version " + version;
            subtitle.Font = new Font("Segoe UI", 10f, FontStyle.Regular, GraphicsUnit.Point);
            subtitle.ForeColor = Color.FromArgb(230, 255, 255, 255);
            subtitle.BackColor = Color.Transparent;
            subtitle.AutoSize = true;
            subtitle.Location = new Point(82, 58);
            banner.Controls.Add(subtitle);

            headingLabel = new Label();
            headingLabel.Location = new Point(32, 118);
            headingLabel.Size = new Size(476, 32);
            headingLabel.Font = new Font("Segoe UI", 14f, FontStyle.Bold, GraphicsUnit.Point);
            headingLabel.ForeColor = Texte;
            Controls.Add(headingLabel);

            bodyLabel = new Label();
            bodyLabel.Location = new Point(32, 158);
            bodyLabel.Size = new Size(476, 110);
            bodyLabel.ForeColor = TexteAttenue;
            bodyLabel.UseMnemonic = false;
            Controls.Add(bodyLabel);

            dirBox = new TextBox();
            dirBox.Location = new Point(32, 208);
            dirBox.Size = new Size(372, 26);
            dirBox.BackColor = Color.White;
            dirBox.ForeColor = Texte;
            dirBox.BorderStyle = BorderStyle.FixedSingle;
            dirBox.Text = installDir;
            Controls.Add(dirBox);

            browseButton = new Button();
            browseButton.Location = new Point(412, 207);
            browseButton.Size = new Size(96, 28);
            browseButton.FlatStyle = FlatStyle.Flat;
            browseButton.FlatAppearance.BorderSize = 1;
            browseButton.FlatAppearance.BorderColor = Bordure;
            browseButton.FlatAppearance.MouseOverBackColor = Color.FromArgb(0xEE, 0xF3, 0xF1);
            browseButton.FlatAppearance.MouseDownBackColor = Bordure;
            browseButton.BackColor = Color.White;
            browseButton.ForeColor = Texte;
            browseButton.Font = new Font("Segoe UI", 9.75f, FontStyle.Regular, GraphicsUnit.Point);
            browseButton.Cursor = Cursors.Hand;
            browseButton.Text = "Parcourir…";
            browseButton.UseVisualStyleBackColor = false;
            browseButton.Click += delegate { BrowseDir(); };
            Controls.Add(browseButton);

            noteLabel = new Label();
            noteLabel.Location = new Point(32, 250);
            noteLabel.Size = new Size(476, 56);
            noteLabel.ForeColor = TexteAttenue;
            noteLabel.Text = "Un dossier non vide reçoit un sous-dossier « Memora Prime ». Si une version est déjà installée, l'installateur demande avant de mettre à jour ou de changer d'emplacement. Tes cours et réglages sont conservés.";
            Controls.Add(noteLabel);

            statusLabel = new Label();
            statusLabel.Location = new Point(32, 162);
            statusLabel.Size = new Size(476, 26);
            statusLabel.Font = new Font("Segoe UI", 10.5f, FontStyle.Bold, GraphicsUnit.Point);
            statusLabel.ForeColor = Texte;
            statusLabel.Text = "Installation en cours…";
            Controls.Add(statusLabel);

            progressBar = new TealProgressBar();
            progressBar.Location = new Point(32, 200);
            progressBar.Size = new Size(476, 12);
            Controls.Add(progressBar);

            percentLabel = new Label();
            percentLabel.Location = new Point(32, 222);
            percentLabel.Size = new Size(476, 22);
            percentLabel.ForeColor = TexteAttenue;
            percentLabel.Text = "0 %";
            Controls.Add(percentLabel);

            launchCheck = new CheckBox();
            launchCheck.Location = new Point(32, 280);
            launchCheck.AutoSize = true;
            launchCheck.Checked = true;
            launchCheck.ForeColor = Texte;
            launchCheck.Text = "Lancer " + Installer.AppName;
            Controls.Add(launchCheck);

            primaryButton = new Button();
            primaryButton.Size = new Size(136, 40);
            primaryButton.Location = new Point(372, 312);
            primaryButton.FlatStyle = FlatStyle.Flat;
            primaryButton.FlatAppearance.BorderSize = 0;
            primaryButton.FlatAppearance.MouseOverBackColor = TealSurvol;
            primaryButton.FlatAppearance.MouseDownBackColor = TealFonce;
            primaryButton.BackColor = Teal;
            primaryButton.ForeColor = Color.White;
            primaryButton.Font = new Font("Segoe UI", 10f, FontStyle.Bold, GraphicsUnit.Point);
            primaryButton.Cursor = Cursors.Hand;
            primaryButton.Text = "Installer";
            primaryButton.UseVisualStyleBackColor = false;
            primaryButton.Click += delegate { OnPrimaryClick(); };
            Controls.Add(primaryButton);

            cancelButton = new Button();
            cancelButton.Size = new Size(110, 40);
            cancelButton.Location = new Point(250, 312);
            cancelButton.FlatStyle = FlatStyle.Flat;
            cancelButton.FlatAppearance.BorderSize = 1;
            cancelButton.FlatAppearance.BorderColor = Bordure;
            cancelButton.FlatAppearance.MouseOverBackColor = Color.FromArgb(0xEE, 0xF3, 0xF1);
            cancelButton.FlatAppearance.MouseDownBackColor = Bordure;
            cancelButton.BackColor = Color.White;
            cancelButton.ForeColor = Texte;
            cancelButton.Font = new Font("Segoe UI", 10f, FontStyle.Regular, GraphicsUnit.Point);
            cancelButton.Cursor = Cursors.Hand;
            cancelButton.Text = "Annuler";
            cancelButton.UseVisualStyleBackColor = false;
            cancelButton.Click += delegate { Close(); };
            Controls.Add(cancelButton);

            FormClosing += OnFormClosing;
        }

        private void ApplyStep()
        {
            bool welcome = step == Step.Welcome;
            bool installing = step == Step.Installing;
            bool done = step == Step.Done;

            headingLabel.Visible = !installing;
            bodyLabel.Visible = welcome || done;
            dirBox.Visible = welcome;
            browseButton.Visible = welcome;
            noteLabel.Visible = welcome;
            statusLabel.Visible = installing;
            progressBar.Visible = installing;
            percentLabel.Visible = installing;
            launchCheck.Visible = done;
            primaryButton.Visible = welcome || done;
            cancelButton.Visible = welcome;
            primaryButton.Enabled = !installing;

            if (welcome)
            {
                headingLabel.Text = "Installer " + Installer.AppName + " sur cet ordinateur";
                bodyLabel.Size = new Size(476, 44);
                bodyLabel.Text = Installer.AppName + " sera installé dans le dossier ci-dessous. Tu peux le modifier ou en choisir un autre.";
                dirBox.Text = installDir;
                dirBox.Select(0, 0);
                primaryButton.Text = "Installer";
                AcceptButton = primaryButton;
            }
            else if (done)
            {
                headingLabel.Text = Installer.AppName + " est installé";
                bodyLabel.Size = new Size(476, 110);
                bodyLabel.Text = "Version " + version + " installée dans :\n" + installDir + "\n\nTes cours, flashcards et réglages sont conservés.";
                primaryButton.Text = "Terminer";
                AcceptButton = primaryButton;
            }
            else
            {
                AcceptButton = null;
                progressBar.Value = 0;
                percentLabel.Text = "0 %";
            }
        }

        private void OnPrimaryClick()
        {
            if (step == Step.Welcome) StartInstall();
            else if (step == Step.Done) Finish();
        }

        private void BrowseDir()
        {
            bool annule;
            string choisi = DossierDialog.Choisir(this, dirBox.Text.Trim(), out annule);
            if (!annule && !string.IsNullOrEmpty(choisi))
            {
                string cible = Installer.DossierCible(choisi);
                dirBox.Text = cible != null ? cible : choisi.TrimEnd('\\');
                dirBox.SelectionStart = dirBox.Text.Length;
            }
        }

        private bool ChoisirAutreEmplacement(ref string cible)
        {
            string actuel = cible;
            bool annule;
            string choisi = DossierDialog.Choisir(this, actuel, out annule);
            if (annule || string.IsNullOrEmpty(choisi)) return false;
            string c = Installer.DossierCible(choisi);
            if (c == null)
            {
                MessageBox.Show(this, "Impossible de créer un dossier d'installation dans :\n" + choisi, Installer.AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return false;
            }
            if (string.Equals(c, actuel, StringComparison.OrdinalIgnoreCase))
            {
                MessageBox.Show(this, "Choisis un emplacement différent de :\n" + actuel, Installer.AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return false;
            }
            cible = c;
            return true;
        }

        // Vérifie la cohérence de version avec la ou les installations déjà présentes et
        // demande l'accord de l'utilisateur avant tout remplacement ou toute copie supplémentaire.
        private bool ConfirmerVersion(ref string cible)
        {
            List<Installer.Installation> installees = Installer.Installations();
            Installer.Installation aCible = Installer.Trouver(installees, cible);

            if (aCible != null)
            {
                int cmp = Installer.ComparerVersions(version, aCible.Version);
                if (cmp > 0) return true; // version plus récente : mise à jour en place dans ce dossier

                if (cmp == 0)
                {
                    int choix = BoiteChoix.Demander(this,
                        "Memora Prime est déjà installé",
                        "La version " + aCible.Version + " est déjà installée dans :\n" + aCible.Dir +
                        "\n\nVeux-tu l'installer à nouveau dans un autre emplacement ?",
                        "Choisir un autre emplacement", "Réinstaller ici", "Annuler");
                    if (choix == 2) return true; // réinstallation explicite dans le même dossier
                    if (choix == 1)
                    {
                        if (!ChoisirAutreEmplacement(ref cible)) return false;
                        return ConfirmerVersion(ref cible);
                    }
                    return false;
                }

                // Version plus ancienne que celle installée ici : jamais de retour en arrière sans accord.
                int choixAncien = BoiteChoix.Demander(this,
                    "Version plus ancienne",
                    "Memora Prime " + aCible.Version + " est déjà installé dans :\n" + aCible.Dir +
                    "\n\nLa version " + version + " de cet installateur est plus ancienne. Veux-tu l'installer dans un autre emplacement (pour garder la version récente), ou remplacer l'installation existante par cette version plus ancienne ?",
                    "Autre emplacement", "Remplacer par cette version", "Annuler");
                if (choixAncien == 2) return true; // remplacement par une version plus ancienne accepté
                if (choixAncien == 1)
                {
                    if (!ChoisirAutreEmplacement(ref cible)) return false;
                    return ConfirmerVersion(ref cible);
                }
                return false;
            }

            // Aucune installation dans ce dossier : on regarde les installations ailleurs.
            Installer.Installation existante = Installer.PlusRecente(installees);
            if (existante == null) return true;

            int cmpAutre = Installer.ComparerVersions(version, existante.Version);
            if (cmpAutre > 0)
            {
                int choix = BoiteChoix.Demander(this,
                    "Mettre à jour ou nouvel emplacement",
                    "Memora Prime " + existante.Version + " est déjà installé dans :\n" + existante.Dir +
                    "\n\nCette version (" + version + ") est plus récente. Veux-tu mettre à jour l'installation existante, ou installer la nouvelle version dans un nouvel emplacement (" + cible + ") ?",
                    "Mettre à jour l'installation existante", "Nouvel emplacement", "Annuler");
                if (choix == 1)
                {
                    cible = existante.Dir;
                    return true;
                }
                if (choix == 2) return true; // nouvel emplacement : l'installation existante est conservée
                return false;
            }

            string etat = cmpAutre == 0
                ? "La même version (" + version + ") est déjà installée"
                : "Une version plus récente (" + existante.Version + ") est déjà installée";
            int choixAutre = BoiteChoix.Demander(this,
                "Memora Prime est déjà installé",
                "Memora Prime " + existante.Version + " est déjà installé dans :\n" + existante.Dir +
                "\n\n" + etat + ". Veux-tu quand même installer cette version dans un autre emplacement (" + cible + ") ?",
                "Autre emplacement", null, "Annuler");
            return choixAutre == 1;
        }

        private void StartInstall()
        {
            string choisi = Installer.NormaliserDossier(dirBox.Text);
            if (!Installer.IsValidInstallDir(choisi))
            {
                MessageBox.Show(this, "Le dossier d'installation est invalide.\nChoisis un dossier différent de la racine d'un lecteur ou d'un dossier système.", Installer.AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                dirBox.Focus();
                dirBox.SelectAll();
                return;
            }
            // Dossier non vide et étranger à Memora Prime : l'installation se fait dans
            // un nouveau sous-dossier « Memora Prime » créé dedans.
            string cible = Installer.DossierCible(choisi);
            if (cible == null)
            {
                MessageBox.Show(this, "Impossible de créer un dossier d'installation dans :\n" + choisi, Installer.AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                dirBox.Focus();
                dirBox.SelectAll();
                return;
            }
            if (!ConfirmerVersion(ref cible)) return;
            if (Installer.IsAppRunning())
            {
                MessageBox.Show(this, Installer.AppName + " est ouvert. Ferme l'application puis relance l'installation pour appliquer la mise à jour.", Installer.AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return;
            }

            installDir = cible;
            dirBox.Text = cible;
            step = Step.Installing;
            ApplyStep();

            Progress<int> progress = new Progress<int>(delegate(int v) { OnProgress(v); });
            Thread t = new Thread(delegate()
            {
                try
                {
                    Installer.DoInstall(installDir, version, progress);
                    BeginInvoke(new Action(delegate { OnInstallDone(); }));
                }
                catch (Exception ex)
                {
                    BeginInvoke(new Action(delegate { OnInstallError(ex); }));
                }
            });
            t.IsBackground = true;
            t.Start();
        }

        private void OnProgress(int v)
        {
            progressBar.Value = v;
            percentLabel.Text = v + " %";
        }

        private void OnInstallDone()
        {
            step = Step.Done;
            ExitCode = 0;
            ApplyStep();
        }

        private void OnInstallError(Exception ex)
        {
            step = Step.Welcome;
            ApplyStep();
            string conseil = "";
            Exception cause = ex;
            while (cause != null)
            {
                if (cause is UnauthorizedAccessException)
                {
                    conseil = "\n\nCe dossier n'est pas modifiable sans droits administrateur. Choisis un dossier dans ta zone personnelle (Documents, ou le dossier par défaut).";
                    break;
                }
                cause = cause.InnerException;
            }
            MessageBox.Show(this, "L'installation a échoué :\n" + ex.Message + conseil, Installer.AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
        }

        private void Finish()
        {
            if (launchCheck.Checked)
            {
                try
                {
                    string exe = Path.Combine(installDir, Installer.AppExeName);
                    ProcessStartInfo psi = new ProcessStartInfo(exe);
                    psi.WorkingDirectory = installDir;
                    psi.UseShellExecute = true;
                    Process.Start(psi);
                }
                catch { }
            }
            Close();
        }

        private void OnFormClosing(object sender, FormClosingEventArgs e)
        {
            if (step == Step.Installing) e.Cancel = true;
        }
    }

    // Boîte de dialogue de choix dans le style de l'installateur.
    // Retour : 1 = bouton principal, 2 = bouton secondaire, 0 = annuler / fermeture.
    internal sealed class BoiteChoix : Form
    {
        private static readonly Color Teal = Color.FromArgb(0x16, 0x6B, 0x5A);
        private static readonly Color TealFonce = Color.FromArgb(0x0E, 0x4F, 0x43);
        private static readonly Color TealSurvol = Color.FromArgb(0x12, 0x58, 0x4A);
        private static readonly Color Fond = Color.FromArgb(0xF7, 0xF8, 0xF6);
        private static readonly Color Texte = Color.FromArgb(0x18, 0x21, 0x1E);
        private static readonly Color Bordure = Color.FromArgb(0xE6, 0xE9, 0xE5);

        private int resultat;

        public static int Demander(IWin32Window owner, string titre, string message, string textePrincipal, string texteSecondaire, string texteAnnuler)
        {
            using (BoiteChoix f = new BoiteChoix(titre, message, textePrincipal, texteSecondaire, texteAnnuler))
            {
                f.ShowDialog(owner);
                return f.resultat;
            }
        }

        private BoiteChoix(string titre, string message, string principal, string secondaire, string annuler)
        {
            Text = titre;
            Font = new Font("Segoe UI", 9.75f, FontStyle.Regular, GraphicsUnit.Point);
            BackColor = Fond;
            FormBorderStyle = FormBorderStyle.FixedDialog;
            MaximizeBox = false;
            MinimizeBox = false;
            ShowInTaskbar = false;
            AutoScaleMode = AutoScaleMode.None;
            StartPosition = FormStartPosition.CenterParent;
            try { Icon = Icon.ExtractAssociatedIcon(Application.ExecutablePath); } catch { }

            int marge = 24;
            int hBouton = 34;

            Button bPrincipal = CreerBouton(principal, false);
            Button bSecondaire = string.IsNullOrEmpty(secondaire) ? null : CreerBouton(secondaire, true);
            Button bAnnuler = string.IsNullOrEmpty(annuler) ? null : CreerBouton(annuler, true);

            int wPrincipal = LargeurBouton(bPrincipal);
            int wSecondaire = bSecondaire != null ? LargeurBouton(bSecondaire) : 0;
            int wAnnuler = bAnnuler != null ? LargeurBouton(bAnnuler) : 0;
            int totalBoutons = wPrincipal + wSecondaire + wAnnuler + (bSecondaire != null ? 8 : 0) + (bAnnuler != null ? 8 : 0);
            int largeur = Math.Max(500, totalBoutons + marge * 2);
            if (largeur > 760) largeur = 760;

            Font fTexte = new Font("Segoe UI", 10f, FontStyle.Regular, GraphicsUnit.Point);
            Size mesure = TextRenderer.MeasureText(message, fTexte, new Size(largeur - marge * 2, int.MaxValue), TextFormatFlags.WordBreak);
            int hTexte = mesure.Height + 8;
            int yTexte = marge - 8;

            Label lbl = new Label();
            lbl.Location = new Point(marge, yTexte);
            lbl.Size = new Size(largeur - marge * 2, hTexte);
            lbl.Font = fTexte;
            lbl.ForeColor = Texte;
            lbl.Text = message;
            Controls.Add(lbl);

            int yBouton = yTexte + hTexte + 16;
            ClientSize = new Size(largeur, yBouton + hBouton + marge - 8);

            // De droite à gauche : principal, secondaire, annuler.
            int xDroite = largeur - marge;
            Placer(bPrincipal, wPrincipal, ref xDroite, yBouton, hBouton);
            bPrincipal.Click += delegate { resultat = 1; Close(); };
            AcceptButton = bPrincipal;
            if (bSecondaire != null)
            {
                Placer(bSecondaire, wSecondaire, ref xDroite, yBouton, hBouton);
                bSecondaire.Click += delegate { resultat = 2; Close(); };
            }
            if (bAnnuler != null)
            {
                Placer(bAnnuler, wAnnuler, ref xDroite, yBouton, hBouton);
                bAnnuler.Click += delegate { resultat = 0; Close(); };
                CancelButton = bAnnuler;
            }
        }

        private static int LargeurBouton(Button b)
        {
            return Math.Max(100, TextRenderer.MeasureText(b.Text, b.Font).Width + 32);
        }

        private static Button CreerBouton(string texte, bool secondaire)
        {
            Button b = new Button();
            b.Text = texte;
            b.Font = new Font("Segoe UI", 9.75f, secondaire ? FontStyle.Regular : FontStyle.Bold, GraphicsUnit.Point);
            b.FlatStyle = FlatStyle.Flat;
            b.Cursor = Cursors.Hand;
            b.UseVisualStyleBackColor = false;
            if (secondaire)
            {
                b.BackColor = Color.White;
                b.ForeColor = Texte;
                b.FlatAppearance.BorderSize = 1;
                b.FlatAppearance.BorderColor = Bordure;
                b.FlatAppearance.MouseOverBackColor = Color.FromArgb(0xEE, 0xF3, 0xF1);
                b.FlatAppearance.MouseDownBackColor = Bordure;
            }
            else
            {
                b.BackColor = Teal;
                b.ForeColor = Color.White;
                b.FlatAppearance.BorderSize = 0;
                b.FlatAppearance.MouseOverBackColor = TealSurvol;
                b.FlatAppearance.MouseDownBackColor = TealFonce;
            }
            return b;
        }

        private void Placer(Button b, int w, ref int xDroite, int y, int h)
        {
            b.Location = new Point(xDroite - w, y);
            b.Size = new Size(w, h);
            Controls.Add(b);
            xDroite -= w + 8;
        }
    }

    // Dialogue « Choisir un dossier » moderne (IFileOpenDialog avec FOS_PICKFOLDERS).
    internal static class DossierDialog
    {
        private const uint FOS_NOCHANGEDIR = 0x00000008;
        private const uint FOS_PICKFOLDERS = 0x00000020;
        private const uint FOS_FORCEFILESYSTEM = 0x00000040;
        private const uint FOS_PATHMUSTEXIST = 0x00000800;
        private const uint SIGDN_FILESYSPATH = 0x80058000;

        [ComImport, Guid("42f85136-db7e-439c-85f1-e4075d135fc8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IFileDialog
        {
            [PreserveSig] int Show(IntPtr parent);
            void SetFileTypes(uint cFileTypes, IntPtr rgFilterSpec);
            void SetFileTypeIndex(uint iFileType);
            void GetFileTypeIndex(out uint piFileType);
            void Advise(IntPtr pfde, out uint pdwCookie);
            void Unadvise(uint dwCookie);
            void SetOptions(uint fos);
            void GetOptions(out uint pfos);
            void SetDefaultFolder(IShellItem psi);
            void SetFolder(IShellItem psi);
            void GetFolder(out IShellItem ppsi);
            void GetCurrentSelection(out IShellItem ppsi);
            void SetFileName([MarshalAs(UnmanagedType.LPWStr)] string pszName);
            void GetFileName([MarshalAs(UnmanagedType.LPWStr)] out string pszName);
            void SetTitle([MarshalAs(UnmanagedType.LPWStr)] string pszTitle);
            void SetOkButtonLabel([MarshalAs(UnmanagedType.LPWStr)] string pszText);
            void SetFileNameLabel([MarshalAs(UnmanagedType.LPWStr)] string pszLabel);
            void GetResult(out IShellItem ppsi);
            void AddPlace(IShellItem psi, int alignment);
            void SetDefaultExtension([MarshalAs(UnmanagedType.LPWStr)] string pszDefaultExtension);
            void Close(int hr);
            void SetClientGuid(ref Guid guid);
            void ClearClientData();
            void SetFilter(IntPtr pFilter);
        }

        [ComImport, Guid("43826D1E-E718-42EE-BC55-A1E261C37BFE"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IShellItem
        {
            void BindToHandler(IntPtr pbc, ref Guid bhid, ref Guid riid, out IntPtr ppv);
            void GetParent(out IShellItem ppsi);
            void GetDisplayName(uint sigdnName, [MarshalAs(UnmanagedType.LPWStr)] out string ppszName);
            void GetAttributes(uint sfgaoMask, out uint psfgaoAttribs);
            void Compare(IShellItem psi, uint hint, out int piOrder);
        }

        [ComImport, Guid("DC1C5A9C-E88A-4dde-A5A1-60F82A20AEF7")]
        private class CoclasseFileOpenDialog
        {
        }

        [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
        private static extern IShellItem SHCreateItemFromParsingName([MarshalAs(UnmanagedType.LPWStr)] string pszPath, IntPtr pbc, ref Guid riid);

        private static string DossierExistant(string depart)
        {
            string d = depart == null ? "" : depart.Trim();
            try
            {
                while (!string.IsNullOrEmpty(d) && !Directory.Exists(d))
                {
                    string parent = Path.GetDirectoryName(d);
                    if (string.IsNullOrEmpty(parent) || parent == d) return "";
                    d = parent;
                }
                return Directory.Exists(d) ? d : "";
            }
            catch { return ""; }
        }

        public static string Choisir(IWin32Window owner, string depart, out bool annule)
        {
            annule = false;
            try
            {
                IFileDialog dlg = (IFileDialog)new CoclasseFileOpenDialog();
                uint opts;
                dlg.GetOptions(out opts);
                dlg.SetOptions(opts | FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST | FOS_NOCHANGEDIR);
                dlg.SetTitle("Choisir le dossier d'installation de Memora Prime");
                dlg.SetOkButtonLabel("Choisir ce dossier");
                try
                {
                    string dossierDepart = DossierExistant(depart);
                    if (!string.IsNullOrEmpty(dossierDepart))
                    {
                        Guid iid = typeof(IShellItem).GUID;
                        IShellItem dossier = SHCreateItemFromParsingName(dossierDepart, IntPtr.Zero, ref iid);
                        if (dossier != null) dlg.SetFolder(dossier);
                    }
                }
                catch { }

                int hr = dlg.Show(owner == null ? IntPtr.Zero : owner.Handle);
                if (hr != 0)
                {
                    annule = true;
                    return null;
                }
                IShellItem res;
                dlg.GetResult(out res);
                if (res == null)
                {
                    annule = true;
                    return null;
                }
                string chemin;
                res.GetDisplayName(SIGDN_FILESYSPATH, out chemin);
                if (string.IsNullOrEmpty(chemin))
                {
                    annule = true;
                    return null;
                }
                return chemin;
            }
            catch
            {
                // Repli : ancien dialogue de dossier si l'API moderne est indisponible.
                annule = false;
                using (FolderBrowserDialog dlg = new FolderBrowserDialog())
                {
                    dlg.Description = "Choisir le dossier d'installation de Memora Prime";
                    dlg.ShowNewFolderButton = true;
                    string dossierDepart = DossierExistant(depart);
                    try { if (!string.IsNullOrEmpty(dossierDepart)) dlg.SelectedPath = dossierDepart; } catch { }
                    if (dlg.ShowDialog(owner) == DialogResult.OK && !string.IsNullOrEmpty(dlg.SelectedPath)) return dlg.SelectedPath;
                    annule = true;
                    return null;
                }
            }
        }
    }

    internal sealed class GradientPanel : Panel
    {
        public GradientPanel()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
        }

        protected override void OnPaintBackground(PaintEventArgs e)
        {
            using (LinearGradientBrush brush = new LinearGradientBrush(
                new Rectangle(0, 0, Math.Max(1, Width), Math.Max(1, Height)),
                Color.FromArgb(0x16, 0x6B, 0x5A),
                Color.FromArgb(0x0E, 0x4F, 0x43),
                LinearGradientMode.Horizontal))
            {
                e.Graphics.FillRectangle(brush, ClientRectangle);
            }
        }
    }

    internal sealed class TealProgressBar : Control
    {
        private int value;

        public int Value
        {
            get { return value; }
            set
            {
                int v = value;
                if (v < 0) v = 0;
                if (v > 100) v = 100;
                if (this.value != v)
                {
                    this.value = v;
                    Invalidate();
                }
            }
        }

        public TealProgressBar()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);
            Height = 12;
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            Rectangle rect = new Rectangle(0, 0, Width - 1, Height - 1);
            if (rect.Width <= 0 || rect.Height <= 0) return;
            int radius = Math.Min(rect.Height, rect.Width) / 2;
            using (GraphicsPath path = RoundedPath(rect, radius))
            using (SolidBrush bg = new SolidBrush(Color.FromArgb(0xE6, 0xF2, 0xEE)))
            {
                g.FillPath(bg, path);
                int fillWidth = (int)Math.Round(rect.Width * (value / 100.0));
                if (fillWidth > 0)
                {
                    g.SetClip(path);
                    using (SolidBrush fg = new SolidBrush(Color.FromArgb(0x16, 0x6B, 0x5A)))
                    {
                        g.FillRectangle(fg, rect.X, rect.Y, fillWidth, rect.Height);
                    }
                    g.ResetClip();
                }
            }
        }

        private static GraphicsPath RoundedPath(Rectangle r, int radius)
        {
            int d = radius * 2;
            GraphicsPath p = new GraphicsPath();
            p.AddArc(r.X, r.Y, d, d, 180, 90);
            p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
            p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
            p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
            p.CloseFigure();
            return p;
        }
    }
}
