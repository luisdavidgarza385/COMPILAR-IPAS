#import "SROverlay.h"
#import <QuartzCore/QuartzCore.h>
#import "SREngine.h"
#import "SRConfig.h"

#pragma mark - Vista de dibujo

@interface SREspView : UIView
@property (nonatomic, strong) SRSnapshot *snap;
@end

@implementation SREspView

- (instancetype)initWithFrame:(CGRect)frame
{
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.opaque = NO;
        self.userInteractionEnabled = NO;
        self.clearsContextBeforeDrawing = YES;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)drawRect:(CGRect)rect
{
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    if (!ctx) return;

    // Stream mode: no se dibuja nada (el motor sigue leyendo memoria).
    if (SROverlay.shared.hideESP) return;
    CGContextSetShouldAntialias(ctx, YES);
    CGContextSetLineWidth(ctx, 1.4);

    SRSnapshot *snap = self.snap;
    if (!snap || snap.targets.count == 0) return;

    SREngine *eng = SREngine.shared;
    CGSize size = snap.screenSize;

    // --- FOV del aim ---
    if (SRConfig.shared.aimToggle) {
        CGFloat r = SRConfig.shared.aimFov * 0.5;
        if (r < 20) r = 20;
        CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:1 green:1 blue:1 alpha:0.35].CGColor);
        CGContextStrokeEllipseInRect(ctx, CGRectMake(size.width / 2 - r, size.height / 2 - r, r * 2, r * 2));
    }

    UIFont *nameFont = [UIFont boldSystemFontOfSize:11];
    UIFont *distFont = [UIFont systemFontOfSize:10];

    for (SRTarget *t in snap.targets) {
        if (t.isTeammate && !eng.showTeammates) continue;

        UIColor *color = t.isTeammate
            ? [UIColor colorWithRed:0.30 green:0.65 blue:1.00 alpha:1.0]
            : (t.isKnocked
               ? [UIColor colorWithRed:1.00 green:0.78 blue:0.15 alpha:1.0]
               : [UIColor colorWithRed:1.00 green:0.18 blue:0.18 alpha:1.0]);

        CGRect b = t.box;

        // --- caja + esquinas ---
        if (eng.enableBox) {
            CGContextSetStrokeColorWithColor(ctx, [color colorWithAlphaComponent:0.95].CGColor);
            CGContextSetLineWidth(ctx, 1.3);
            CGContextStrokeRect(ctx, b);

            CGFloat c = MIN(b.size.width, b.size.height) * 0.22;
            CGContextSetLineWidth(ctx, 2.0);
            CGPoint pts[8][2] = {
                {{b.origin.x, b.origin.y}, {b.origin.x + c, b.origin.y}},
                {{b.origin.x, b.origin.y}, {b.origin.x, b.origin.y + c}},
                {{CGRectGetMaxX(b), b.origin.y}, {CGRectGetMaxX(b) - c, b.origin.y}},
                {{CGRectGetMaxX(b), b.origin.y}, {CGRectGetMaxX(b), b.origin.y + c}},
                {{b.origin.x, CGRectGetMaxY(b)}, {b.origin.x + c, CGRectGetMaxY(b)}},
                {{b.origin.x, CGRectGetMaxY(b)}, {b.origin.x, CGRectGetMaxY(b) - c}},
                {{CGRectGetMaxX(b), CGRectGetMaxY(b)}, {CGRectGetMaxX(b) - c, CGRectGetMaxY(b)}},
                {{CGRectGetMaxX(b), CGRectGetMaxY(b)}, {CGRectGetMaxX(b), CGRectGetMaxY(b) - c}},
            };
            CGContextStrokeLineSegments(ctx, pts[0], 16);
        }

        // --- esqueleto ---
        if (eng.enableSkeleton && t.joints.count == SRBoneCount) {
            CGPoint p[SRBoneCount];
            for (int i = 0; i < SRBoneCount; i++) p[i] = [t.joints[i] CGPointValue];

            const int bones[][2] = {
                {SRBoneHead, SRBoneNeck}, {SRBoneNeck, SRBoneChest}, {SRBoneChest, SRBonePelvis},
                {SRBoneChest, SRBoneLShoulder}, {SRBoneChest, SRBoneRShoulder},
                {SRBoneLShoulder, SRBoneLElbow}, {SRBoneRShoulder, SRBoneRElbow},
                {SRBonePelvis, SRBoneLHip}, {SRBonePelvis, SRBoneRHip},
                {SRBoneLHip, SRBoneLKnee}, {SRBoneRHip, SRBoneRKnee},
                {SRBoneLKnee, SRBoneLFoot}, {SRBoneRKnee, SRBoneRFoot},
                {SRBoneLHip, SRBoneRHip}, {SRBoneLShoulder, SRBoneRShoulder},
            };
            CGContextSetStrokeColorWithColor(ctx, [color colorWithAlphaComponent:0.85].CGColor);
            CGContextSetLineWidth(ctx, 1.2);
            for (int i = 0; i < (int)(sizeof(bones) / sizeof(bones[0])); i++) {
                CGContextMoveToPoint(ctx, p[bones[i][0]].x, p[bones[i][0]].y);
                CGContextAddLineToPoint(ctx, p[bones[i][1]].x, p[bones[i][1]].y);
            }
            CGContextStrokePath(ctx);

            CGContextSetFillColorWithColor(ctx, color.CGColor);
            CGContextFillEllipseInRect(ctx, CGRectMake(p[SRBoneHead].x - 3, p[SRBoneHead].y - 3, 6, 6));
        }

        // --- linea al suelo ---
        if (eng.enableLine) {
            CGContextSetStrokeColorWithColor(ctx, [color colorWithAlphaComponent:0.55].CGColor);
            CGContextSetLineWidth(ctx, 1.0);
            CGContextMoveToPoint(ctx, t.lineStart.x, t.lineStart.y);
            CGContextAddLineToPoint(ctx, t.lineEnd.x, t.lineEnd.y);
            CGContextStrokePath(ctx);
        }

        // --- barra de vida ---
        if (eng.enableHealth) {
            CGFloat barW = 3.0;
            CGFloat hx = b.origin.x - barW - 3;
            CGFloat h = b.size.height;
            float pct = t.maxHealth > 0 ? (t.health / t.maxHealth) : 0;
            pct = MAX(0.f, MIN(1.f, pct));

            CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:0 alpha:0.55].CGColor);
            CGContextFillRect(ctx, CGRectMake(hx, b.origin.y, barW, h));
            UIColor *hp = pct > 0.6 ? [UIColor colorWithRed:0.25 green:0.95 blue:0.35 alpha:1]
                        : (pct > 0.3 ? [UIColor colorWithRed:1 green:0.8 blue:0.2 alpha:1]
                                     : [UIColor colorWithRed:1 green:0.2 blue:0.2 alpha:1]);
            CGContextSetFillColorWithColor(ctx, hp.CGColor);
            CGContextFillRect(ctx, CGRectMake(hx, b.origin.y + h * (1 - pct), barW, h * pct));
        }

        // --- nombre ---
        if (eng.enableName && t.name.length) {
            NSDictionary *attrs = @{
                NSFontAttributeName: nameFont,
                NSForegroundColorAttributeName: color,
                NSStrokeColorAttributeName: UIColor.blackColor,
                NSStrokeWidthAttributeName: @(-2.2),
            };
            CGSize ts = [t.name sizeWithAttributes:attrs];
            CGFloat nx = CGRectGetMidX(b) - ts.width / 2;
            CGFloat ny = b.origin.y - ts.height - 2;
            [t.name drawAtPoint:CGPointMake(nx, ny) withAttributes:attrs];
        }

        // --- distancia ---
        if (eng.enableDistance) {
            NSString *s = [NSString stringWithFormat:@"%.0fm", t.distance];
            NSDictionary *attrs = @{
                NSFontAttributeName: distFont,
                NSForegroundColorAttributeName: UIColor.whiteColor,
                NSStrokeColorAttributeName: UIColor.blackColor,
                NSStrokeWidthAttributeName: @(-2.0),
            };
            CGSize ts = [s sizeWithAttributes:attrs];
            [s drawAtPoint:CGPointMake(CGRectGetMidX(b) - ts.width / 2, CGRectGetMaxY(b) + 2)
            withAttributes:attrs];
        }
    }
}

