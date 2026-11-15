#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "gdextension_interface.h"
#include "kernel_model.h"
#include "kernel_source.h"
#include "batch_kernel.h"

/* CUDA Driver/NVRTC are loaded dynamically: rendering stays in Compatibility.
 * A single protected context is shared by isolated numerical workers. */
typedef unsigned long long DevicePtr;
typedef void* Ctx;typedef void* Module;typedef void* Function;typedef void* Program;
#define CUDA_FN(name,args) static int (__stdcall *name) args
CUDA_FN(cuInit,(unsigned));CUDA_FN(cuDeviceGet,(int*,int));CUDA_FN(cuDeviceGetAttribute,(int*,int,int));
CUDA_FN(cuCtxCreate_v2,(Ctx*,unsigned,int));CUDA_FN(cuCtxSetCurrent,(Ctx));CUDA_FN(cuCtxDestroy_v2,(Ctx));
CUDA_FN(cuModuleLoadData,(Module*,const void*));CUDA_FN(cuModuleGetFunction,(Function*,Module,const char*));CUDA_FN(cuModuleUnload,(Module));
CUDA_FN(cuMemAlloc_v2,(DevicePtr*,size_t));CUDA_FN(cuMemFree_v2,(DevicePtr));
CUDA_FN(cuMemcpyHtoD_v2,(DevicePtr,const void*,size_t));CUDA_FN(cuMemcpyDtoH_v2,(void*,DevicePtr,size_t));
CUDA_FN(cuLaunchKernel,(Function,unsigned,unsigned,unsigned,unsigned,unsigned,unsigned,unsigned,void*,void**,void**));CUDA_FN(cuCtxSynchronize,(void));
static int (*nvrtcCreateProgram)(Program*,const char*,const char*,int,const char*const*,const char*const*);
static int (*nvrtcCompileProgram)(Program,int,const char*const*);
static int (*nvrtcGetPTXSize)(Program,size_t*);static int (*nvrtcGetPTX)(Program,char*);
static int (*nvrtcGetProgramLogSize)(Program,size_t*);static int (*nvrtcGetProgramLog)(Program,char*);
static int (*nvrtcDestroyProgram)(Program*);
static CRITICAL_SECTION gpu_lock;static int gpu_attempted=0,gpu_ready=0;
static Ctx context;static Module module;static Function function;
static DevicePtr dc=0,ds=0,dp=0;static size_t particle_capacity=0;
static char status_text[4096]="Not initialized";static char dll_directory[MAX_PATH];
typedef struct {char status[4096];} KernelInstance;

