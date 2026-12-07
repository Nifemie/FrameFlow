#include <windows.h>
#include <shlwapi.h>
#include <thumbcache.h>
#include <wincodec.h>
#include <new>
#include <string>
#include <vector>

#pragma comment(lib, "ole32.lib")
#pragma comment(lib, "shlwapi.lib")
#pragma comment(lib, "windowscodecs.lib")
#pragma comment(lib, "gdi32.lib")

// {9B4E7C12-5A3D-4F8B-91E2-6C7D8A0F1234}
static const CLSID CLSID_FrameFlowThumbnailProvider = {
    0x9b4e7c12, 0x5a3d, 0x4f8b, {0x91, 0xe2, 0x6c, 0x7d, 0x8a, 0x0f, 0x12, 0x34}};

static long g_dllRefCount = 0;

static std::wstring Utf8ToWide(const std::string& utf8) {
  if (utf8.empty()) return L"";
  int len = MultiByteToWideChar(CP_UTF8, 0, utf8.data(), (int)utf8.size(), nullptr, 0);
  if (len <= 0) return L"";
  std::wstring out(len, L'\0');
  MultiByteToWideChar(CP_UTF8, 0, utf8.data(), (int)utf8.size(), &out[0], len);
  return out;
}

static std::string ExtractJsonStringField(const std::string& json, const std::string& key) {
  std::string pattern = "\"" + key + "\"";
  size_t pos = json.find(pattern);
  if (pos == std::string::npos) return "";
  pos = json.find(':', pos + pattern.size());
  if (pos == std::string::npos) return "";
  pos = json.find('"', pos + 1);
  if (pos == std::string::npos) return "";
  pos++;
  std::string result;
  while (pos < json.size()) {
    char c = json[pos++];
    if (c == '\\' && pos < json.size()) {
      char next = json[pos++];
      if (next == '\\' || next == '"' || next == '/') {
        result.push_back(next);
      } else if (next == 'n') {
        result.push_back('\n');
      } else if (next == 'r') {
        result.push_back('\r');
      } else if (next == 't') {
        result.push_back('\t');
      }
    } else if (c == '"') {
      break;
    } else {
      result.push_back(c);
    }
  }
  return result;
}

class FrameFlowThumbnailProvider : public IInitializeWithStream, public IThumbnailProvider {
 public:
  FrameFlowThumbnailProvider() : m_refCount(1), m_pStream(nullptr) {
    InterlockedIncrement(&g_dllRefCount);
  }

  ~FrameFlowThumbnailProvider() {
    if (m_pStream) m_pStream->Release();
    InterlockedDecrement(&g_dllRefCount);
  }

