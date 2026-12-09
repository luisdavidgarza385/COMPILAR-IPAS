//
//  SRMenu.m
//  Sensi Reyes
//
//  Menú compacto tipo panel flotante "glass":
//    · Sin logo permanente: se abre y se cierra con un toque de 3 dedos.
//    · Barra lateral de iconos (Misc / ESP / Aim / Tools / Ajustes).
//    · Stream mode (hide UI): oculta el ESP para que no salga en stream.
//

#import "SRMenu.h"
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#import "SRConfig.h"
#import "SREngine.h"
#import "SROverlay.h"

static NSString *const SRSDefaultsSuite = @"com.sensireyes.esp";

static const CGFloat kPanelW  = 296.0;
static const CGFloat kPanelH  = 392.0;
static const CGFloat kRailW   = 52.0;
static const CGFloat kHeaderH = 58.0;
static const CGFloat kCardH   = 40.0;
static const CGFloat kMargin  = 10.0;

static UIColor *SRAccent(void)
{
    return [UIColor colorWithRed:1.0 green:0.21 blue:0.23 alpha:1.0];
}

static UIColor *SRCardColor(void)
{
    return [UIColor colorWithWhite:1.0 alpha:0.07];
}

#pragma mark - Gesto de 3 dedos

/// Subclase propia para poder detectar si ya lo instalamos en una ventana.
@interface SRTapGesture : UITapGestureRecognizer
@end

@implementation SRTapGesture
@end

#pragma mark - Vista raíz que deja pasar los toques al juego

@interface SRRootView : UIView
@property (nonatomic, strong) NSMutableArray<UIView *> *interactiveViews;
@end

@implementation SRRootView

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    for (UIView *v in self.interactiveViews) {
        if (!v || v.hidden || v.alpha < 0.05 || v.superview == nil) continue;
        CGPoint p = [v convertPoint:point fromView:self];
        if ([v pointInside:p withEvent:event]) {
            return [super hitTest:point withEvent:event];
        }
    }
    return nil; // deja pasar el toque a la ventana del juego
}

@end

#pragma mark - Interruptor tipo píldora

@interface SRPill : UIControl
@property (nonatomic, assign, getter=isOn) BOOL on;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
@end

@implementation SRPill
{
    UIView *_track;
    UIView *_knob;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (!self) return nil;

    self.backgroundColor = UIColor.clearColor;

    _track = [[UIView alloc] initWithFrame:self.bounds];
    _track.userInteractionEnabled = NO;
    _track.layer.cornerRadius = CGRectGetHeight(frame) / 2.0;
    [self addSubview:_track];

    CGFloat kh = CGRectGetHeight(frame) - 5.0;
    _knob = [[UIView alloc] initWithFrame:CGRectMake(2.5, 2.5, kh, kh)];
    _knob.userInteractionEnabled = NO;
    _knob.backgroundColor = UIColor.whiteColor;
    _knob.layer.cornerRadius = kh / 2.0;
    _knob.layer.shadowColor = UIColor.blackColor.CGColor;
    _knob.layer.shadowOpacity = 0.25;
    _knob.layer.shadowRadius = 1.5;
    _knob.layer.shadowOffset = CGSizeMake(0, 1);
    [self addSubview:_knob];

    [self addTarget:self action:@selector(srTapped) forControlEvents:UIControlEventTouchUpInside];
    [self setOn:NO animated:NO];
    return self;
}

- (void)srTapped
{
    [self setOn:!self.on animated:YES];
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (void)setOn:(BOOL)on animated:(BOOL)animated
{
    _on = on;

    CGFloat h  = CGRectGetHeight(self.bounds);
    CGFloat kh = h - 5.0;
    CGFloat x  = on ? (CGRectGetWidth(self.bounds) - kh - 2.5) : 2.5;
    UIColor *tint = on ? SRAccent() : [UIColor colorWithWhite:1.0 alpha:0.16];

    void (^apply)(void) = ^{
        self->_knob.frame = CGRectMake(x, 2.5, kh, kh);
        self->_track.backgroundColor = tint;
    };

    if (animated) {
        [UIView animateWithDuration:0.16 delay:0.0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseOut
                         animations:apply completion:nil];
    } else {
        apply();
    }
}

@end

#pragma mark - Menu

@interface SRMenu () <UIGestureRecognizerDelegate>

@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) SRRootView *container;

@property (nonatomic, strong) UIView *panel;
@property (nonatomic, strong) UIView *header;
@property (nonatomic, strong) UILabel *sectionTitleLabel;
@property (nonatomic, strong) NSMutableArray<UIButton *> *tabButtons;
@property (nonatomic, strong) NSMutableArray<UIScrollView *> *pages;
@property (nonatomic, strong) NSMutableArray<UILabel *> *statusLabels;

@property (nonatomic, strong) UIButton *fab;        // botón flotante opcional (fallback)
@property (nonatomic, strong) NSTimer *statusTimer;
@property (nonatomic, strong) NSTimer *gestureTimer;

