//! Sample shader-only desktop surfaces directly, avoiding an intermediate
//! full-resolution GPU copy when the video processor rejects their bind flags.
use super::*;
use winapi::um::d3dcommon::D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST;

const VS: &str = "
struct Vertex { float4 pos : SV_Position; float2 uv : TEXCOORD0; };
Vertex main(uint id : SV_VertexID) {
    Vertex v;
    v.uv = float2((id << 1) & 2, id & 2);
    v.pos = float4(v.uv * float2(2,-2) + float2(-1,1),0,1);
    return v;
}";
const PS: &str = "
Texture2D<float4> src : register(t0);
SamplerState bilinear : register(s0);
float4 main(float4 pos : SV_Position, float2 uv : TEXCOORD0) : SV_Target {
    return float4(src.SampleLevel(bilinear, uv, 0).rgb, 1);
}";

pub(super) struct Blit {
    device: ComPtr<ID3D11Device>,
    vertex: ComPtr<ID3D11VertexShader>,
    pixel: ComPtr<ID3D11PixelShader>,
    sampler: ComPtr<ID3D11SamplerState>,
    output: ComPtr<ID3D11RenderTargetView>,
    viewport: D3D11_VIEWPORT,
}

impl Blit {
    pub(super) unsafe fn new(target: *mut ID3D11Texture2D) -> io::Result<Self> {
        let mut device = ComPtr(ptr::null_mut());
        (*target).GetDevice(&mut device.0);
        let dev = device.0;
        let mut desc = mem::zeroed();
        (*target).GetDesc(&mut desc);
        let viewport = D3D11_VIEWPORT {
            TopLeftX: 0.,
            TopLeftY: 0.,
            Width: desc.Width as _,
            Height: desc.Height as _,
            MinDepth: 0.,
            MaxDepth: 1.,
        };
        let mut output = ComPtr(ptr::null_mut());
        checked((*dev).CreateRenderTargetView(target as _, ptr::null(), &mut output.0))?;
        let (vs, ps) = hdr::compile_scale_shaders(VS, PS)?;
        let mut vertex = ComPtr(ptr::null_mut());
        let mut pixel = ComPtr(ptr::null_mut());
        checked((*dev).CreateVertexShader(
            (*vs.0).GetBufferPointer(),
            (*vs.0).GetBufferSize(),
            ptr::null_mut(),
            &mut vertex.0,
        ))?;
        checked((*dev).CreatePixelShader(
            (*ps.0).GetBufferPointer(),
            (*ps.0).GetBufferSize(),
            ptr::null_mut(),
            &mut pixel.0,
        ))?;
        let mut state: D3D11_SAMPLER_DESC = mem::zeroed();
        state.Filter = D3D11_FILTER_MIN_MAG_LINEAR_MIP_POINT;
        state.AddressU = D3D11_TEXTURE_ADDRESS_CLAMP;
        state.AddressV = D3D11_TEXTURE_ADDRESS_CLAMP;
        state.AddressW = D3D11_TEXTURE_ADDRESS_CLAMP;
        state.ComparisonFunc = D3D11_COMPARISON_NEVER;
        state.MaxAnisotropy = 1;
        let mut sampler = ComPtr(ptr::null_mut());
        checked((*dev).CreateSamplerState(&state, &mut sampler.0))?;
        Ok(Self {
            device,
            vertex,
            pixel,
            sampler,
            output,
            viewport,
        })
    }

    pub(super) unsafe fn draw(
        &self,
        ctx: *mut ID3D11DeviceContext,
        src: *mut ID3D11Texture2D,
    ) -> io::Result<()> {
        let mut input = ComPtr(ptr::null_mut());
        checked((*self.device.0).CreateShaderResourceView(src as _, ptr::null(), &mut input.0))?;
        (*ctx).OMSetRenderTargets(1, &self.output.0, ptr::null_mut());
        (*ctx).OMSetBlendState(ptr::null_mut(), &[0.; 4], u32::MAX);
        (*ctx).OMSetDepthStencilState(ptr::null_mut(), 0);
        (*ctx).RSSetState(ptr::null_mut());
        (*ctx).RSSetViewports(1, &self.viewport);
        (*ctx).IASetInputLayout(ptr::null_mut());
        (*ctx).IASetPrimitiveTopology(D3D_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
        (*ctx).VSSetShader(self.vertex.0, ptr::null(), 0);
        (*ctx).PSSetShader(self.pixel.0, ptr::null(), 0);
        (*ctx).PSSetSamplers(0, 1, &self.sampler.0);
        (*ctx).PSSetShaderResources(0, 1, &input.0);
        (*ctx).Draw(3, 0);
        (*ctx).PSSetShaderResources(0, 1, &ptr::null_mut());
        (*ctx).PSSetSamplers(0, 1, &ptr::null_mut());
        (*ctx).OMSetRenderTargets(0, ptr::null(), ptr::null_mut());
        Ok(())
    }
}
