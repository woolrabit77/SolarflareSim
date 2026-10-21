/* Runs the pinned scientific executables in an isolated job directory.
 * This adapter handles processes/files only; it changes no MHD equations. */
#ifndef UNICODE
#define UNICODE
#endif
#ifndef _UNICODE
#define _UNICODE
#endif
#include <windows.h>
#include <stdio.h>
#include <wchar.h>
#include <stdlib.h>

static wchar_t job_dir[32768];
static HANDLE process_group;

static int path(wchar_t *out, const wchar_t *name) {
    return swprintf(out,32768,L"%ls\\%ls",job_dir,name)>0;
}
static int exists(const wchar_t *name) {
    wchar_t p[32768];path(p,name);
    return GetFileAttributesW(p)!=INVALID_FILE_ATTRIBUTES;
}
static void publish(const char *state, int code, int frames) {
    wchar_t p[32768],target[32768];path(p,L"status.json.part");path(target,L"status.json");
    FILE *f=_wfopen(p,L"wb");
    if(!f)return;
    fprintf(f,"{\"state\":\"%s\",\"exit_code\":%d,\"frames\":%d}",state,code,frames);
    fclose(f);MoveFileExW(p,target,MOVEFILE_REPLACE_EXISTING|MOVEFILE_WRITE_THROUGH);
}
static int run(const wchar_t *exe, const wchar_t *cwd,
               const wchar_t *input, const wchar_t *log, int frames) {
    if(exists(L"cancel.request")){publish("cancelled",125,frames);return 125;}
    SECURITY_ATTRIBUTES security={sizeof(security),NULL,TRUE};
    HANDLE output=CreateFileW(log,GENERIC_WRITE,FILE_SHARE_READ,&security,CREATE_ALWAYS,FILE_ATTRIBUTE_NORMAL,NULL);
    HANDLE in=CreateFileW(input?input:L"NUL",GENERIC_READ,FILE_SHARE_READ,&security,OPEN_EXISTING,FILE_ATTRIBUTE_NORMAL,NULL);
    if(output==INVALID_HANDLE_VALUE||in==INVALID_HANDLE_VALUE){
        if(output!=INVALID_HANDLE_VALUE)CloseHandle(output);
        if(in!=INVALID_HANDLE_VALUE)CloseHandle(in);
        return 1001;
    }
    wchar_t command[32768];swprintf(command,32768,L"\"%ls\"",exe);
    STARTUPINFOW startup={0};startup.cb=sizeof(startup);
    startup.dwFlags=STARTF_USESTDHANDLES|STARTF_USESHOWWINDOW;startup.wShowWindow=SW_HIDE;
    startup.hStdInput=in;startup.hStdOutput=output;startup.hStdError=output;
    PROCESS_INFORMATION process={0};
    BOOL created=CreateProcessW(exe,command,NULL,NULL,TRUE,CREATE_NO_WINDOW|CREATE_SUSPENDED,NULL,cwd,&startup,&process);
    CloseHandle(in);CloseHandle(output);
    if(!created)return 1002;
    if(!AssignProcessToJobObject(process_group,process.hProcess)){
        TerminateProcess(process.hProcess,1003);CloseHandle(process.hThread);CloseHandle(process.hProcess);return 1003;
    }
    ResumeThread(process.hThread);CloseHandle(process.hThread);
    while(WaitForSingleObject(process.hProcess,250)==WAIT_TIMEOUT){
        if(exists(L"cancel.request")){
            TerminateProcess(process.hProcess,125);WaitForSingleObject(process.hProcess,5000);
            CloseHandle(process.hProcess);publish("cancelled",125,frames);return 125;
        }
    }
    DWORD result;GetExitCodeProcess(process.hProcess,&result);CloseHandle(process.hProcess);
    if(exists(L"cancel.request")){publish("cancelled",125,frames);return 125;}
    return (int)result;
}
int wmain(int argc,wchar_t **argv){
    if(argc!=4)return 64; /* job directory, solver executable, postprocessor */
    if(!GetFullPathNameW(argv[1],32768,job_dir,NULL))return 65;
    SYSTEM_INFO system;GetSystemInfo(&system);
    unsigned int threads=system.dwNumberOfProcessors/2;
    if(threads<1)threads=1;if(threads>4)threads=4;
    wchar_t count[16];swprintf(count,16,L"%u",threads);
    SetEnvironmentVariableW(L"OMP_NUM_THREADS",count);
    SetEnvironmentVariableW(L"OMP_WAIT_POLICY",L"PASSIVE");
    SetEnvironmentVariableW(L"OMP_STACKSIZE",L"16M");
    process_group=CreateJobObjectW(NULL,NULL);
    JOBOBJECT_EXTENDED_LIMIT_INFORMATION limits={0};
    limits.BasicLimitInformation.LimitFlags=JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE;
    if(!process_group||!SetInformationJobObject(process_group,JobObjectExtendedLimitInformation,&limits,sizeof(limits)))return 66;
    publish("solving",0,0);
    wchar_t log[32768];path(log,L"solver.log");
    int result=run(argv[2],job_dir,NULL,log,0);
    if(result==125){CloseHandle(process_group);return result;}
    if(result||!exists(L"BATSRUS.DONE")){
        publish("failed",result?result:1004,0);CloseHandle(process_group);return 1;
    }
    publish("converting",0,0);
    wchar_t pattern[32768],directory[32768];path(directory,L"GM\\IO2");path(pattern,L"GM\\IO2\\cut*_t*.h");
    WIN32_FIND_DATAW item;HANDLE search=FindFirstFileW(pattern,&item);int frames=0;
    if(search!=INVALID_HANDLE_VALUE){
        do{
            wchar_t input[32768],out[32768];
            swprintf(input,32768,L"%ls\\%ls",directory,item.cFileName);
            swprintf(log,32768,L"%ls\\%ls.post.log",directory,item.cFileName);
            result=run(argv[3],directory,input,log,frames);
            swprintf(out,32768,L"%ls\\%ls",directory,item.cFileName);out[wcslen(out)-1]=0;wcscat(out,L"out");
            if(result==125)break;
            if(result||GetFileAttributesW(out)==INVALID_FILE_ATTRIBUTES){result=1005;break;}
            frames++;publish("converting",0,frames);
        }while(FindNextFileW(search,&item));
        FindClose(search);
    }
    if(result!=125)publish(result||!frames?"failed":"complete",result,frames);
    CloseHandle(process_group);return result||!frames?1:0;
}
