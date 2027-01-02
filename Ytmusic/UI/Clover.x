// Animated "Prism" background for the full screen player.
// The shader is taken from Clover (github.com/SpyGdev/Clover), GPL-3.0.
#import <UIKit/UIKit.h>
#import <MetalKit/MetalKit.h>
#import <objc/runtime.h>

static NSString *const kPrismSource =
        @"#include <metal_stdlib>\n"
         "using namespace metal;\n"
         "struct Uniforms { float time, aspect, bass; };\n"
         "struct Out { float4 position [[position]]; float2 uv; };\n"
         "vertex Out port_vertex(uint i [[vertex_id]]) {\n"
         "    float2 p = float2((i << 1) & 2, i & 2);\n"
         "    return { float4(p * 2 - 1, 0, 1), p };\n"
         "}\n"
         "fragment float4 port_fragment(Out in [[stage_in]], constant Uniforms &u [[buffer(0)]]) {\n"
         "    float t = u.time * 1.04719755;\n"
         "    float x = in.uv.x * clamp(u.aspect, 0.8, 2.0);\n"
         "    float wave = 0.5 + 0.25 * sin(4*x + t) + 0.12 * cos(7*x - t);\n"
         "    float glow = exp(-5.0 * abs(in.uv.y - wave));\n"
         "    float3 ink = mix(float3(0.06,0.82,1), float3(0.92,0.12,0.85), 0.5 + 0.5*cos(3*x-t));\n"
         "    return float4(ink * (0.12 + glow * (0.42 + u.bass * 0.12)), 0.72);\n"
         "}\n";

static BOOL cloverOn(void) {
    NSDictionary *d = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"YTMUltimate"];
    return [d[@"YTMUltimateIsEnabled"] boolValue] && [d[@"cloverBackground"] boolValue];
}

struct PrismUniforms { float time, aspect, bass; };

@interface YTMUPrismView : MTKView <MTKViewDelegate>
@end

@implementation YTMUPrismView {
    id<MTLCommandQueue> _queue;
    id<MTLRenderPipelineState> _pipeline;
    CFTimeInterval _start;
}

- (instancetype)initWithFrame:(CGRect)frame {
    id<MTLDevice> device = MTLCreateSystemDefaultDevice();
    self = [super initWithFrame:frame device:device];
    if (!self) return nil;
    NSError *error = nil;
    id<MTLLibrary> library = [device newLibraryWithSource:kPrismSource options:nil error:&error];
    if (!library) { NSLog(@"[Ytmusic] Prism: %@", error); return nil; }
    MTLRenderPipelineDescriptor *desc = [MTLRenderPipelineDescriptor new];
    desc.vertexFunction = [library newFunctionWithName:@"port_vertex"];
    desc.fragmentFunction = [library newFunctionWithName:@"port_fragment"];
    desc.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
    _pipeline = [device newRenderPipelineStateWithDescriptor:desc error:&error];
    if (!_pipeline) return nil;
    _queue = [device newCommandQueue];
    _start = CACurrentMediaTime();
    self.colorPixelFormat = MTLPixelFormatBGRA8Unorm;
    self.preferredFramesPerSecond = 30;
    self.contentScaleFactor = 1; // a soft glow needs no more, and it saves power
    self.userInteractionEnabled = NO;
    self.opaque = NO;
    self.clearColor = MTLClearColorMake(0, 0, 0, 0);
    // "Screen" lights up the dark background and leaves white text as it is.
    self.layer.compositingFilter = @"screenBlendMode";
    self.alpha = 0.40;
    self.delegate = self;
    return self;
}

- (void)mtkView:(MTKView *)view drawableSizeWillChange:(CGSize)size {}

- (void)drawInMTKView:(MTKView *)view {
    if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
    if (NSProcessInfo.processInfo.lowPowerModeEnabled) return;
    MTLRenderPassDescriptor *pass = view.currentRenderPassDescriptor;
    id<CAMetalDrawable> drawable = view.currentDrawable;
    if (!pass || !drawable) return;
    struct PrismUniforms u = { (float)fmod(CACurrentMediaTime() - _start, 600), (float)(view.bounds.size.width / MAX(1.0, view.bounds.size.height)), 0 };
    id<MTLCommandBuffer> buffer = [_queue commandBuffer];
    id<MTLRenderCommandEncoder> encoder = [buffer renderCommandEncoderWithDescriptor:pass];
    [encoder setRenderPipelineState:_pipeline];
    [encoder setFragmentBytes:&u length:sizeof(u) atIndex:0];
    [encoder drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
    [encoder endEncoding];
    [buffer presentDrawable:drawable];
    [buffer commit];
}
@end

@interface YTMWatchView : UIView
@property (readonly, nonatomic) BOOL isExpanded;
@end

static char kPrism;

static void updatePrism(YTMWatchView *watch) {
    YTMUPrismView *prism = objc_getAssociatedObject(watch, &kPrism);
    BOOL show = cloverOn() && [watch respondsToSelector:@selector(isExpanded)] && watch.isExpanded;
    if (show && !prism) {
        prism = [[YTMUPrismView alloc] initWithFrame:watch.bounds];
        if (!prism) return;
        objc_setAssociatedObject(watch, &kPrism, prism, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (!prism) return;
    prism.paused = !show;
    prism.hidden = !show;
    if (!show) return;
    // Đặt ngay trên lớp nền, dưới mọi nút và chữ.
    UIView *background = nil;
    for (UIView *v in watch.subviews) {
        if ([NSStringFromClass(v.class) containsString:@"GradientBackground"]) background = v;
    }
    if (background) [watch insertSubview:prism aboveSubview:background];
    else [watch insertSubview:prism atIndex:0];
    if (!CGRectEqualToRect(prism.frame, watch.bounds)) prism.frame = watch.bounds;
}

%hook YTMWatchView
- (void)layoutSubviews {
    %orig;
    updatePrism((YTMWatchView *)self);
}
- (void)updateColorsAfterLayoutChangeTo:(long long)layout {
    %orig;
    updatePrism((YTMWatchView *)self);
}
%end
