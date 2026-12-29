// Standalone test only. Synthetic image, no desktop or network access.
#include "qsv.cc"
#include <algorithm>
#include <array>
#include <chrono>
#include <cstdio>
#include <vector>
#define CHECK(x) do { if (!(x)) { fprintf(stderr,"failed line %d: %s\n",__LINE__,#x); return 1; } } while(0)
int main() {
    ComPtr<IDXGIFactory1> factory;
    CHECK(SUCCEEDED(CreateDXGIFactory1(IID_PPV_ARGS(&factory))));
    ComPtr<IDXGIAdapter1> adapter;
    for (UINT i=0;;++i) {
        CHECK(SUCCEEDED(factory->EnumAdapters1(i,adapter.ReleaseAndGetAddressOf())));
        DXGI_ADAPTER_DESC1 info{};
        adapter->GetDesc1(&info);
        if (info.VendorId == 0x8086) break;
    }
    ComPtr<ID3D11Device> dev;
    ComPtr<ID3D11DeviceContext> ctx;
    CHECK(SUCCEEDED(D3D11CreateDevice(adapter.Get(), D3D_DRIVER_TYPE_UNKNOWN, nullptr,
        0, nullptr, 0, D3D11_SDK_VERSION, &dev, nullptr, &ctx)));
    D3D11_TEXTURE2D_DESC desc{};
    desc.Width=2560; desc.Height=1600; desc.MipLevels=desc.ArraySize=desc.SampleDesc.Count=1;
    desc.BindFlags=D3D11_BIND_SHADER_RESOURCE;
    desc.Format=DXGI_FORMAT_B8G8R8A8_UNORM;
    for (bool shader_only : {true, false}) {
        if (!shader_only) desc.BindFlags |= D3D11_BIND_RENDER_TARGET;
        std::array<ComPtr<ID3D11Texture2D>,2> textures;
        std::vector<unsigned> pixels(desc.Width*desc.Height);
        for (int n=0;n<2;n++) {
            for (UINT y=0; y<desc.Height; y++)
                for (UINT x=0; x<desc.Width; x++)
                    pixels[y*desc.Width+x] = ((x>=1280) ^ (y>=800) ^ n) ? 0xffffffff : 0xff000000;
            D3D11_SUBRESOURCE_DATA init{pixels.data(), desc.Width*4, 0};
            CHECK(SUCCEEDED(dev->CreateTexture2D(&desc,&init,&textures[n])));
        }
        for (bool hevc : {false,true}) for (bool low_power : {false,true,true,false}) {
            Stream s;
            CHECK(s.open(dev.Get(),2560,1600,1728,1080,4798,120,low_power,hevc));
            const auto dec = avcodec_find_decoder(hevc ? AV_CODEC_ID_HEVC : AV_CODEC_ID_H264);
            CHECK(dec);
            AVCodecContext *decoder=avcodec_alloc_context3(dec);
            decoder->thread_count=1;
            CHECK(avcodec_open2(decoder,dec,nullptr)==0);
            AVFrame *frame=av_frame_alloc();
            std::vector<double> costs;
            const uint8_t *data=nullptr;
            int key=0;
            CHECK(rr_qsv_encode(&s,0,&data,&key)<0);
            for (int i=0; i<80; ++i) {
                if (i==40) s.rate(5500,90);
                const int n=(i/4)%2;
                auto begin=std::chrono::steady_clock::now();
                if (i%4!=3) CHECK(rr_qsv_prepare(&s,textures[n].Get()));
                int len=rr_qsv_encode(&s,i*10,&data,&key);
                CHECK(len>0 && (i || key));
                if (i>=8 && i%4!=3) costs.push_back(std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now()-begin).count());
                CHECK(avcodec_send_packet(decoder,s.packet)==0);
                CHECK(avcodec_receive_frame(decoder,frame)==0);
                CHECK(frame->width==1728 && frame->height==1080);
                for (int y : {400,680}) for (int x : {700,1028}) {
                    const int val=frame->data[0][y*frame->linesize[0]+x];
                    CHECK(((x>=864) ^ (y>=540) ^ n) ? val>165 : val<85);
                }
                av_frame_unref(frame);
            }
            std::sort(costs.begin(), costs.end());
            printf("hevc=%d ",hevc);
            printf("low_power=%d copy=%d ",low_power,!!s.cached);
            printf("80 frames verified, including 20 repeats, fresh median %.2f ms, p95 %.2f ms\n", costs[costs.size()/2],costs[costs.size()*95/100]);
            av_frame_free(&frame);
            avcodec_free_context(&decoder);
        }
    }
}