static int initialize_gpu(void){
 if(gpu_attempted)return gpu_ready;gpu_attempted=1;
 HMODULE driver=LoadLibraryA("nvcuda.dll");char path[MAX_PATH];snprintf(path,sizeof(path),"%s\\nvrtc-builtins64_129.dll",dll_directory);
 HMODULE builtins=LoadLibraryExA(path,NULL,LOAD_WITH_ALTERED_SEARCH_PATH);
 snprintf(path,sizeof(path),"%s\\nvrtc64_120_0.dll",dll_directory);
 HMODULE compiler=LoadLibraryExA(path,NULL,LOAD_WITH_ALTERED_SEARCH_PATH);
 if(!driver||!compiler||!builtins){snprintf(status_text,sizeof(status_text),"CUDA runtime unavailable; Native CPU");return 0;}
#define LOAD_D(name) name=(void*)GetProcAddress(driver,#name);if(!name){snprintf(status_text,sizeof(status_text),"Missing CUDA symbol %s",#name);return 0;}
 LOAD_D(cuInit);LOAD_D(cuDeviceGet);LOAD_D(cuDeviceGetAttribute);LOAD_D(cuCtxCreate_v2);LOAD_D(cuCtxSetCurrent);LOAD_D(cuCtxDestroy_v2);
 LOAD_D(cuModuleLoadData);LOAD_D(cuModuleGetFunction);LOAD_D(cuModuleUnload);LOAD_D(cuMemAlloc_v2);LOAD_D(cuMemFree_v2);
 LOAD_D(cuMemcpyHtoD_v2);LOAD_D(cuMemcpyDtoH_v2);LOAD_D(cuLaunchKernel);LOAD_D(cuCtxSynchronize);
#define LOAD_N(name) name=(void*)GetProcAddress(compiler,#name);if(!name){snprintf(status_text,sizeof(status_text),"Missing NVRTC symbol %s",#name);return 0;}
 LOAD_N(nvrtcCreateProgram);LOAD_N(nvrtcCompileProgram);LOAD_N(nvrtcGetPTXSize);LOAD_N(nvrtcGetPTX);LOAD_N(nvrtcGetProgramLogSize);LOAD_N(nvrtcGetProgramLog);LOAD_N(nvrtcDestroyProgram);
 int device,major,minor;if(cuInit(0)||cuDeviceGet(&device,0)||cuDeviceGetAttribute(&major,75,device)||cuDeviceGetAttribute(&minor,76,device)||cuCtxCreate_v2(&context,0,device)){snprintf(status_text,sizeof(status_text),"CUDA context unavailable; Native CPU");return 0;}
 Program program=NULL;char arch[64];snprintf(arch,sizeof(arch),"--gpu-architecture=compute_%d%d",major,minor);
 const char* options[]={arch,"--std=c++11","--fmad=false","--prec-div=true","--prec-sqrt=true"};
 int result=nvrtcCreateProgram(&program,kernel_source,"solar_wind.cu",0,NULL,NULL);
 if(!result)result=nvrtcCompileProgram(program,5,options);
 if(result){size_t size=0;nvrtcGetProgramLogSize(program,&size);char* log=calloc(size+1,1);if(log){nvrtcGetProgramLog(program,log);snprintf(status_text,sizeof(status_text),"NVRTC error %d: %.3800s",result,log);free(log);}if(program)nvrtcDestroyProgram(&program);return 0;}
 size_t bytes=0;nvrtcGetPTXSize(program,&bytes);char* ptx=malloc(bytes);nvrtcGetPTX(program,ptx);
 result=cuModuleLoadData(&module,ptx);free(ptx);nvrtcDestroyProgram(&program);
 if(!result)result=cuModuleGetFunction(&function,module,"advance_particles");
 if(!result)result=cuMemAlloc_v2(&dc,SHIELD_CONSTANTS*sizeof(double));if(!result)result=cuMemAlloc_v2(&ds,32*6*sizeof(double));
 if(result){snprintf(status_text,sizeof(status_text),"CUDA module/allocation error %d; Native CPU",result);return 0;}
 snprintf(status_text,sizeof(status_text),"CUDA GPU Float64 (compute_%d%d)",major,minor);gpu_ready=1;cuCtxSetCurrent(NULL);return 1;
}
static int gpu_advance(const double*c,const double*s,double*p,int n){
 if(!initialize_gpu())return 0;int result=cuCtxSetCurrent(context);size_t size=(size_t)n*SHIELD_PARTICLE_STRIDE*sizeof(double);
 if(!result&&size>particle_capacity){if(dp)cuMemFree_v2(dp);dp=0;particle_capacity=0;result=cuMemAlloc_v2(&dp,size);if(!result)particle_capacity=size;}
 if(!result)result=cuMemcpyHtoD_v2(dc,c,SHIELD_CONSTANTS*sizeof(double));
 if(!result&&c[49]>0)result=cuMemcpyHtoD_v2(ds,s,(size_t)c[49]*6*sizeof(double));
 if(!result)result=cuMemcpyHtoD_v2(dp,p,size);
 void* args[]={&dc,&ds,&dp,&n};if(!result)result=cuLaunchKernel(function,(n+127)/128,1,1,128,1,1,0,NULL,args,NULL);
 if(!result)result=cuCtxSynchronize();if(!result)result=cuMemcpyDtoH_v2(p,dp,size);cuCtxSetCurrent(NULL);
 if(result){snprintf(status_text,sizeof(status_text),"CUDA execution failed (%d); batch rejected",result);return 0;}snprintf(status_text,sizeof(status_text),"CUDA GPU Float64");return 1;
}