@property (nonatomic, assign) BOOL panelOpen;
@property (nonatomic, assign) BOOL panelDragged;
@property (nonatomic, assign) CGPoint dragStartCenter;
@property (nonatomic, assign) CGFloat menuScale;
@property (nonatomic, assign) NSInteger currentTab;

@end

@implementation SRMenu

+ (instancetype)shared
{
    static SRMenu *m;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ m = [SRMenu new]; });
    return m;
}

- (NSUserDefaults *)defaults
{
    return [[NSUserDefaults alloc] initWithSuiteName:SRSDefaultsSuite];
}

- (UIWindowScene *)activeScene
{
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if ([sc isKindOfClass:UIWindowScene.class] &&
            sc.activationState == UISceneActivationStateForegroundActive) return (UIWindowScene *)sc;
    }
    for (UIScene *sc in UIApplication.sharedApplication.connectedScenes) {
        if ([sc isKindOfClass:UIWindowScene.class]) return (UIWindowScene *)sc;
    }
    return nil;
}

- (BOOL)streamMode
{
    return [[self defaults] boolForKey:@"stream"];
}

- (CGRect)screenBounds
{
    if (self.window.windowScene) return self.window.windowScene.coordinateSpace.bounds;
    return UIScreen.mainScreen.bounds;
}

#pragma mark - Ciclo de vida

- (void)show
{
    if (_window) {
        [self ensureGestureOnGameWindows];
        return;
    }

    UIWindowScene *scene = [self activeScene];

    UIWindow *win = nil;
    if (scene) win = [[UIWindow alloc] initWithWindowScene:scene];
    else       win = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];

    win.frame = scene ? scene.coordinateSpace.bounds : UIScreen.mainScreen.bounds;
    win.windowLevel = UIWindowLevelAlert + 100;
    win.backgroundColor = UIColor.clearColor;

    SRRootView *container = [[SRRootView alloc] initWithFrame:win.bounds];
    container.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    container.backgroundColor = UIColor.clearColor;
    container.multipleTouchEnabled = YES;
    container.interactiveViews = [NSMutableArray array];

    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = UIColor.clearColor;
    [vc.view addSubview:container];
    win.rootViewController = vc;
    win.hidden = NO;

    self.window = win;
    self.container = container;

    self.tabButtons    = [NSMutableArray array];
    self.pages         = [NSMutableArray array];
    self.statusLabels  = [NSMutableArray array];
    self.currentTab    = 0;
    self.menuScale     = 1.0;

    [self buildPanel];
    self.panel.hidden = YES;
    self.panelOpen = NO;

    [self applySavedSettings];

    [self ensureGestureOnGameWindows];
    [self startGestureTimer];

    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(appBecameActive:)
                                                 name:UIApplicationDidBecomeActiveNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(orientationChanged:)
                                                 name:UIDeviceOrientationDidChangeNotification
                                               object:nil];
    [[UIDevice currentDevice] beginGeneratingDeviceOrientationNotifications];

    self.statusTimer = [NSTimer scheduledTimerWithTimeInterval:0.6
                                                        target:self
                                                      selector:@selector(statusTick:)
                                                      userInfo:nil
                                                       repeats:YES];

    NSLog(@"[SensiReyes] menu listo (3 dedos para abrir)");
}

- (void)hide
{
    [self.statusTimer invalidate];
    self.statusTimer = nil;
    [self.gestureTimer invalidate];
    self.gestureTimer = nil;
    [[NSNotificationCenter defaultCenter] removeObserver:self];

    self.window.hidden = YES;
    self.window = nil;
    self.container = nil;
    self.panel = nil;
    self.fab = nil;
    [self.pages removeAllObjects];
    [self.tabButtons removeAllObjects];
    [self.statusLabels removeAllObjects];
}

- (void)appBecameActive:(NSNotification *)n
{
    [self ensureGestureOnGameWindows];
    [self layoutPanel];
    [self applyStreamMode];
}

- (void)orientationChanged:(NSNotification *)n
{
    [self layoutPanel];
}

#pragma mark - Gesto de 3 dedos

- (void)startGestureTimer
{
    if (self.gestureTimer) return;
    self.gestureTimer = [NSTimer scheduledTimerWithTimeInterval:2.0
                                                        target:self
                                                      selector:@selector(gestureTick:)
                                                      userInfo:nil
                                                       repeats:YES];
}

- (void)gestureTick:(NSTimer *)t
{
    [self ensureGestureOnGameWindows];
}

- (SRTapGesture *)threeFingerTap
{
    SRTapGesture *g = [[SRTapGesture alloc] initWithTarget:self action:@selector(onThreeFingerTap:)];
    g.numberOfTouchesRequired = 3;
    g.numberOfTapsRequired    = 1;
    g.cancelsTouchesInView    = NO;
    g.delaysTouchesBegan      = NO;
    g.delaysTouchesEnded      = NO;
    g.delegate                = self;
    return g;
}

