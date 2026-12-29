# hidden.ps1 for a program that dies without a word: runs it on its own unseen
# desktop, watches it as a debugger does, and writes down where it died.
# pwsh catch_crash.ps1 -Seconds 150 -Log out.log -Crash crash.txt -Exe <godot.exe, not the _console one> -Rest <arguments...>
# The crash file has the fault, the registers, the addresses of known modules
# left on the stack, and whatever Windows says of a broken heap; a minidump is
# laid beside it. Being watched turns the debug heap on: slow (a start takes
# about a minute), but a broken heap is found near where it was broken and not
# minutes later. For the usual speed, set CATCH_FAST=1. Changes no setting of
# the system. The exit code is the program's own.
param([int]$Seconds,[string]$Log,[string]$Crash,[string]$Exe,[Parameter(ValueFromRemainingArguments)][string[]]$Rest)
Add-Type -TypeDefinition @'
using System; using System.IO; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class Catch {
 [StructLayout(LayoutKind.Sequential,CharSet=CharSet.Unicode)] struct SI { public int cb; public string r1; public string desktop; public string title; public int x,y,xs,ys,xc,yc,fill,flags; public short show,r2; public IntPtr r3,i,o,e; }
 [StructLayout(LayoutKind.Sequential)] struct PI { public IntPtr p,t; public int pid,tid; }
 [StructLayout(LayoutKind.Sequential)] struct SA { public int n; public IntPtr d; public int inherit; }
 [DllImport("user32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr CreateDesktopW(string n,IntPtr a,IntPtr b,int f,uint access,IntPtr s);
 [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr h);
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern bool CreateProcessW(string a,StringBuilder c,IntPtr x,IntPtr y,bool inherit,uint f,IntPtr env,string dir,ref SI si,out PI pi);
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode,SetLastError=true)] static extern IntPtr CreateFileW(string n,uint a,uint s,ref SA sa,uint c,uint f,IntPtr t);
 [DllImport("kernel32.dll",SetLastError=true)] static extern bool WaitForDebugEvent(byte[] e,uint ms);
 [DllImport("kernel32.dll")] static extern bool ContinueDebugEvent(int p,int t,uint how);
 [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr h,int c);
 [DllImport("kernel32.dll")] static extern bool CloseHandle(IntPtr h);
 [DllImport("kernel32.dll")] static extern IntPtr OpenThread(uint a,bool i,int id);
 [DllImport("kernel32.dll")] static extern bool GetThreadContext(IntPtr t,IntPtr c);
 [DllImport("kernel32.dll")] static extern bool ReadProcessMemory(IntPtr p,IntPtr a,byte[] b,IntPtr n,out IntPtr got);
 [DllImport("kernel32.dll",CharSet=CharSet.Unicode)] static extern uint GetFinalPathNameByHandleW(IntPtr f,StringBuilder b,uint n,uint fl);
 [DllImport("dbghelp.dll")] static extern bool MiniDumpWriteDump(IntPtr p,int pid,IntPtr f,int type,IntPtr ex,IntPtr u,IntPtr c);
 class Mod { public long b,size; public string n; }
 static List<Mod> mods=new List<Mod>();
 static string Where(long a){ foreach(Mod m in mods) if(a>=m.b && a<m.b+m.size) return m.n+"+0x"+(a-m.b).ToString("x"); return null; }
 static void Add(IntPtr p,long b,IntPtr f){ var sb=new StringBuilder(600); if(f!=IntPtr.Zero) GetFinalPathNameByHandleW(f,sb,600,0); byte[] h=new byte[4096]; IntPtr g; ReadProcessMemory(p,(IntPtr)b,h,(IntPtr)4096,out g); int pe=BitConverter.ToInt32(h,60); long size=(pe>0&&pe<4000)?BitConverter.ToUInt32(h,pe+80):0; mods.Add(new Mod{b=b,size=size,n=Path.GetFileName(sb.ToString())}); }
 static void Tell(IntPtr p,int pid,int tid,int main,byte[] e,string crash,bool second){
  var o=new StringBuilder(); uint code=BitConverter.ToUInt32(e,16); long at=BitConverter.ToInt64(e,32); long i0=BitConverter.ToInt64(e,48),i1=BitConverter.ToInt64(e,56);
  o.AppendLine((second?"SECOND ":"first ")+code.ToString("x")+" at "+at.ToString("x")+" "+Where(at)+" access="+i0+" target="+i1.ToString("x")+" thread="+(tid==main?"MAIN":tid.ToString()));
  IntPtr th=OpenThread(0x1FFFFF,false,tid); IntPtr raw=Marshal.AllocHGlobal(1232+16); IntPtr c=(IntPtr)(((long)raw+15)&~15L); for(int i=0;i<1232;i++) Marshal.WriteByte(c,i,0); Marshal.WriteInt32(c,48,0x10000B);
  if(GetThreadContext(th,c)){ long rsp=Marshal.ReadInt64(c,152); string[] rn={"rax","rcx","rdx","rbx","rsp","rbp","rsi","rdi","r8","r9","r10","r11","r12","r13","r14","r15","rip"}; for(int i=0;i<17;i++) o.Append(rn[i]+"="+Marshal.ReadInt64(c,120+8*i).ToString("x")+" "); o.AppendLine();
   byte[] st=new byte[16384]; IntPtr g; ReadProcessMemory(p,(IntPtr)rsp,st,(IntPtr)st.Length,out g); int said=0; for(int i=0;i+8<=(long)g&&said<70;i+=8){ string w=Where(BitConverter.ToInt64(st,i)); if(w!=null){ o.AppendLine("  +"+i.ToString("x")+" "+w); said++; } } }
  File.AppendAllText(crash,o.ToString());
  if(second){ SA sa=new SA(); sa.n=Marshal.SizeOf(typeof(SA)); IntPtr f=CreateFileW(crash+".dmp",0x40000000,0,ref sa,2,0x80,IntPtr.Zero); MiniDumpWriteDump(p,pid,f,0,IntPtr.Zero,IntPtr.Zero,IntPtr.Zero); CloseHandle(f); } }
 public static int Run(string cmd,string log,string crash,int seconds){
  if(Environment.GetEnvironmentVariable("CATCH_FAST")=="1") Environment.SetEnvironmentVariable("_NO_DEBUG_HEAP","1");
  string name="fishqa"+System.Diagnostics.Process.GetCurrentProcess().Id; IntPtr d=CreateDesktopW(name,IntPtr.Zero,IntPtr.Zero,0,0x10000000,IntPtr.Zero);
  SA sa=new SA(); sa.n=Marshal.SizeOf(typeof(SA)); sa.inherit=1; IntPtr f=CreateFileW(log,0x40000000,3,ref sa,2,0x80,IntPtr.Zero);
  SI si=new SI(); si.cb=Marshal.SizeOf(typeof(SI)); si.desktop=name; si.flags=0x100; si.o=f; si.e=f; PI pi;
  if(!CreateProcessW(null,new StringBuilder(cmd),IntPtr.Zero,IntPtr.Zero,true,0x08000002,IntPtr.Zero,null,ref si,out pi)) throw new Exception("process "+Marshal.GetLastWin32Error());
  int code=-1; DateTime end=DateTime.Now.AddSeconds(seconds); byte[] e=new byte[256]; bool killed=false; int heap=0;
  while(true){ if(!killed&&DateTime.Now>end){ TerminateProcess(pi.p,124); killed=true; }
   if(!WaitForDebugEvent(e,500)) continue; int ev=BitConverter.ToInt32(e,0),pid=BitConverter.ToInt32(e,4),tid=BitConverter.ToInt32(e,8); uint how=0x00010002;
   if(ev==3){ IntPtr h=(IntPtr)BitConverter.ToInt64(e,16); Add(pi.p,BitConverter.ToInt64(e,40),h); if(h!=IntPtr.Zero) CloseHandle(h); }
   else if(ev==6){ IntPtr h=(IntPtr)BitConverter.ToInt64(e,16); Add(pi.p,BitConverter.ToInt64(e,24),h); if(h!=IntPtr.Zero) CloseHandle(h); }
   else if(ev==8){ int n=BitConverter.ToUInt16(e,26); byte[] b=new byte[n]; IntPtr g; ReadProcessMemory(pi.p,(IntPtr)BitConverter.ToInt64(e,16),b,(IntPtr)n,out g); string t=(BitConverter.ToUInt16(e,24)!=0?Encoding.Unicode:Encoding.Default).GetString(b).Trim('\0','\n','\r'); if(t.IndexOf("HEAP")>=0||t.IndexOf("eap block")>=0||t.IndexOf("modified")>=0){ File.AppendAllText(crash,"SAYS "+t+"\n"); heap=6; } }
   else if(ev==1){ if(BitConverter.ToUInt32(e,16)==0x80000003&&heap>0){ heap--; Tell(pi.p,pid,tid,pi.tid,e,crash,false); } uint x=BitConverter.ToUInt32(e,16); bool first=BitConverter.ToInt32(e,168)!=0; if(x==0x80000003||x==0x80000004) how=0x00010002; else { how=0x80010001; if(x==0xC0000005||x==0xC0000374||x==0xC0000409||!first) Tell(pi.p,pid,tid,pi.tid,e,crash,!first); } }
   else if(ev==5){ code=BitConverter.ToInt32(e,16); ContinueDebugEvent(pid,tid,how); break; }
   ContinueDebugEvent(pid,tid,how); }
  CloseHandle(f); CloseDesktop(d); return code; } }
'@
$cmd = (@($Exe) + $Rest | ForEach-Object { '"' + $_ + '"' }) -join ' '
exit [Catch]::Run($cmd, $Log, $Crash, $Seconds)