@end

#pragma mark - Ventana

@interface SROverlay ()
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) SREspView *view;
@property (nonatomic, strong) CADisplayLink *link;
@end

@implementation SROverlay

+ (instancetype)shared
{
    static SROverlay *o;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ o = [SROverlay new]; });
    return o;
}

- (UIWindowScene *)activeScene
{
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if ([sc isKindOfClass:UIWindowScene.class] &&
            sc.activationState == UISceneActivationStateForegroundActive) {
            return (UIWindowScene *)sc;
        }
    }
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if ([sc isKindOfClass:UIWindowScene.class]) return (UIWindowScene *)sc;
    }
    return nil;
}

- (void)start
{
    if (_running) return;

    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *win = nil;
        UIWindowScene *scene = [self activeScene];
        if (scene) {
            win = [[UIWindow alloc] initWithWindowScene:scene];
        } else {
            NSLog(@"[SensiReyes] no hay UIWindowScene activa todavia");
            return;
        }

        UIViewController *vc = [UIViewController new];
        vc.view.backgroundColor = UIColor.clearColor;
        vc.view.userInteractionEnabled = NO;

        win.frame = UIScreen.mainScreen.bounds;
        win.windowLevel = UIWindowLevelAlert + 50;
        win.backgroundColor = UIColor.clearColor;
        win.rootViewController = vc;
        win.hidden = NO;
        win.userInteractionEnabled = NO;
        self.window = win;

        SREspView *v = [[SREspView alloc] initWithFrame:win.bounds];
        v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [vc.view addSubview:v];
        self.view = v;

        self.running = YES;
        _hideESP = [[[NSUserDefaults alloc] initWithSuiteName:@"com.sensireyes.esp"] boolForKey:@"stream"];

        self.link = [CADisplayLink displayLinkWithTarget:self selector:@selector(onFrame)];
        self.link.preferredFramesPerSecond = 60;
        [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];

        NSLog(@"[SensiReyes] overlay iniciado %@", NSStringFromCGRect(win.bounds));
    });
}

- (void)onFrame
{
    if (!self.view || self.view.window.hidden) return;

    CGSize size = self.view.bounds.size;
    SRSnapshot *snap = [SREngine.shared tickWithScreenSize:size];
    self.view.snap = snap;
    [self.view setNeedsDisplay];

    static int frame = 0;
    if (++frame % 4 == 0) [SREngine.shared runAimAssist];
}

- (void)stop
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.link invalidate];
        self.link = nil;
        self.window.hidden = YES;
        self.window = nil;
        self.view = nil;
        self.running = NO;
    });
}

@end