/// Engancha el gesto en la ventana del juego (y en cualquier ventana normal
/// que aparezca después). Nuestras ventanas van por encima de UIWindowLevelAlert
/// y no reciben el toque, así que el evento llega tal cual a la del juego.
- (void)ensureGestureOnGameWindows
{
    NSArray<UIWindow *> *wins = UIApplication.sharedApplication.windows;
    for (UIWindow *w in wins) {
        if (!w || w == self.window) continue;
        if (w.hidden) continue;
        if (w.windowLevel >= UIWindowLevelAlert) continue;

        BOOL already = NO;
        for (UIGestureRecognizer *g in w.gestureRecognizers) {
            if ([g isKindOfClass:SRTapGesture.class]) { already = YES; break; }
        }
        if (already) continue;

        w.multipleTouchEnabled = YES;
        [w addGestureRecognizer:[self threeFingerTap]];
        NSLog(@"[SensiReyes] gesto 3 dedos instalado en ventana %.0f", w.windowLevel);
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other
{
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldRequireFailureOfGestureRecognizer:(UIGestureRecognizer *)other
{
    return NO;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other
{
    return NO;
}

- (void)onThreeFingerTap:(SRTapGesture *)g
{
    if (g.state != UIGestureRecognizerStateRecognized) return;
    [self toggleMenu];
}

#pragma mark - Abrir / cerrar

- (void)toggleMenu
{
    if (self.panelOpen) [self closePanel];
    else                [self openPanel];
}

- (CGFloat)effectiveScale
{
    if (!self.window) return 1.0;
    CGRect b = self.window.bounds;
    CGFloat fit = MIN(1.0, MIN((b.size.height - 26.0) / kPanelH, (b.size.width - 26.0) / kPanelW));
    CGFloat s = self.menuScale * fit;
    if (s < 0.55) s = 0.55;
    return s;
}

- (void)layoutPanel
{
    if (!self.window) return;

    CGRect sb = [self screenBounds];
    if (!CGRectEqualToRect(self.window.frame, sb)) {
        self.window.frame = sb;
    }
    if (!CGRectEqualToRect(self.container.frame, self.window.bounds)) {
        self.container.frame = self.window.bounds;
    }

    if (!self.panel) return;

    CGFloat s = [self effectiveScale];
    self.panel.bounds = CGRectMake(0, 0, kPanelW, kPanelH);
    self.panel.transform = CGAffineTransformMakeScale(s, s);

    if (!self.panelDragged) {
        self.panel.center = CGPointMake(CGRectGetMidX(self.window.bounds),
                                        CGRectGetMidY(self.window.bounds));
    }
    [self clampPanel];
}

- (void)clampPanel
{
    if (!self.panel || !self.window) return;

    CGFloat s = [self effectiveScale];
    CGFloat halfW = (kPanelW * s) / 2.0;
    CGFloat halfH = (kPanelH * s) / 2.0;
    CGRect b = self.window.bounds;
    CGPoint c = self.panel.center;

    c.x = MAX(halfW + 4, MIN(b.size.width - halfW - 4, c.x));
    c.y = MAX(halfH + 4, MIN(b.size.height - halfH - 4, c.y));
    self.panel.center = c;
}

- (void)openPanel
{
    if (!self.panel) return;

    [self layoutPanel];
    [self selectTab:self.currentTab];
    [self refreshStatuses];

    self.panelOpen = YES;
    self.panel.hidden = NO;
    self.panel.alpha = 0.0;

    CGFloat s = [self effectiveScale];
    self.panel.transform = CGAffineTransformMakeScale(s * 0.93, s * 0.93);

    [UIView animateWithDuration:0.22 delay:0.0
         usingSpringWithDamping:0.85 initialSpringVelocity:0.4
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.panel.alpha = 1.0;
        self.panel.transform = CGAffineTransformMakeScale(s, s);
    } completion:nil];

    [self haptic];
}

- (void)closePanel
{
    if (!self.panel) return;
    self.panelOpen = NO;

    CGFloat s = [self effectiveScale];
    [UIView animateWithDuration:0.15 delay:0.0
                        options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionCurveEaseIn
                     animations:^{
        self.panel.alpha = 0.0;
        self.panel.transform = CGAffineTransformMakeScale(s * 0.95, s * 0.95);
    } completion:^(BOOL finished) {
        self.panel.hidden = YES;
        self.panel.alpha = 1.0;
        self.panel.transform = CGAffineTransformMakeScale(s, s);
    }];

    [self haptic];
}

- (void)haptic
{
    if (![[self defaults] boolForKey:@"haptic"]) return;
    UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [g prepare];
    [g impactOccurred];
}

#pragma mark - Construcción del panel

- (CGFloat)contentW
{
    return kPanelW - kRailW - kMargin * 2.0;
}

- (void)buildPanel
{
    UIView *panel = [[UIView alloc] initWithFrame:CGRectMake(0, 0, kPanelW, kPanelH)];
    panel.backgroundColor = [UIColor colorWithWhite:0.055 alpha:0.95];
    panel.layer.cornerRadius = 24;
    panel.layer.cornerCurve = kCACornerCurveContinuous;
    panel.layer.borderWidth = 1.0;
    panel.layer.borderColor = [SRAccent() colorWithAlphaComponent:0.35].CGColor;
    panel.layer.shadowColor = UIColor.blackColor.CGColor;
    panel.layer.shadowOpacity = 0.5;
    panel.layer.shadowRadius = 20;
    panel.layer.shadowOffset = CGSizeMake(0, 8);
    panel.multipleTouchEnabled = YES;
    self.panel = panel;

    // ---- Cabecera ----
    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(kRailW + 14, 13, kPanelW - kRailW - 60, 22)];
    title.text = @"Misc";
    title.textColor = UIColor.whiteColor;
    title.font = [UIFont systemFontOfSize:18 weight:UIFontWeightBold];
    [panel addSubview:title];
    self.sectionTitleLabel = title;

    UILabel *brand = [[UILabel alloc] initWithFrame:CGRectMake(kRailW + 14, 35, kPanelW - kRailW - 60, 14)];
    brand.text = @"SENSI REYES · v1.1";
    brand.textColor = [SRAccent() colorWithAlphaComponent:0.9];
    brand.font = [UIFont systemFontOfSize:9.5 weight:UIFontWeightSemibold];
    [panel addSubview:brand];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    close.frame = CGRectMake(kPanelW - 38, 14, 26, 26);
    [close setTitle:@"✕" forState:UIControlStateNormal];
    close.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    [close setTitleColor:[UIColor colorWithWhite:1 alpha:0.55] forState:UIControlStateNormal];
    [close addTarget:self action:@selector(closePanel) forControlEvents:UIControlEventTouchUpInside];
    [panel addSubview:close];

    UIView *hdrLine = [[UIView alloc] initWithFrame:CGRectMake(kRailW + 10, kHeaderH - 1, kPanelW - kRailW - 20, 1)];
    hdrLine.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
    [panel addSubview:hdrLine];

    // ---- Barra lateral de iconos ----
    NSArray<NSString *> *icons = @[@"eye.fill", @"viewfinder", @"scope", @"wrench.fill", @"gearshape.fill"];
    NSArray<NSString *> *names = @[@"Misc", @"ESP", @"Aim", @"Tools", @"Ajustes"];

    CGFloat iconSide = 38;
    CGFloat startY = (kPanelH - (icons.count * iconSide + (icons.count - 1) * 8.0)) / 2.0;

    for (NSInteger i = 0; i < (NSInteger)icons.count; i++) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.frame = CGRectMake((kRailW - iconSide) / 2.0, startY + i * (iconSide + 8.0), iconSide, iconSide);
        b.tag = i;
        UIImage *img = [UIImage systemImageNamed:icons[i]];
        if (img) [b setImage:img forState:UIControlStateNormal];
        else     [b setTitle:[names[i] substringToIndex:1] forState:UIControlStateNormal];
        b.tintColor = [UIColor colorWithWhite:1 alpha:0.5];
        b.layer.cornerRadius = iconSide / 2.0;
        b.backgroundColor = UIColor.clearColor;
        [b addTarget:self action:@selector(tabTapped:) forControlEvents:UIControlEventTouchUpInside];
        [panel addSubview:b];
        [self.tabButtons addObject:b];
    }

    // ---- Páginas ----
    [self buildPages];

    // ---- 3 dedos también sobre el propio panel (para cerrar) ----
    [panel addGestureRecognizer:[self threeFingerTap]];

    // ---- Arrastrar el panel desde la cabecera ----
    UIView *dragZone = [[UIView alloc] initWithFrame:CGRectMake(kRailW, 0, kPanelW - kRailW - 46, kHeaderH)];
    dragZone.backgroundColor = UIColor.clearColor;
    [panel addSubview:dragZone];
    [panel bringSubviewToFront:close];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePanelPan:)];
    [dragZone addGestureRecognizer:pan];

    [self.container addSubview:panel];
    [self.container.interactiveViews addObject:panel];

    [self selectTab:0];
}