  // IUnknown
  IFACEMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
    static const QITAB qit[] = {
        QITABENT(FrameFlowThumbnailProvider, IInitializeWithStream),
        QITABENT(FrameFlowThumbnailProvider, IThumbnailProvider),
        {0},
    };
    return QISearch(this, qit, riid, ppv);
  }

  IFACEMETHODIMP_(ULONG) AddRef() override {
    return InterlockedIncrement(&m_refCount);
  }

  IFACEMETHODIMP_(ULONG) Release() override {
    ULONG ref = InterlockedDecrement(&m_refCount);
    if (ref == 0) delete this;
    return ref;
  }

  // IInitializeWithStream
  IFACEMETHODIMP Initialize(IStream* pStream, DWORD /*grfMode*/) override {
    if (m_pStream) return HRESULT_FROM_WIN32(ERROR_ALREADY_INITIALIZED);
    if (!pStream) return E_INVALIDARG;
    m_pStream = pStream;
    m_pStream->AddRef();
    return S_OK;
  }

  // IThumbnailProvider
  IFACEMETHODIMP GetThumbnail(UINT cx, HBITMAP* phbmp, WTS_ALPHATYPE* pdwAlpha) override {
    if (!phbmp || !pdwAlpha || !m_pStream) return E_INVALIDARG;
    *phbmp = nullptr;
    *pdwAlpha = WTSAT_UNKNOWN;

    // Read up to 256 KB of the .frameflow JSON header to locate thumbnailPngPath.
    LARGE_INTEGER zero = {};
    m_pStream->Seek(zero, STREAM_SEEK_SET, nullptr);
    const ULONG maxRead = 262144;
    std::string buf(maxRead, '\0');
    ULONG bytesRead = 0;
    HRESULT hr = m_pStream->Read(&buf[0], maxRead, &bytesRead);
    if (FAILED(hr) || bytesRead == 0) return E_FAIL;
    buf.resize(bytesRead);

    std::string thumbPathUtf8 = ExtractJsonStringField(buf, "thumbnailPngPath");
    if (thumbPathUtf8.empty()) return E_FAIL;
    std::wstring thumbPath = Utf8ToWide(thumbPathUtf8);
    if (thumbPath.empty() || GetFileAttributesW(thumbPath.c_str()) == INVALID_FILE_ATTRIBUTES) {
      return E_FAIL;
    }

    IWICImagingFactory* pFactory = nullptr;
    hr = CoCreateInstance(
        CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&pFactory));
    if (FAILED(hr)) return hr;

    IWICBitmapDecoder* pDecoder = nullptr;
    IWICBitmapFrameDecode* pFrame = nullptr;
    IWICFormatConverter* pConverter = nullptr;
    IWICBitmapScaler* pScaler = nullptr;
    HBITMAP hbmp = nullptr;

    hr = pFactory->CreateDecoderFromFilename(
        thumbPath.c_str(), nullptr, GENERIC_READ, WICDecodeMetadataCacheOnDemand, &pDecoder);
    if (SUCCEEDED(hr)) hr = pDecoder->GetFrame(0, &pFrame);
    if (SUCCEEDED(hr)) {
      UINT origW = 0, origH = 0;
      pFrame->GetSize(&origW, &origH);
      UINT targetSize = cx > 0 ? cx : 256;
      IWICBitmapSource* pSource = pFrame;

      if (origW > 0 && origH > 0 && (origW != targetSize || origH != targetSize)) {
        if (SUCCEEDED(pFactory->CreateBitmapScaler(&pScaler))) {
          if (SUCCEEDED(pScaler->Initialize(
                  pFrame, targetSize, targetSize, WICBitmapInterpolationModeFant))) {
            pSource = pScaler;
          }
        }
      }

      hr = pFactory->CreateFormatConverter(&pConverter);
      if (SUCCEEDED(hr)) {
        hr = pConverter->Initialize(
            pSource, GUID_WICPixelFormat32bppBGRA, WICBitmapDitherTypeNone, nullptr, 0.0,
            WICBitmapPaletteTypeCustom);
      }
      if (SUCCEEDED(hr)) {
        UINT w = 0, h = 0;
        pConverter->GetSize(&w, &h);
        BITMAPINFO bmi = {};
        bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
        bmi.bmiHeader.biWidth = (LONG)w;
        bmi.bmiHeader.biHeight = -(LONG)h;  // top-down
        bmi.bmiHeader.biPlanes = 1;
        bmi.bmiHeader.biBitCount = 32;
        bmi.bmiHeader.biCompression = BI_RGB;

        void* pBits = nullptr;
        hbmp = CreateDIBSection(nullptr, &bmi, DIB_RGB_COLORS, &pBits, nullptr, 0);
        if (hbmp && pBits) {
          hr = pConverter->CopyPixels(nullptr, w * 4, w * h * 4, (BYTE*)pBits);
          if (FAILED(hr)) {
            DeleteObject(hbmp);
            hbmp = nullptr;
          }
        } else {
          hr = E_OUTOFMEMORY;
        }
      }
    }

    if (pScaler) pScaler->Release();
    if (pConverter) pConverter->Release();
    if (pFrame) pFrame->Release();
    if (pDecoder) pDecoder->Release();
    pFactory->Release();

    if (SUCCEEDED(hr) && hbmp) {
      *phbmp = hbmp;
      *pdwAlpha = WTSAT_ARGB;
      return S_OK;
    }
    return E_FAIL;
  }

 private:
  long m_refCount;
  IStream* m_pStream;
};

class FrameFlowClassFactory : public IClassFactory {
 public:
  FrameFlowClassFactory() : m_refCount(1) { InterlockedIncrement(&g_dllRefCount); }
  ~FrameFlowClassFactory() { InterlockedDecrement(&g_dllRefCount); }

  IFACEMETHODIMP QueryInterface(REFIID riid, void** ppv) override {
    static const QITAB qit[] = {
        QITABENT(FrameFlowClassFactory, IClassFactory),
        {0},
    };
    return QISearch(this, qit, riid, ppv);
  }

  IFACEMETHODIMP_(ULONG) AddRef() override { return InterlockedIncrement(&m_refCount); }

  IFACEMETHODIMP_(ULONG) Release() override {
    ULONG ref = InterlockedDecrement(&m_refCount);
    if (ref == 0) delete this;
    return ref;
  }

  IFACEMETHODIMP CreateInstance(IUnknown* pUnkOuter, REFIID riid, void** ppv) override {
    if (pUnkOuter) return CLASS_E_NOAGGREGATION;
    auto* provider = new (std::nothrow) FrameFlowThumbnailProvider();
    if (!provider) return E_OUTOFMEMORY;
    HRESULT hr = provider->QueryInterface(riid, ppv);
    provider->Release();
    return hr;
  }

  IFACEMETHODIMP LockServer(BOOL fLock) override {
    if (fLock) InterlockedIncrement(&g_dllRefCount);
    else InterlockedDecrement(&g_dllRefCount);
    return S_OK;
  }

 private:
  long m_refCount;
};

BOOL APIENTRY DllMain(HMODULE /*hModule*/, DWORD /*reason*/, LPVOID /*reserved*/) {
  return TRUE;
}

STDAPI DllCanUnloadNow() {
  return g_dllRefCount == 0 ? S_OK : S_FALSE;
}

STDAPI DllGetClassObject(REFCLSID rclsid, REFIID riid, void** ppv) {
  if (!IsEqualCLSID(rclsid, CLSID_FrameFlowThumbnailProvider)) {
    return CLASS_E_CLASSNOTAVAILABLE;
  }
  auto* factory = new (std::nothrow) FrameFlowClassFactory();
  if (!factory) return E_OUTOFMEMORY;
  HRESULT hr = factory->QueryInterface(riid, ppv);
  factory->Release();
  return hr;
}
