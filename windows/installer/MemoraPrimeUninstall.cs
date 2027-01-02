using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;
using System.Windows.Forms;
using Microsoft.Win32;

[assembly: AssemblyTitle("Désinstalleur de Memora Prime")]
[assembly: AssemblyDescription("Désinstalleur de Memora Prime")]
[assembly: AssemblyCompany("Memora Prime")]
[assembly: AssemblyProduct("Memora Prime")]
[assembly: AssemblyCopyright("Memora Prime")]
[assembly: System.Runtime.InteropServices.ComVisible(false)]

namespace MemoraPrimeUninstall
{
    internal static class Program
    {
        private const string AppName = "Memora Prime";
        private const string AppExeName = "mnemo_app.exe";
        private const string AppProcessName = "mnemo_app";
        private const string RegApp = @"Software\Memora Prime";
        private const string RegInstallations = @"Software\Memora Prime\Installations";
        private const string RegUninstallBase = @"Software\Microsoft\Windows\CurrentVersion\Uninstall";

        [STAThread]
        private static int Main(string[] args)
        {
            bool silent = false;
            foreach (string raw in args)
            {
                string a = raw.Trim();
                if (a.Equals("/S", StringComparison.OrdinalIgnoreCase)
                    || a.Equals("/silent", StringComparison.OrdinalIgnoreCase)
                    || a.Equals("--silent", StringComparison.OrdinalIgnoreCase))
                {
                    silent = true;
                }
            }

            Application.EnableVisualStyles();
            Application.SetCompatibleTextRenderingDefault(false);

            string dir = FindInstallDir();
            if (dir == null)
            {
                if (!silent)
                    MessageBox.Show("Le dossier d'installation de " + AppName + " est introuvable.", "Désinstaller " + AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }

            if (IsAppRunning())
            {
                if (!silent)
                    MessageBox.Show(AppName + " est ouvert. Ferme l'application puis relance la désinstallation.", "Désinstaller " + AppName, MessageBoxButtons.OK, MessageBoxIcon.Warning);
                return 2;
            }

            if (!silent)
            {
                DialogResult res = MessageBox.Show(
                    "Désinstaller " + AppName + " ?\n\nL'application installée dans :\n" + dir + "\n\nsera retirée de cet ordinateur. Tes cours, flashcards et réglages sont conservés.",
                    "Désinstaller " + AppName,
                    MessageBoxButtons.YesNo,
                    MessageBoxIcon.Question,
                    MessageBoxDefaultButton.Button2);
                if (res != DialogResult.Yes) return 1;
            }

            // Une autre installation (dans un autre dossier) est conservée : on ne retire que
            // ce qui appartient à ce dossier-ci, et les raccourcis sont repointés vers elle.
            string restante = AutreInstallation(dir);
            bool raccourcisVersMoi = RemoveShortcuts(dir);
            RemoveRegistry(dir, restante);
            if (!string.IsNullOrEmpty(restante) && raccourcisVersMoi) CreateShortcuts(restante);

            // Le dossier d'installation contient le désinstalleur en cours d'exécution :
            // cmd.exe le supprime après la sortie du processus. Le dossier de données
            // (%APPDATA%\com.souleymane\Memora Prime) n'est jamais touché.
            string cleanup = dir.TrimEnd('\\');
            try
            {
                ProcessStartInfo psi = new ProcessStartInfo("cmd.exe", "/c ping -n 2 127.0.0.1 >nul & rmdir /s /q \"" + cleanup + "\"");
                psi.CreateNoWindow = true;
                psi.UseShellExecute = false;
                psi.WorkingDirectory = Path.GetTempPath();
                Process.Start(psi);
            }
            catch (Exception ex)
            {
                if (!silent)
                    MessageBox.Show("La désinstallation a échoué :\n" + ex.Message, "Désinstaller " + AppName, MessageBoxButtons.OK, MessageBoxIcon.Error);
                return 1;
            }
            return 0;
        }

        private static string FindInstallDir()
        {
            try
            {
                string exeDir = Path.GetDirectoryName(Application.ExecutablePath);
                if (IsSafeInstallDir(exeDir)) return Path.GetFullPath(exeDir).TrimEnd('\\');
            }
            catch { }
            try
            {
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(RegApp))
                {
                    if (k != null)
                    {
                        string reg = k.GetValue("InstallDir") as string;
                        if (IsSafeInstallDir(reg)) return Path.GetFullPath(reg).TrimEnd('\\');
                    }
                }
            }
            catch { }
            return null;
        }

