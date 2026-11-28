// Soapy Boost - ponte para as configuracoes globais do AMD Software: Adrenalin Edition.
// Usa o SDK oficial da AMD (ADLX). Compilado pelo GitHub Actions; o SDK e baixado na hora do build.
//
//   SoapyAmd.exe get                     -> JSON com o estado atual
//   SoapyAmd.exe set <opcao> <valor>     -> altera uma opcao (saida: OK ou ERRO ...)
//   SoapyAmd.exe resetshader             -> limpa o cache de shaders do driver
//
// Opcoes: antilag chill boost ris sharp esync vsync frtc fps tess
// Codigo de saida: 0 ok, 2 sem GPU AMD/ADLX, 3 opcao nao suportada, 4 falha ao aplicar, 1 uso incorreto.

#include "SDK/ADLXHelper/Windows/Cpp/ADLXHelper.h"
#include "SDK/Include/I3DSettings.h"
#include "SDK/Include/ISmartAccessMemory.h"
#include "SDK/Include/IGPUTuning1.h"
#include <cstdio>
#include <cstdlib>
#include <string>

using namespace adlx;

#define HAS(p) ((p).operator->() != nullptr)

static ADLXHelper g_help;

static std::string esc(const char* s) {
    std::string o;
    if (!s) return o;
    for (; *s; ++s) {
        if (*s == '"' || *s == '\\') { o += '\\'; o += *s; }
        else if ((unsigned char)*s < 0x20) o += ' ';
        else o += *s;
    }
    return o;
}

static void boolJson(std::string& out, const char* name, bool sup, bool on) {
    char b[128];
    snprintf(b, sizeof(b), "\"%s\":{\"sup\":%d,\"on\":%d},", name, sup ? 1 : 0, on ? 1 : 0);
    out += b;
}

template <class T>
static void readToggle(std::string& out, const char* name, T& ptr, ADLX_RESULT got) {
    adlx_bool sup = false, on = false;
    if (ADLX_SUCCEEDED(got) && HAS(ptr)) {
        ptr->IsSupported(&sup);
        if (sup) ptr->IsEnabled(&on);
    }
    boolJson(out, name, sup != 0, on != 0);
}