- (void)handlePanelPan:(UIPanGestureRecognizer *)g
{
    CGPoint t = [g translationInView:self.container];
    if (g.state == UIGestureRecognizerStateBegan) {
        self.dragStartCenter = self.panel.center;
    } else if (g.state == UIGestureRecognizerStateChanged) {
        self.panelDragged = YES;
        self.panel.center = CGPointMake(self.dragStartCenter.x + t.x,
                                        self.dragStartCenter.y + t.y);
        [self clampPanel];
    } else if (g.state == UIGestureRecognizerStateEnded ||
               g.state == UIGestureRecognizerStateCancelled) {
        [self clampPanel];
    }
}

- (UIScrollView *)newPage
{
    UIScrollView *s = [[UIScrollView alloc] initWithFrame:CGRectMake(kRailW, kHeaderH,
                                                                     kPanelW - kRailW,
                                                                     kPanelH - kHeaderH)];
    s.backgroundColor = UIColor.clearColor;
    s.showsVerticalScrollIndicator = NO;
    s.alwaysBounceVertical = YES;
    s.contentInset = UIEdgeInsetsMake(6, 0, 16, 0);
    s.hidden = YES;
    [self.panel addSubview:s];
    [self.pages addObject:s];
    return s;
}

- (void)finishPage:(UIScrollView *)page y:(CGFloat)y
{
    page.contentSize = CGSizeMake(kPanelW - kRailW, y + 12);
}

