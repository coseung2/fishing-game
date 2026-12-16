"""Native Win32 ownership primitives for the one private QA run; no subprocess helpers."""
from __future__ import annotations
import ctypes as C
import ipaddress
from pathlib import Path
import socket
import struct
import subprocess
import sys

U=C.c_uint32
U64=C.c_uint64
H=C.c_void_p
P=C.c_void_p
SZ=C.c_size_t
W=C.c_wchar_p
B=C.c_int32
LOCAL="127.0.0.1"
LOCAL6="::1"
LISTEN,ESTABLISHED=2,5
WAIT_OBJECT,WAIT_TIMEOUT=0,258
IPV4,IPV6=2,23
OWNER_PID_ALL=5
MORE=122
CAP=8*1024*1024


class Halt(Exception):
    pass


def need(value,code):
    if not value: raise Halt(code)
    return value


class Tcp4(C.Structure):
    _fields_=[(x,U) for x in ("state","la","lp","ra","rp","pid")]


class Tcp6(C.Structure):
    _fields_=[("la",C.c_ubyte*16),("ls",U),("lp",U),("ra",C.c_ubyte*16),("rs",U),("rp",U),("state",U),("pid",U)]


def decode_tcp(raw,af):
    t={IPV4:Tcp4,IPV6:Tcp6}.get(af)
    need(t and 4<=len(raw)<=CAP,"socket-table-shape")
    count,=struct.unpack_from("<I",raw)
    stride=C.sizeof(t)
    need(count<=(len(raw)-4)//stride,"socket-table-shape")
    rows=[]
    for i in range(count):
        a=t.from_buffer_copy(raw,4+i*stride)
        if af==IPV4:
            l=str(ipaddress.IPv4Address(struct.pack("<I",a.la)))
            r=str(ipaddress.IPv4Address(struct.pack("<I",a.ra)))
        else:
            l=str(ipaddress.IPv6Address(bytes(a.la)));r=str(ipaddress.IPv6Address(bytes(a.ra)))
            if a.ls:l+="%"+str(a.ls)
            if a.rs:r+="%"+str(a.rs)
        rows.append((a.state,l,socket.ntohs(a.lp&65535),r,socket.ntohs(a.rp&65535),a.pid))
    return tuple(rows)


def listener(rows,pid,port=None,dual=False):
    own=[r for r in rows if r[0]==LISTEN and r[5]==pid]
    need(all(r[1]==LOCAL or (dual and r[1]==LOCAL6) for r in own),"listener-address")
    v4=[r for r in own if r[1]==LOCAL]
    if not v4 and port is None and len(own)<=1:return None
    need(len(v4)==1,"listener-ambiguous")
    chosen=v4[0][2]
    need(0<chosen<65536 and (port is None or chosen==port),"listener-port-changed")
    here=[r for r in rows if r[0]==LISTEN and r[2]==chosen]
    need(len(own)==len(here) and all(r[5]==pid for r in here) and
         (len(here)==1 or (dual and len(here)==2 and {r[1] for r in here}=={LOCAL,LOCAL6})),
         "listener-competing-or-wildcard")
    return chosen


def established(rows,server,port,client,ephemeral):
    peer=(ESTABLISHED,LOCAL,port,LOCAL,ephemeral,server)
    local=(ESTABLISHED,LOCAL,ephemeral,LOCAL,port,client)
    a=[r for r in rows if r[:5]==peer[:5]]
    b=[r for r in rows if r[:5]==local[:5]]
    if not a or not b:return False
    need(a==[peer] and b==[local],"socket-four-tuple-owner")
    return True


class Startup(C.Structure):
    _fields_=[("cb",U),("reserved",W),("desktop",W),("title",W),*((x,U) for x in
      ("x","y","xsize","ysize","xchars","ychars","fill","flags")),
      ("show",C.c_uint16),("reserved2Len",C.c_uint16),("reserved2",P),("stdin",H),("stdout",H),("stderr",H)]


class StartupEx(C.Structure):
    _fields_=[("si",Startup),("attrs",P)]


class ProcInfo(C.Structure):
    _fields_=[("process",H),("thread",H),("pid",U),("tid",U)]


class BasicJob(C.Structure):
    _fields_=[("process_time",C.c_int64),("job_time",C.c_int64),("flags",U),("minws",SZ),("maxws",SZ),
              ("limit",U),("affinity",SZ),("priority",U),("sched",U)]


class JobLimits(C.Structure):
    _fields_=[("basic",BasicJob),("io",U64*6),("processmem",SZ),("jobmem",SZ),("peakprocess",SZ),("peakjob",SZ)]


class Host:
    def __init__(self):
        need(sys.platform=="win32" and C.sizeof(P)==8,"host-not-win64")
        need((C.sizeof(StartupEx),C.sizeof(JobLimits),C.sizeof(Tcp4),C.sizeof(Tcp6))==(112,144,24,56),"native-abi")
        def bind(dll,name,ret,*args):
            f=getattr(dll,name);f.restype=ret;f.argtypes=args;setattr(self,name,f)
        k=C.WinDLL("kernel32",use_last_error=True)
        bind(k,"CreateJobObjectW",H,P,W)
        bind(k,"SetInformationJobObject",B,H,C.c_int,P,U)
        bind(k,"InitializeProcThreadAttributeList",B,P,U,U,C.POINTER(SZ))
        bind(k,"UpdateProcThreadAttribute",B,P,U,SZ,P,SZ,P,P)
        bind(k,"DeleteProcThreadAttributeList",None,P)
        bind(k,"CreateProcessW",B,W,W,P,P,B,U,P,W,P,C.POINTER(ProcInfo))
        bind(k,"IsProcessInJob",B,H,H,C.POINTER(B))
        bind(k,"ResumeThread",U,H)
        bind(k,"TerminateJobObject",B,H,U)
        bind(k,"TerminateProcess",B,H,U)
        bind(k,"WaitForSingleObject",U,H,U)
        bind(k,"CloseHandle",B,H)
        bind(k,"GetProcessId",U,H)
        bind(k,"GetCurrentProcess",H)
        bind(k,"QueryFullProcessImageNameW",B,H,U,W,C.POINTER(U))
        bind(k,"GetProcessTimes",B,H,C.POINTER(U64),C.POINTER(U64),C.POINTER(U64),C.POINTER(U64))
        a=C.WinDLL("advapi32",use_last_error=True)
        bind(a,"OpenProcessToken",B,H,U,C.POINTER(H))
        bind(a,"GetTokenInformation",B,H,U,P,U,C.POINTER(U))
        bind(a,"GetLengthSid",U,P)
        bind(a,"IsValidSid",B,P)
        ip=C.WinDLL("iphlpapi",use_last_error=True)
        bind(ip,"GetExtendedTcpTable",U,P,C.POINTER(U),B,U,U,U)
        v=C.WinDLL("version",use_last_error=True)
        bind(v,"GetFileVersionInfoSizeW",U,W,C.POINTER(U))
        bind(v,"GetFileVersionInfoW",B,W,U,U,P)
        bind(v,"VerQueryValueW",B,P,W,C.POINTER(P),C.POINTER(U))
        self.sid=self.token(self.GetCurrentProcess())

    def tcp(self):
        rows=[]
        for af in (IPV4,IPV6):
            capacity=U(0)
            need(self.GetExtendedTcpTable(None,C.byref(capacity),False,af,OWNER_PID_ALL,0)==MORE,"socket-table")
            for _ in range(4):
                need(4<=capacity.value<=CAP,"socket-table-shape")
                size=capacity.value
                raw=C.create_string_buffer(size)
                why=self.GetExtendedTcpTable(raw,C.byref(capacity),False,af,OWNER_PID_ALL,0)
                if why==MORE:continue
                need(why==0,"socket-table")
                rows.extend(decode_tcp(raw.raw,af))
                break
            else: raise Halt("socket-table-race")
        return tuple(rows)

    def version(self,path):
        zero=U()
        s=self.GetFileVersionInfoSizeW(str(path),C.byref(zero))
        need(1<=s<=1024*1024,"pe-version-resource")
        raw=C.create_string_buffer(s); buf=P(); n=U()
        need(self.GetFileVersionInfoW(str(path),0,s,raw) and
            self.VerQueryValueW(raw,"\\",C.byref(buf),C.byref(n)) and n.value==52,"pe-version-resource")
        fields=(U*13).from_address(buf.value)
        need(fields[0]==0xFEEF04BD,"pe-version-resource")
        ver=lambda hi,lo:(hi>>16,hi&65535,lo>>16,lo&65535)
        return ver(fields[2],fields[3]),ver(fields[4],fields[5])

    def token(self,proc):
        token=H()
        need(self.OpenProcessToken(proc,8,C.byref(token)),"process-owner")
        try:
            n=U()
            self.GetTokenInformation(token,1,None,0,C.byref(n))
            need(8<=n.value<=1024,"process-owner")
            raw=C.create_string_buffer(n.value)
            need(self.GetTokenInformation(token,1,raw,n.value,C.byref(n)),"process-owner")
            sid=C.cast(raw,C.POINTER(P))[0]
            need(sid and self.IsValidSid(sid),"process-owner")
            size=self.GetLengthSid(sid)
            need(8<=size<=68,"process-owner")
            return C.string_at(sid,size)
        finally:
            self.CloseHandle(token)

    def created(self,p):
        t=[U64() for _ in range(4)]
        need(self.GetProcessTimes(p,*(C.byref(x) for x in t)) and t[0].value>0,"process-lifetime")
        return t[0].value

    def image(self,p):
        n=U(32768); raw=C.create_unicode_buffer(n.value)
        need(self.QueryFullProcessImageNameW(p,0,raw,C.byref(n)) and n.value>0,"process-image")
        return Path(raw.value)


class Owned:
    def __init__(self,api,exe,args,cwd,env):
        self.api,self.exe=api,exe
        self.job=self.proc=self.thread=None
        self.pid=None
        self.created=None
        try:
            self.job=need(api.CreateJobObjectW(None,None),"job-create")
            limits=JobLimits();limits.basic.flags=0x2000 # kill on last close, no breakaway
            need(api.SetInformationJobObject(self.job,9,C.byref(limits),C.sizeof(limits)),"job-limits")
            cap=SZ(0)
            api.InitializeProcThreadAttributeList(None,1,0,C.byref(cap))
            need(0<cap.value<65536,"job-attribute")
            raw=C.create_string_buffer(cap.value)
            need(api.InitializeProcThreadAttributeList(raw,1,0,C.byref(cap)),"job-attribute")
            try:
                job=H(self.job)
                # PROC_THREAD_ATTRIBUTE_JOB_LIST. The child enters this job at creation.
                need(api.UpdateProcThreadAttribute(raw,0,0x0002000D,C.byref(job),C.sizeof(job),None,None),
                     "job-attribute")
                si=StartupEx();si.si.cb=C.sizeof(si);si.si.flags=1;si.si.show=0
                si.attrs=C.cast(raw,P)
                envblock=C.create_unicode_buffer("\0".join(k+"="+env[k] for k in sorted(env,key=str.casefold))+"\0")
                cmd=C.create_unicode_buffer(subprocess.list2cmdline([str(exe),*args]))
                pi=ProcInfo()
                flags=0x00080000 | 0x00000400 | 0x00000004 | 0x08000000
                need(api.CreateProcessW(str(exe),cmd,None,None,False,flags,envblock,str(cwd),C.byref(si),C.byref(pi)),
                     "process-create-or-nested-job")
                self.proc,self.thread,self.pid=pi.process,pi.thread,pi.pid
            finally:
                api.DeleteProcThreadAttributeList(raw)
            self.created=api.created(self.proc)
            self.live()
            need(api.ResumeThread(self.thread)==1,"process-resume")
            api.CloseHandle(self.thread);self.thread=None
        except BaseException:
            self.close()
            raise

    def live(self):
        a=self.api
        member=B()
        need(self.proc and a.WaitForSingleObject(self.proc,0)==WAIT_TIMEOUT and
             a.GetProcessId(self.proc)==self.pid and a.created(self.proc)==self.created,"process-lifetime")
        need(a.IsProcessInJob(self.proc,self.job,C.byref(member)) and member.value,"process-uncontained")
        need(a.image(self.proc)==self.exe and a.token(self.proc)==a.sid,"process-image-or-owner")

    def close(self):
        a=self.api
        if self.thread:
            # Not resumed or already contained; use handle, never process name or arbitrary PID.
            if self.proc:a.TerminateProcess(self.proc,70)
            a.CloseHandle(self.thread);self.thread=None
        if self.job:
            a.TerminateJobObject(self.job,70);a.CloseHandle(self.job);self.job=None
        if self.proc:
            ok=a.WaitForSingleObject(self.proc,3500)==WAIT_OBJECT
            a.CloseHandle(self.proc);self.proc=None
            need(ok,"owned-process-cleanup-incomplete")

    def __enter__(self):return self
    def __exit__(self,*exc):self.close()