        // L'installation peut se trouver dans un dossier choisi librement : on refuse
        // seulement la racine d'un lecteur (le dossier courant du désinstalleur est supprimé).
        private static bool IsSafeInstallDir(string dir)
        {
            if (string.IsNullOrEmpty(dir)) return false;
            string full;
            try { full = Path.GetFullPath(dir).TrimEnd('\\'); } catch { return false; }
            string root = Path.GetPathRoot(full);
            if (string.IsNullOrEmpty(root)) return false;
            if (string.Equals(full, root.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase)) return false;
            string leaf = Path.GetFileName(full);
            if (string.IsNullOrEmpty(leaf)) return false;
            return true;
        }

        private static bool IsAppRunning()
        {
            Process[] procs = Process.GetProcessesByName(AppProcessName);
            bool running = procs.Length > 0;
            foreach (Process p in procs)
            {
                try { p.Dispose(); } catch { }
            }
            return running;
        }

        private static string Normaliser(string dir)
        {
            if (string.IsNullOrEmpty(dir)) return "";
            try
            {
                string full = Path.GetFullPath(dir.Trim().Trim('"'));
                if (string.Equals(full, Path.GetPathRoot(full), StringComparison.OrdinalIgnoreCase)) return full;
                return full.TrimEnd('\\');
            }
            catch { return dir.Trim(); }
        }

        private static string VersionDuDossier(string dir)
        {
            try
            {
                string exe = Path.Combine(dir, AppExeName);
                if (File.Exists(exe))
                {
                    string v = FileVersionInfo.GetVersionInfo(exe).ProductVersion;
                    if (!string.IsNullOrEmpty(v))
                    {
                        int plus = v.IndexOf('+');
                        if (plus >= 0) v = v.Substring(0, plus);
                        return v.Trim();
                    }
                }
            }
            catch { }
            return "";
        }

        private static string CleInstallation(string dir)
        {
            string n = Normaliser(dir).ToLowerInvariant();
            ulong h = 14695981039346656037UL;
            foreach (char c in n)
            {
                h ^= c;
                h *= 1099511628211UL;
            }
            return h.ToString("x16");
        }

        // Dossier d'une autre installation Memora Prime encore présente sur le disque, s'il y en a une.
        private static string AutreInstallation(string dir)
        {
            try
            {
                using (RegistryKey r = Registry.CurrentUser.OpenSubKey(RegInstallations))
                {
                    if (r == null) return null;
                    foreach (string nom in r.GetSubKeyNames())
                    {
                        using (RegistryKey k = r.OpenSubKey(nom))
                        {
                            if (k == null) continue;
                            string d = Normaliser(k.GetValue("InstallDir") as string);
                            if (string.IsNullOrEmpty(d) || string.Equals(d, dir, StringComparison.OrdinalIgnoreCase)) continue;
                            if (!Directory.Exists(d)) continue;
                            if (!File.Exists(Path.Combine(d, "uninstall.exe")) && !File.Exists(Path.Combine(d, AppExeName))) continue;
                            return d;
                        }
                    }
                }
            }
            catch { }
            return null;
        }