- (void)buildPages
{
    // ================= 0 · MISC =================
    UIScrollView *misc = [self newPage];
    CGFloat y = 4.0;

    __weak typeof(self) wself = self;
    y = [self addCard:@"Stream mode (hide UI)" key:@"stream" page:misc y:y onChange:^(BOOL on) {
        [wself applyStreamMode];
        if (on) [wself closePanel];
    }];
    y = [self addCard:@"Vibración al abrir" key:@"haptic" page:misc y:y onChange:nil];
    y = [self addCard:@"Botón flotante (si falla el gesto)" key:@"fab" page:misc y:y onChange:^(BOOL on) {
        [wself updateFabVisibility];
    }];

    y += 4;
    y = [self addButton:@"Cerrar menú" page:misc y:y handler:^{ [wself closePanel]; }];
    y = [self addInfo:@"Abre y cierra con un toque de 3 dedos en cualquier parte de la pantalla."
               page:misc y:y];
    y = [self addStatusRow:misc y:y];
    [self finishPage:misc y:y];

    // ================= 1 · ESP =================
    UIScrollView *esp = [self newPage];
    y = 4.0;
    y = [self addCard:@"Caja" key:@"box" page:esp y:y onChange:^(BOOL on) { SREngine.shared.enableBox = on; }];
    y = [self addCard:@"Esqueleto" key:@"skel" page:esp y:y onChange:^(BOOL on) { SREngine.shared.enableSkeleton = on; }];
    y = [self addCard:@"Líneas" key:@"line" page:esp y:y onChange:^(BOOL on) { SREngine.shared.enableLine = on; }];
    y = [self addCard:@"Nombre" key:@"name" page:esp y:y onChange:^(BOOL on) { SREngine.shared.enableName = on; }];
    y = [self addCard:@"Distancia" key:@"dist" page:esp y:y onChange:^(BOOL on) { SREngine.shared.enableDistance = on; }];
    y = [self addCard:@"Barra de vida" key:@"hp" page:esp y:y onChange:^(BOOL on) { SREngine.shared.enableHealth = on; }];
    y = [self addCard:@"Compañeros" key:@"team" page:esp y:y onChange:^(BOOL on) { SREngine.shared.showTeammates = on; }];
    [self finishPage:esp y:y];

    // ================= 2 · AIM =================
    UIScrollView *aim = [self newPage];
    y = 4.0;
    y = [self addCard:@"Aim assist" key:@"aimToggle" page:aim y:y onChange:^(BOOL on) {
        SRConfig.shared.aimToggle = on;
        [SRConfig.shared save];
    }];
    y = [self addSlider:@"FOV" key:@"aimFov" min:40 max:600 fmt:@"%.0f" page:aim y:y onChange:^(CGFloat v) {
        SRConfig.shared.aimFov = v;
        [SRConfig.shared save];
    }];
    y = [self addSlider:@"Suavizado" key:@"aimSmooth" min:1 max:12 fmt:@"%.1f" page:aim y:y onChange:^(CGFloat v) {
        SRConfig.shared.aimSmooth = v;
        [SRConfig.shared save];
    }];
    y = [self addInfo:@"Suavizado alto = más discreto. No lo pongas en 1 si no quieres que se note."
               page:aim y:y];
    [self finishPage:aim y:y];

    // ================= 3 · TOOLS =================
    UIScrollView *tools = [self newPage];
    y = 4.0;
    y = [self addButton:@"Recargar offsets" page:tools y:y handler:^{ [wself reloadOffsets]; }];
    y = [self addCard:@"Modo DEMO" key:@"demo" page:tools y:y onChange:^(BOOL on) {
        SRConfig.shared.demoMode = on;
    }];
    y = [self addButton:@"Centrar menú" page:tools y:y handler:^{
        wself.panelDragged = NO;
        [wself layoutPanel];
    }];
    y = [self addStatusRow:tools y:y];
    [self finishPage:tools y:y];

    // ================= 4 · AJUSTES =================
    UIScrollView *cfg = [self newPage];
    y = 4.0;
    y = [self addSlider:@"Tamaño del menú" key:@"menuScale" min:0.85 max:1.25 fmt:@"%.2f" page:cfg y:y
               onChange:^(CGFloat v) {
        wself.menuScale = v;
        wself.panelDragged = NO;
        [wself layoutPanel];
    }];
    y = [self addButton:@"Restablecer ajustes" page:cfg y:y handler:^{ [wself resetAll]; }];
    y = [self addInfo:@"3 dedos: abrir / cerrar.\nArrastra desde el título para moverlo.\nStream mode oculta el ESP y el botón flotante."
               page:cfg y:y];
    [self finishPage:cfg y:y];
}