/* Minimal official GDExtension C ABI; Godot owns all returned Variants. */
typedef union {uint64_t align;unsigned char bytes[64];} Storage;
static GDExtensionClassLibraryPtr library;
static GDExtensionInterfaceStringNameNewWithUtf8Chars sn_new;
static GDExtensionInterfaceStringNewWithUtf8Chars string_new;
static GDExtensionInterfaceVariantNewCopy variant_copy;
static GDExtensionInterfaceVariantNewNil variant_nil;
static GDExtensionInterfaceVariantDestroy variant_destroy;
static GDExtensionInterfaceVariantCall variant_call;
static GDExtensionInterfaceGetVariantFromTypeConstructor from_type;
static GDExtensionInterfaceGetVariantToTypeConstructor to_type;
static GDExtensionInterfaceVariantGetPtrDestructor destructor;
static GDExtensionInterfaceVariantGetType variant_type;
static GDExtensionInterfacePackedFloat64ArrayOperatorIndex index_mut;
static GDExtensionInterfacePackedFloat64ArrayOperatorIndexConst index_const;
static GDExtensionInterfaceClassdbConstructObject construct_object;
static GDExtensionInterfaceObjectSetInstance set_instance;
static GDExtensionInterfaceClassdbRegisterExtensionClass4 register_class;
static GDExtensionInterfaceClassdbRegisterExtensionClassMethod register_method;
static GDExtensionInterfaceClassdbUnregisterExtensionClass unregister_class;
static Storage class_name,parent_name,size_name;
static int64_t packed_size(GDExtensionConstVariantPtr variant){Storage result;GDExtensionCallError error;variant_call((void*)variant,&size_name,NULL,0,&result,&error);int64_t n=0;if(error.error==GDEXTENSION_CALL_OK)to_type(GDEXTENSION_VARIANT_TYPE_INT)(&n,&result);variant_destroy(&result);return n;}
static void return_string(void* ret,const char* value){Storage text;string_new(&text,value);from_type(GDEXTENSION_VARIANT_TYPE_STRING)(ret,&text);destructor(GDEXTENSION_VARIANT_TYPE_STRING)(&text);}
static void call_advance(void* ud,void* instance,const void*const*args,int64_t count,void* ret,GDExtensionCallError* error){
 error->error=GDEXTENSION_CALL_OK;
 if(count!=4||variant_type(args[0])!=GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY||variant_type(args[1])!=GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY||variant_type(args[2])!=GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY||packed_size(args[0])!=SHIELD_CONSTANTS){variant_nil(ret);error->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;return;}
 Storage ca,sa,pa;to_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&ca,args[0]);to_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&sa,args[1]);
 const double*c=index_const(&ca,0);int n=(int)c[48],sources=(int)c[49];
 if(n<0||n>10000||sources<0||sources>32||packed_size(args[2])!=n*SHIELD_PARTICLE_STRIDE||packed_size(args[1])!=sources*6){variant_nil(ret);error->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;goto cleanup;}
 variant_copy(ret,args[2]);if(n==0)goto cleanup;
 to_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&pa,ret);
 double*p=index_mut(&pa,0);const double*s=sources?index_const(&sa,0):NULL;int64_t backend=0;to_type(GDEXTENSION_VARIANT_TYPE_INT)(&backend,args[3]);
 /* Only the shared CUDA context needs gpu_lock; the CPU path runs unlocked and
  * reports through the per-instance status so concurrent workers do not race. */
 KernelInstance*self=(KernelInstance*)instance;int completed=0;
 if(backend!=0){EnterCriticalSection(&gpu_lock);completed=gpu_advance(c,s,p,n);snprintf(self->status,4096,"%s",status_text);LeaveCriticalSection(&gpu_lock);}
 if(!completed&&backend==1){for(int i=0;i<n;i++)p[i*SHIELD_PARTICLE_STRIDE+15]=4;}
 else if(!completed){if(!batch_parallel_stride(c,s,p,n,SHIELD_PARTICLE_STRIDE))for(int i=0;i<n;i++)advance_one(c,s,p+i*SHIELD_PARTICLE_STRIDE);if(backend==0)snprintf(self->status,4096,"Native CPU Float64");}
 variant_destroy(ret);from_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(ret,&pa);destructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&pa);
