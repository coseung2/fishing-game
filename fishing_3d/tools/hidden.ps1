# Run a windowed program on its own invisible desktop: no focus, no mouse, nothing on screen.
# pwsh hidden.ps1 <timeout seconds> <log file> <exe> <arguments...>
param([int]$Seconds,[string]$Log,[string]$Exe,[Parameter(ValueFromRemainingArguments)][string[]]$Rest)
Add-Type -TypeDefinition @'
using System; using System.Text; using System.Runtime.InteropServices;
public static class Hidden {
 [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)] struct SI { public int cb; public string r1; public string desktop; public string title; public int x,y,xs,ys,xc,yc,fill,flags; public short show,r2; public IntPtr r3,i,o,e; }
 [StructLayout(LayoutKind.Sequential)] struct PI { public IntPtr p,t; public int pid,tid; }
 [StructLayout(LayoutKind.Sequential)] struct SA { public int n; public IntPtr d; public int inherit; }
 [DllImport("user32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr CreateDesktopW(string n,IntPtr a,IntPtr b,int f,uint access,IntPtr s);
 [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr h);
 [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool CreateProcessW(string a,StringBuilder c,IntPtr x,IntPtr y,bool inherit,uint f,IntPtr env,string dir,ref SI si,out PI pi);
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr CreateFileW(string n,uint a,uint s,ref SA sa,uint c,uint f,IntPtr t);
 [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h,uint ms);
 [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h,out int c);
 [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr h,int c);
 [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
 public static int Run(string cmd,string log,int seconds){
  string name="fishqa"+System.Diagnostics.Process.GetCurrentProcess().Id;
  IntPtr d=CreateDesktopW(name,IntPtr.Zero,IntPtr.Zero,0,0x10000000,IntPtr.Zero); if(d==IntPtr.Zero) throw new Exception("desktop "+Marshal.GetLastWin32Error());
  SA sa=new SA(); sa.n=Marshal.SizeOf(typeof(SA)); sa.inherit=1;
  IntPtr f=CreateFileW(log,0x40000000,3,ref sa,2,0x80,IntPtr.Zero);
  SI si=new SI(); si.cb=Marshal.SizeOf(typeof(SI)); si.desktop=name; si.flags=0x100; si.o=f; si.e=f; PI pi;
  if(!CreateProcessW(null,new StringBuilder(cmd),IntPtr.Zero,IntPtr.Zero,true,0x08000000,IntPtr.Zero,null,ref si,out pi)) throw new Exception("process "+Marshal.GetLastWin32Error());
  int code=-1; if(WaitForSingleObject(pi.p,(uint)seconds*1000)!=0) TerminateProcess(pi.p,124); WaitForSingleObject(pi.p,5000); GetExitCodeProcess(pi.p,out code);
  CloseHandle(pi.p); CloseHandle(pi.t); CloseHandle(f); CloseDesktop(d); return code; } }
'@
$cmd = (@($Exe) + $Rest | ForEach-Object { '"' + $_ + '"' }) -join ' '
exit [Hidden]::Run($cmd, $Log, $Seconds)