#pragma mark - Filas

- (CGFloat)addCard:(NSString *)title key:(NSString *)key page:(UIScrollView *)page y:(CGFloat)y
          onChange:(void (^)(BOOL))cb
{
    CGFloat w = [self contentW];

    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(kMargin, y, w, kCardH)];
    card.backgroundColor = SRCardColor();
    card.layer.cornerRadius = 13;
    card.layer.cornerCurve = kCACornerCurveContinuous;

    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(12, 0, w - 12 - 56, kCardH)];
    l.text = title;
    l.textColor = [UIColor colorWithWhite:0.95 alpha:1];
    l.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.8;
    [card addSubview:l];

    SRPill *p = [[SRPill alloc] initWithFrame:CGRectMake(w - 12 - 44, (kCardH - 25) / 2.0, 44, 25)];
    objc_setAssociatedObject(p, "cb", cb, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(p, "key", key, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [p addTarget:self action:@selector(pillChanged:) forControlEvents:UIControlEventValueChanged];

    NSUserDefaults *ud = [self defaults];
    if ([ud objectForKey:key]) [p setOn:[ud boolForKey:key] animated:NO];

    [card addSubview:p];
    [page addSubview:card];

    return y + kCardH + 8;
}

- (CGFloat)addSlider:(NSString *)title key:(NSString *)key min:(CGFloat)mn max:(CGFloat)mx
                fmt:(NSString *)fmt page:(UIScrollView *)page y:(CGFloat)y
           onChange:(void (^)(CGFloat))cb
{
    CGFloat w = [self contentW];
    CGFloat h = 58.0;

    UIView *card = [[UIView alloc] initWithFrame:CGRectMake(kMargin, y, w, h)];
    card.backgroundColor = SRCardColor();
    card.layer.cornerRadius = 13;
    card.layer.cornerCurve = kCACornerCurveContinuous;

    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(12, 8, w - 90, 16)];
    l.text = title;
    l.textColor = [UIColor colorWithWhite:0.95 alpha:1];
    l.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightMedium];
    [card addSubview:l];

    UILabel *val = [[UILabel alloc] initWithFrame:CGRectMake(w - 74, 8, 62, 16)];
    val.textAlignment = NSTextAlignmentRight;
    val.textColor = SRAccent();
    val.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightSemibold];
    [card addSubview:val];

    UISlider *s = [[UISlider alloc] initWithFrame:CGRectMake(12, 26, w - 24, 26)];
    s.minimumValue = mn;
    s.maximumValue = mx;
    s.minimumTrackTintColor = SRAccent();
    s.maximumTrackTintColor = [UIColor colorWithWhite:1 alpha:0.15];
    objc_setAssociatedObject(s, "cb", cb, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(s, "key", key, OBJC_ASSOCIATION_COPY_NONATOMIC);
    objc_setAssociatedObject(s, "val", val, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(s, "fmt", fmt, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [s addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [card addSubview:s];

    NSUserDefaults *ud = [self defaults];
    if ([key isEqualToString:@"aimFov"])         s.value = SRConfig.shared.aimFov;
    else if ([key isEqualToString:@"aimSmooth"]) s.value = SRConfig.shared.aimSmooth;
    else if ([key isEqualToString:@"menuScale"]) s.value = [ud doubleForKey:key] > 0 ? [ud doubleForKey:key] : 1.0;

    val.text = [NSString stringWithFormat:fmt, s.value];

    [page addSubview:card];
    return y + h + 8;
}

- (CGFloat)addButton:(NSString *)title page:(UIScrollView *)page y:(CGFloat)y handler:(void (^)(void))handler
{
    CGFloat w = [self contentW];

    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.frame = CGRectMake(kMargin, y, w, 40);
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:12.5];
    [b setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    b.backgroundColor = [SRAccent() colorWithAlphaComponent:0.20];
    b.layer.cornerRadius = 13;
    b.layer.cornerCurve = kCACornerCurveContinuous;
    b.layer.borderWidth = 1.0;
    b.layer.borderColor = [SRAccent() colorWithAlphaComponent:0.6].CGColor;
    objc_setAssociatedObject(b, "cb", handler, OBJC_ASSOCIATION_COPY_NONATOMIC);
    [b addTarget:self action:@selector(buttonTapped:) forControlEvents:UIControlEventTouchUpInside];

    [page addSubview:b];
    return y + 40 + 8;
}

- (CGFloat)addInfo:(NSString *)text page:(UIScrollView *)page y:(CGFloat)y
{
    CGFloat w = [self contentW];

    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(kMargin + 2, y, w - 4, 0)];
    l.text = text;
    l.numberOfLines = 0;
    l.textColor = [UIColor colorWithWhite:0.6 alpha:1];
    l.font = [UIFont systemFontOfSize:10.5];
    CGSize fit = [l sizeThatFits:CGSizeMake(w - 4, 220)];
    l.frame = CGRectMake(kMargin + 2, y, w - 4, fit.height);
    [page addSubview:l];

    return y + fit.height + 10;
}

- (CGFloat)addStatusRow:(UIScrollView *)page y:(CGFloat)y
{
    CGFloat w = [self contentW];

    UILabel *l = [[UILabel alloc] initWithFrame:CGRectMake(kMargin + 2, y, w - 4, 16)];
    l.text = @"Estado: ...";
    l.textColor = [UIColor colorWithWhite:0.75 alpha:1];
    l.font = [UIFont systemFontOfSize:10.5];
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.75;
    [page addSubview:l];
    [self.statusLabels addObject:l];

    return y + 18;
}

#pragma mark - Acciones de las filas

- (void)pillChanged:(SRPill *)p
{
    NSString *key = objc_getAssociatedObject(p, "key");
    void (^cb)(BOOL) = (void (^)(BOOL))objc_getAssociatedObject(p, "cb");

    NSUserDefaults *ud = [self defaults];
    if (key) [ud setBool:p.on forKey:key];
    [ud synchronize];

    if (cb) cb(p.on);
    [self haptic];
}

- (void)sliderChanged:(UISlider *)s
{
    UILabel *val = objc_getAssociatedObject(s, "val");
    NSString *fmt = objc_getAssociatedObject(s, "fmt");
    NSString *key = objc_getAssociatedObject(s, "key");
    void (^cb)(CGFloat) = (void (^)(CGFloat))objc_getAssociatedObject(s, "cb");

    if (fmt) val.text = [NSString stringWithFormat:fmt, s.value];

    NSUserDefaults *ud = [self defaults];
    if (key) [ud setDouble:s.value forKey:key];

    if (cb) cb(s.value);
}

- (void)buttonTapped:(UIButton *)b
{
    void (^cb)(void) = (void (^)(void))objc_getAssociatedObject(b, "cb");
    [self haptic];
    if (cb) cb();
}

#pragma mark - Pestañas

- (void)tabTapped:(UIButton *)b
{
    [self selectTab:b.tag];
    [self haptic];
}

- (void)selectTab:(NSInteger)idx
{
    NSArray<NSString *> *names = @[@"Misc", @"ESP", @"Aim", @"Tools", @"Ajustes"];
    if (idx < 0 || idx >= (NSInteger)self.pages.count) return;

    self.currentTab = idx;

    for (NSInteger i = 0; i < (NSInteger)self.pages.count; i++) {
        BOOL sel = (i == idx);
        self.pages[i].hidden = !sel;

        UIButton *btn = self.tabButtons[i];
        btn.backgroundColor = sel ? [SRAccent() colorWithAlphaComponent:0.18] : UIColor.clearColor;
        btn.tintColor = sel ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.5];
    }

    self.sectionTitleLabel.text = names[idx];
    [self refreshStatuses];
}

#pragma mark - Estado / acciones

- (void)statusTick:(NSTimer *)t
{
    if (self.panelOpen) [self refreshStatuses];
}

- (void)refreshStatuses
{
    if (self.statusLabels.count == 0) return;

    SREngine *e = SREngine.shared;
    NSString *txt;
    UIColor *col;

    if ([e hasLiveGame]) {
        txt = @"Estado: offsets OK · leyendo partida";
        col = [UIColor colorWithRed:0.3 green:0.95 blue:0.45 alpha:1];
    } else if (SRConfig.shared.demoMode) {
        txt = @"Estado: MODO DEMO (offsets a 0)";
        col = [UIColor colorWithRed:1 green:0.8 blue:0.2 alpha:1];
    } else {
        txt = @"Estado: esperando partida / offsets no válidos";
        col = [UIColor colorWithWhite:0.7 alpha:1];
    }

    if (self.streamMode) txt = [txt stringByAppendingString:@"  ·  STREAM ON"];

    for (UILabel *l in self.statusLabels) {
        l.text = txt;
        l.textColor = col;
    }
}

- (void)reloadOffsets
{
    [SRConfig.shared load];
    [self applySavedSettings];
    [self refreshStatuses];
}

- (void)resetAll
{
    NSUserDefaults *ud = [self defaults];
    for (NSString *k in @[@"box", @"skel", @"line", @"name", @"dist", @"hp", @"team",
                          @"aimToggle", @"aimFov", @"aimSmooth", @"haptic", @"fab",
                          @"stream", @"demo", @"menuScale"]) {
        [ud removeObjectForKey:k];
    }
    [ud synchronize];

    self.menuScale = 1.0;
    self.panelDragged = NO;

    [self applySavedSettings];
    [self layoutPanel];
}

#pragma mark - Ajustes guardados

- (void)applySavedSettings
{
    NSUserDefaults *ud = [self defaults];

    NSDictionary *def = @{
        @"box": @YES, @"skel": @YES, @"line": @NO, @"name": @YES, @"dist": @YES,
        @"hp": @YES, @"team": @NO, @"aimToggle": @NO, @"haptic": @YES, @"fab": @NO,
        @"stream": @NO, @"demo": @NO, @"menuScale": @1.0,
    };
    for (NSString *k in def) {
        if (![ud objectForKey:k]) [ud setObject:def[k] forKey:k];
    }
    [ud synchronize];

    SREngine *e = SREngine.shared;
    e.enableBox       = [ud boolForKey:@"box"];
    e.enableSkeleton  = [ud boolForKey:@"skel"];
    e.enableLine      = [ud boolForKey:@"line"];
    e.enableName      = [ud boolForKey:@"name"];
    e.enableDistance  = [ud boolForKey:@"dist"];
    e.enableHealth    = [ud boolForKey:@"hp"];
    e.showTeammates   = [ud boolForKey:@"team"];

    SRConfig *c = SRConfig.shared;
    c.aimToggle = [ud boolForKey:@"aimToggle"];
    c.demoMode  = [ud boolForKey:@"demo"];
    if ([ud objectForKey:@"aimFov"])    c.aimFov    = [ud doubleForKey:@"aimFov"];
    if ([ud objectForKey:@"aimSmooth"]) c.aimSmooth = [ud doubleForKey:@"aimSmooth"];
    if (c.aimFov <= 0)    c.aimFov = 180.0;
    if (c.aimSmooth <= 0) c.aimSmooth = 3.0;

    double scale = [ud doubleForKey:@"menuScale"];
    self.menuScale = (scale >= 0.85 && scale <= 1.25) ? scale : 1.0;

    [self syncControls];
    [self updateFabVisibility];
    [self layoutPanel];
    [self applyStreamMode];
}

- (void)syncControls
{
    NSUserDefaults *ud = [self defaults];
    for (UIScrollView *page in self.pages) {
        [self syncControlsIn:page ud:ud];
    }
}

- (void)syncControlsIn:(UIView *)view ud:(NSUserDefaults *)ud
{
    for (UIView *sub in view.subviews) {
        if ([sub isKindOfClass:SRPill.class]) {
            SRPill *p = (SRPill *)sub;
            NSString *key = objc_getAssociatedObject(p, "key");
            if (key && [ud objectForKey:key]) [p setOn:[ud boolForKey:key] animated:NO];
        } else if ([sub isKindOfClass:UISlider.class]) {
            UISlider *s = (UISlider *)sub;
            NSString *key = objc_getAssociatedObject(s, "key");
            UILabel *val = objc_getAssociatedObject(s, "val");
            NSString *fmt = objc_getAssociatedObject(s, "fmt");
            if ([key isEqualToString:@"aimFov"])         s.value = SRConfig.shared.aimFov;
            else if ([key isEqualToString:@"aimSmooth"]) s.value = SRConfig.shared.aimSmooth;
            else if ([key isEqualToString:@"menuScale"]) s.value = self.menuScale;
            if (fmt) val.text = [NSString stringWithFormat:fmt, s.value];
        }
        [self syncControlsIn:sub ud:ud];
    }
}

#pragma mark - Stream mode / botón flotante

- (void)applyStreamMode
{
    BOOL on = [[self defaults] boolForKey:@"stream"];
    SROverlay.shared.hideESP = on;

    if (on && self.panelOpen) [self closePanel];

    [self updateFabVisibility];
    [self refreshStatuses];
}

- (void)updateFabVisibility
{
    if (!self.container) return;

    BOOL want = [[self defaults] boolForKey:@"fab"] && !self.streamMode;

    if (want && !self.fab) {
        CGFloat side = 54;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        b.frame = CGRectMake(self.container.bounds.size.width - side - 14, 92, side, side);

        NSString *path = [SRConfig resourcePath:@"logo.png"];
        UIImage *img = path ? [UIImage imageWithContentsOfFile:path] : nil;
        [b setImage:img forState:UIControlStateNormal];
        b.imageView.contentMode = UIViewContentModeScaleAspectFill;
        b.layer.cornerRadius = side / 2.0;
        b.clipsToBounds = YES;
        b.layer.borderWidth = 2.0;
        b.layer.borderColor = [SRAccent() colorWithAlphaComponent:0.95].CGColor;
        b.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.85];
        b.alpha = 0.9;

        [b addTarget:self action:@selector(toggleMenu) forControlEvents:UIControlEventTouchUpInside];

        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handleFabPan:)];
        [b addGestureRecognizer:pan];

        [self.container addSubview:b];
        [self.container.interactiveViews addObject:b];
        self.fab = b;
    }

    self.fab.hidden = !want;
}

- (void)handleFabPan:(UIPanGestureRecognizer *)g
{
    UIView *v = g.view;
    CGPoint t = [g translationInView:self.container];

    if (g.state == UIGestureRecognizerStateBegan) {
        self.dragStartCenter = v.center;
    } else if (g.state == UIGestureRecognizerStateChanged) {
        CGPoint c = CGPointMake(self.dragStartCenter.x + t.x, self.dragStartCenter.y + t.y);
        CGSize s = self.container.bounds.size;
        c.x = MAX(30, MIN(s.width - 30, c.x));
        c.y = MAX(50, MIN(s.height - 30, c.y));
        v.center = c;
    }
}

@end
