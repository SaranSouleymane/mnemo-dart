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
        private const string AppProcessName = "mnemo_app";
        private const string RegApp = @"Software\Memora Prime";
        private const string RegUninstall = @"Software\Microsoft\Windows\CurrentVersion\Uninstall\Memora Prime";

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
                    "Désinstaller " + AppName + " ?\n\nL'application sera retirée de cet ordinateur. Tes cours, flashcards et réglages sont conservés.",
                    "Désinstaller " + AppName,
                    MessageBoxButtons.YesNo,
                    MessageBoxIcon.Question,
                    MessageBoxDefaultButton.Button2);
                if (res != DialogResult.Yes) return 1;
            }

            RemoveShortcuts();
            RemoveRegistry();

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

        private static void RemoveShortcuts()
        {
            try
            {
                string programs = Environment.GetFolderPath(Environment.SpecialFolder.Programs);
                if (!string.IsNullOrEmpty(programs))
                {
                    string folder = Path.Combine(programs, AppName);
                    string lnk = Path.Combine(folder, AppName + ".lnk");
                    if (File.Exists(lnk)) File.Delete(lnk);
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
                    if (File.Exists(lnk)) File.Delete(lnk);
                }
            }
            catch { }
        }

        private static void RemoveRegistry()
        {
            try { Registry.CurrentUser.DeleteSubKeyTree(RegUninstall, false); } catch { }
            try { Registry.CurrentUser.DeleteSubKeyTree(RegApp, false); } catch { }
        }
    }
}