static int run(int argc, char** argv) {
    IADLXSystem* sys = g_help.GetSystemServices();
    IADLXGPUListPtr gpus;
    if (!sys || ADLX_FAILED(sys->GetGPUs(&gpus)) || !HAS(gpus) || gpus->Empty()) {
        printf("{\"ok\":0,\"err\":\"Nenhuma GPU AMD encontrada\"}\n");
        return 2;
    }
    IADLXGPUPtr gpu;
    if (ADLX_FAILED(gpus->At(gpus->Begin(), &gpu))) { printf("{\"ok\":0,\"err\":\"GPU indisponivel\"}\n"); return 2; }
    IADLX3DSettingsServicesPtr d3d;
    if (ADLX_FAILED(sys->Get3DSettingsServices(&d3d))) { printf("{\"ok\":0,\"err\":\"Servico 3D indisponivel\"}\n"); return 2; }

    std::string cmd = argc > 1 ? argv[1] : "get";

    IADLX3DAntiLagPtr antiLag;                 ADLX_RESULT rAl = d3d->GetAntiLag(gpu, &antiLag);
    IADLX3DChillPtr chill;                     ADLX_RESULT rCh = d3d->GetChill(gpu, &chill);
    IADLX3DBoostPtr boost;                     ADLX_RESULT rBo = d3d->GetBoost(gpu, &boost);
    IADLX3DImageSharpeningPtr ris;             ADLX_RESULT rRi = d3d->GetImageSharpening(gpu, &ris);
    IADLX3DEnhancedSyncPtr esync;              ADLX_RESULT rEs = d3d->GetEnhancedSync(gpu, &esync);
    IADLX3DWaitForVerticalRefreshPtr vsync;    ADLX_RESULT rVs = d3d->GetWaitForVerticalRefresh(gpu, &vsync);
    IADLX3DFrameRateTargetControlPtr frtc;     ADLX_RESULT rFr = d3d->GetFrameRateTargetControl(gpu, &frtc);
    IADLX3DTessellationPtr tess;               ADLX_RESULT rTe = d3d->GetTessellation(gpu, &tess);

    if (cmd == "get") {
        const char* name = nullptr; gpu->Name(&name);
        std::string out = "{\"ok\":1,\"gpu\":\"" + esc(name) + "\",";
        readToggle(out, "antilag", antiLag, rAl);
        readToggle(out, "chill", chill, rCh);
        readToggle(out, "boost", boost, rBo);
        readToggle(out, "esync", esync, rEs);
        {   // Radeon Image Sharpening
            adlx_bool sup = false, on = false; adlx_int sh = 0; ADLX_IntRange rg = { 0, 100, 1 };
            if (ADLX_SUCCEEDED(rRi) && HAS(ris)) { ris->IsSupported(&sup); if (sup) { ris->IsEnabled(&on); ris->GetSharpness(&sh); ris->GetSharpnessRange(&rg); } }
            char b[200]; snprintf(b, sizeof(b), "\"ris\":{\"sup\":%d,\"on\":%d,\"sharp\":%d,\"min\":%d,\"max\":%d},", sup ? 1 : 0, on ? 1 : 0, sh, rg.minValue, rg.maxValue); out += b;
        }
        {   // Wait for Vertical Refresh
            adlx_bool sup = false; ADLX_WAIT_FOR_VERTICAL_REFRESH_MODE m = WFVR_OFF_UNLESS_APP_SPECIFIES;
            if (ADLX_SUCCEEDED(rVs) && HAS(vsync)) { vsync->IsSupported(&sup); if (sup) vsync->GetMode(&m); }
            char b[100]; snprintf(b, sizeof(b), "\"vsync\":{\"sup\":%d,\"mode\":%d},", sup ? 1 : 0, (int)m); out += b;
        }
        {   // Frame Rate Target Control
            adlx_bool sup = false, on = false; adlx_int fps = 0; ADLX_IntRange rg = { 30, 300, 1 };
            if (ADLX_SUCCEEDED(rFr) && HAS(frtc)) { frtc->IsSupported(&sup); if (sup) { frtc->IsEnabled(&on); frtc->GetFPS(&fps); frtc->GetFPSRange(&rg); } }
            char b[200]; snprintf(b, sizeof(b), "\"frtc\":{\"sup\":%d,\"on\":%d,\"fps\":%d,\"min\":%d,\"max\":%d},", sup ? 1 : 0, on ? 1 : 0, fps, rg.minValue, rg.maxValue); out += b;
        }
        {   // Tessellation
            adlx_bool sup = false; ADLX_TESSELLATION_MODE m = T_MODE_AMD_OPTIMIZED;
            if (ADLX_SUCCEEDED(rTe) && HAS(tess)) { tess->IsSupported(&sup); if (sup) tess->GetMode(&m); }
            char b[100]; snprintf(b, sizeof(b), "\"tess\":{\"sup\":%d,\"mode\":%d},", sup ? 1 : 0, (int)m); out += b;
        }
        {   // Smart Access Memory (Resizable BAR)
            adlx_bool sup = false, on = false;
            IADLXGPUTuningServicesPtr tun;
            if (ADLX_SUCCEEDED(sys->GetGPUTuningServices(&tun)) && HAS(tun)) {
                IADLXGPUTuningServices1Ptr tun1(tun);
                if (HAS(tun1)) {
                    IADLXSmartAccessMemoryPtr sam;
                    if (ADLX_SUCCEEDED(tun1->GetSmartAccessMemory(gpu, &sam)) && HAS(sam)) { sam->IsSupported(&sup); if (sup) sam->IsEnabled(&on); }
                }
            }
            char b[100]; snprintf(b, sizeof(b), "\"sam\":{\"sup\":%d,\"on\":%d}", sup ? 1 : 0, on ? 1 : 0); out += b;
        }
        out += "}";
        printf("%s\n", out.c_str());
        return 0;
    }

    if (cmd == "resetshader") {
        IADLX3DResetShaderCachePtr rs;
        adlx_bool sup = false;
        if (ADLX_FAILED(d3d->GetResetShaderCache(gpu, &rs)) || !HAS(rs) || ADLX_FAILED(rs->IsSupported(&sup)) || !sup) { printf("ERRO nao suportado\n"); return 3; }
        if (ADLX_FAILED(rs->ResetShaderCache())) { printf("ERRO falha\n"); return 4; }
        printf("OK\n");
        return 0;
    }

    if (cmd == "set" && argc >= 4) {
        std::string opt = argv[2];
        int v = atoi(argv[3]);
        adlx_bool sup = false;
        ADLX_RESULT r = ADLX_NOT_SUPPORTED;
#define TOGGLE(NAME, PTR, GOT) if (opt == NAME) { if (ADLX_SUCCEEDED(GOT) && HAS(PTR) && ADLX_SUCCEEDED(PTR->IsSupported(&sup)) && sup) r = PTR->SetEnabled(v != 0); }
        TOGGLE("antilag", antiLag, rAl)
        TOGGLE("chill", chill, rCh)
        TOGGLE("boost", boost, rBo)
        TOGGLE("ris", ris, rRi)
        TOGGLE("esync", esync, rEs)
        TOGGLE("frtc", frtc, rFr)
#undef TOGGLE
        if (opt == "sharp" && ADLX_SUCCEEDED(rRi) && HAS(ris) && ADLX_SUCCEEDED(ris->IsSupported(&sup)) && sup) r = ris->SetSharpness(v);
        if (opt == "fps" && ADLX_SUCCEEDED(rFr) && HAS(frtc) && ADLX_SUCCEEDED(frtc->IsSupported(&sup)) && sup) r = frtc->SetFPS(v);
        if (opt == "vsync" && v >= 0 && v <= 3 && ADLX_SUCCEEDED(rVs) && HAS(vsync) && ADLX_SUCCEEDED(vsync->IsSupported(&sup)) && sup) r = vsync->SetMode((ADLX_WAIT_FOR_VERTICAL_REFRESH_MODE)v);
        if (opt == "tess" && v >= 0 && v <= 2 && ADLX_SUCCEEDED(rTe) && HAS(tess) && ADLX_SUCCEEDED(tess->IsSupported(&sup)) && sup) r = tess->SetMode((ADLX_TESSELLATION_MODE)v);
        if (r == ADLX_NOT_SUPPORTED) { printf("ERRO nao suportado nesta placa\n"); return 3; }
        if (ADLX_FAILED(r)) { printf("ERRO codigo %d\n", (int)r); return 4; }
        printf("OK\n");
        return 0;
    }

    printf("uso: SoapyAmd get | set <opcao> <valor> | resetshader\n");
    return 1;
}

int main(int argc, char** argv) {
    if (ADLX_FAILED(g_help.Initialize())) {
        printf("{\"ok\":0,\"err\":\"Driver AMD (ADLX) nao encontrado\"}\n");
        return 2;
    }
    int rc = run(argc, argv);   // todas as interfaces sao liberadas ao sair de run()
    g_help.Terminate();
    return rc;
}