cleanup:destructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&ca);destructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&sa);
}
static void call_advance_many(void*ud,void*instance,const void*const*args,int64_t count,void*ret,GDExtensionCallError*error){
 error->error=GDEXTENSION_CALL_OK;
 if(count!=3||variant_type(args[0])!=GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY||variant_type(args[1])!=GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY||variant_type(args[2])!=GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY||packed_size(args[0])!=SHIELD_CONSTANTS||packed_size(args[2])<BATCH_HEADER){variant_nil(ret);error->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;return;}
 Storage ca,sa,ba;to_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&ca,args[0]);to_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&sa,args[1]);to_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&ba,args[2]);
 const double*c=index_const(&ca,0),*header=index_const(&ba,0);int steps=(int)header[0],n=(int)header[1],inject_n=(int)header[2],capacity=(int)header[3],event_capacity=(int)header[4],source_n=(int)c[49];
 int64_t expected=(int64_t)BATCH_HEADER+steps+(int64_t)capacity*BATCH_PARTICLE_STRIDE+(int64_t)inject_n*BATCH_EVENT_STRIDE+(int64_t)event_capacity*BATCH_EVENT_STRIDE;
 if(steps<1||steps>64||n<0||n>10000||inject_n<0||capacity<n||capacity>20000||event_capacity<1||event_capacity>1000000||source_n<0||source_n>32||packed_size(args[1])!=source_n*6||packed_size(args[2])!=expected){variant_nil(ret);error->error=GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;goto done;}
 variant_copy(ret,args[2]);destructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&ba);to_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&ba,ret);
 double *buffer=index_mut(&ba,0);const double*s=source_n?index_const(&sa,0):NULL;
 advance_many(c,s,buffer);snprintf(((KernelInstance*)instance)->status,4096,"Native CPU Float64 multi-step");
 variant_destroy(ret);from_type(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(ret,&ba);
done:destructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&ba);destructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&ca);destructor(GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY)(&sa);
}
static void call_backend(void*ud,void*instance,const void*const*args,int64_t count,void*ret,GDExtensionCallError*error){error->error=GDEXTENSION_CALL_OK;EnterCriticalSection(&gpu_lock);return_string(ret,((KernelInstance*)instance)->status);LeaveCriticalSection(&gpu_lock);}
static void* create_instance(void* ud,GDExtensionBool notify){void* object=construct_object(&parent_name);KernelInstance* data=calloc(1,sizeof(KernelInstance));snprintf(data->status,4096,"Native Float64 ready");set_instance(object,&class_name,data);return object;}
static void free_instance(void*ud,void*data){free(data);}
static void bind_method(const char*name,GDExtensionClassMethodCall call,int count,GDExtensionVariantType result_type){Storage method_name,empty_name,empty_string;sn_new(&method_name,name);sn_new(&empty_name,"");string_new(&empty_string,"");GDExtensionPropertyInfo result={0};result.type=result_type;result.name=&empty_name;result.class_name=&empty_name;result.hint_string=&empty_string;GDExtensionPropertyInfo params[4]={0};GDExtensionClassMethodArgumentMetadata metadata[4]={0};for(int i=0;i<count;i++){params[i]=result;params[i].type=i==3?GDEXTENSION_VARIANT_TYPE_INT:GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY;}GDExtensionClassMethodInfo method={0};method.name=&method_name;method.call_func=call;method.method_flags=GDEXTENSION_METHOD_FLAGS_DEFAULT;method.has_return_value=1;method.return_value_info=&result;method.argument_count=count;method.arguments_info=params;method.arguments_metadata=metadata;register_method(library,&class_name,&method);destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME)(&method_name);destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME)(&empty_name);destructor(GDEXTENSION_VARIANT_TYPE_STRING)(&empty_string);}
static void initialize(void*ud,GDExtensionInitializationLevel level){if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;sn_new(&class_name,"SolarWindKernel");sn_new(&parent_name,"RefCounted");sn_new(&size_name,"size");GDExtensionClassCreationInfo4 info={0};info.is_exposed=1;info.create_instance_func=create_instance;info.free_instance_func=free_instance;register_class(library,&class_name,&parent_name,&info);bind_method("advance",call_advance,4,GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);bind_method("advance_many",call_advance_many,3,GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT64_ARRAY);bind_method("backend",call_backend,0,GDEXTENSION_VARIANT_TYPE_STRING);}
static void deinitialize(void*ud,GDExtensionInitializationLevel level){if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;batch_pool_shutdown();unregister_class(library,&class_name);destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME)(&class_name);destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME)(&parent_name);destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME)(&size_name);if(context){cuCtxSetCurrent(context);if(dp)cuMemFree_v2(dp);if(dc)cuMemFree_v2(dc);if(ds)cuMemFree_v2(ds);if(module)cuModuleUnload(module);cuCtxDestroy_v2(context);}DeleteCriticalSection(&gpu_lock);}
__declspec(dllexport) GDExtensionBool solar_wind_init(GDExtensionInterfaceGetProcAddress get,GDExtensionClassLibraryPtr lib,GDExtensionInitialization* init){
 library=lib;
#define API(var,type,name) var=(type)get(name);if(!var)return 0
 API(sn_new,GDExtensionInterfaceStringNameNewWithUtf8Chars,"string_name_new_with_utf8_chars");API(string_new,GDExtensionInterfaceStringNewWithUtf8Chars,"string_new_with_utf8_chars");
 API(variant_copy,GDExtensionInterfaceVariantNewCopy,"variant_new_copy");API(variant_nil,GDExtensionInterfaceVariantNewNil,"variant_new_nil");API(variant_destroy,GDExtensionInterfaceVariantDestroy,"variant_destroy");API(variant_call,GDExtensionInterfaceVariantCall,"variant_call");
 API(from_type,GDExtensionInterfaceGetVariantFromTypeConstructor,"get_variant_from_type_constructor");API(to_type,GDExtensionInterfaceGetVariantToTypeConstructor,"get_variant_to_type_constructor");API(destructor,GDExtensionInterfaceVariantGetPtrDestructor,"variant_get_ptr_destructor");API(variant_type,GDExtensionInterfaceVariantGetType,"variant_get_type");
 API(index_mut,GDExtensionInterfacePackedFloat64ArrayOperatorIndex,"packed_float64_array_operator_index");API(index_const,GDExtensionInterfacePackedFloat64ArrayOperatorIndexConst,"packed_float64_array_operator_index_const");API(construct_object,GDExtensionInterfaceClassdbConstructObject,"classdb_construct_object");API(set_instance,GDExtensionInterfaceObjectSetInstance,"object_set_instance");
 API(register_class,GDExtensionInterfaceClassdbRegisterExtensionClass4,"classdb_register_extension_class4");API(register_method,GDExtensionInterfaceClassdbRegisterExtensionClassMethod,"classdb_register_extension_class_method");API(unregister_class,GDExtensionInterfaceClassdbUnregisterExtensionClass,"classdb_unregister_extension_class");
 HMODULE self=NULL;GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,(LPCSTR)solar_wind_init,&self);GetModuleFileNameA(self,dll_directory,MAX_PATH);char* slash=strrchr(dll_directory,'\\');if(slash)*slash=0;
 InitializeCriticalSection(&gpu_lock);init->minimum_initialization_level=GDEXTENSION_INITIALIZATION_SCENE;init->userdata=NULL;init->initialize=initialize;init->deinitialize=deinitialize;return 1;
}