        private static bool RemoveShortcuts(string dir)
        {
            bool supprime = false;
            string exe;
            try { exe = Path.GetFullPath(Path.Combine(dir, AppExeName)); } catch { return false; }
            try
            {
                string programs = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
                if (!string.IsNullOrEmpty(programs))
                {
                    string folder = Path.Combine(programs, AppName);
                    string lnk = Path.Combine(folder, AppName + ".lnk");
                    if (File.Exists(lnk) && PointeVers(lnk, exe))
                    {
                        File.Delete(lnk);
                        supprime = true;
                    }
                    if (Directory.Exists(folder) && Directory.GetFileSystemEntries(folder).Length == 0) Directory.Delete(folder);
                }
            }
            catch { }
            try
            {
                string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                if (!string.IsNullOrEmpty(desktop))
                {
                    string lnk = Path.Combine(desktop, AppName + ".lnk");
                    if (File.Exists(lnk) && PointeVers(lnk, exe))
                    {
                        File.Delete(lnk);
                        supprime = true;
                    }
                }
            }
            catch { }
            return supprime;
        }

        private static bool PointeVers(string lnk, string exe)
        {
            try
            {
                Type shellType = Type.GetTypeFromProgID("WScript.Shell");
                if (shellType == null) return false;
                object shell = Activator.CreateInstance(shellType);
                object sc = shellType.InvokeMember("CreateShortcut", BindingFlags.InvokeMethod, null, shell, new object[] { lnk });
                object cible = sc.GetType().InvokeMember("TargetPath", BindingFlags.GetProperty, null, sc, null);
                string t = cible as string;
                if (string.IsNullOrEmpty(t)) return false;
                return string.Equals(Path.GetFullPath(t), exe, StringComparison.OrdinalIgnoreCase);
            }
            catch { return false; }
        }

        private static void CreateShortcuts(string dir)
        {
            string exe = Path.Combine(dir, AppExeName);
            try
            {
                string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Programs), AppName);
                Directory.CreateDirectory(folder);
                CreateShortcut(Path.Combine(folder, AppName + ".lnk"), exe, dir);
            }
            catch { }
            try
            {
                string desktop = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
                if (!string.IsNullOrEmpty(desktop))
                    CreateShortcut(Path.Combine(desktop, AppName + ".lnk"), exe, dir);
            }
            catch { }
        }

        private static void CreateShortcut(string lnkPath, string targetPath, string workDir)
        {
            try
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
            catch { }
        }

        private static void RemoveRegistry(string dir, string restante)
        {
            // Entrées « Applications installées » qui pointent vers ce dossier.
            try
            {
                using (RegistryKey u = Registry.CurrentUser.OpenSubKey(RegUninstallBase, true))
                {
                    if (u != null)
                    {
                        foreach (string nom in u.GetSubKeyNames())
                        {
                            if (!nom.StartsWith(AppName, StringComparison.OrdinalIgnoreCase)) continue;
                            bool correspond = false;
                            try
                            {
                                using (RegistryKey k = u.OpenSubKey(nom))
                                {
                                    if (k != null)
                                    {
                                        string loc = Normaliser(k.GetValue("InstallLocation") as string);
                                        correspond = string.Equals(loc, dir, StringComparison.OrdinalIgnoreCase);
                                    }
                                }
                            }
                            catch { }
                            if (correspond)
                            {
                                try { u.DeleteSubKeyTree(nom, false); } catch { }
                            }
                        }
                    }
                }
            }
            catch { }

            // Liste des installations : retire l'entrée de ce dossier.
            try
            {
                using (RegistryKey r = Registry.CurrentUser.OpenSubKey(RegInstallations, true))
                {
                    if (r != null)
                    {
                        try { r.DeleteSubKeyTree(CleInstallation(dir), false); } catch { }
                    }
                }
            }
            catch { }

            // Clé historique : pointée vers une autre installation restante, ou supprimée.
            try
            {
                using (RegistryKey k = Registry.CurrentUser.OpenSubKey(RegApp, true))
                {
                    if (k != null)
                    {
                        if (string.IsNullOrEmpty(restante))
                        {
                            try { Registry.CurrentUser.DeleteSubKeyTree(RegApp, false); } catch { }
                        }
                        else
                        {
                            string legacy = Normaliser(k.GetValue("InstallDir") as string);
                            if (string.Equals(legacy, dir, StringComparison.OrdinalIgnoreCase))
                            {
                                k.SetValue("InstallDir", restante);
                                k.SetValue("Version", VersionDuDossier(restante));
                            }
                        }
                    }
                }
            }
            catch { }
        }
    }
}
