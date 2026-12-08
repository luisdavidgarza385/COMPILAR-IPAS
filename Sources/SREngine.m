#import "SREngine.h"
#import "SRConfig.h"
#import "SRMemory.h"
#import <QuartzCore/QuartzCore.h>
#import <math.h>

#define SR_MAX_ENTITIES 128
#define SR_MAX_DISTANCE_DEFAULT 400.0f

static inline float sr_clampf(float v, float lo, float hi)
{
    return v < lo ? lo : (v > hi ? hi : v);
}

static inline SRVec3 sr_sub(SRVec3 a, SRVec3 b) { return (SRVec3){a.x - b.x, a.y - b.y, a.z - b.z}; }
static inline float  sr_len(SRVec3 a) { return sqrtf(a.x * a.x + a.y * a.y + a.z * a.z); }
static inline SRVec3 sr_lerp3(SRVec3 a, SRVec3 b, float t)
{
    return (SRVec3){a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t};
}

/// World -> Screen con la view-projection matrix del juego.
/// `transpose` corrige el orden de la matriz segun el dump que estes usando.
static BOOL sr_world_to_screen(const float m[16], SRVec3 p, CGSize size, CGPoint *out, BOOL transpose)
{
    float cx, cy, cz, cw;
    if (transpose) {
        cx = m[0] * p.x + m[1] * p.y + m[2]  * p.z + m[3];
        cy = m[4] * p.x + m[5] * p.y + m[6]  * p.z + m[7];
        cz = m[8] * p.x + m[9] * p.y + m[10] * p.z + m[11];
        cw = m[12] * p.x + m[13] * p.y + m[14] * p.z + m[15];
    } else {
        cx = m[0] * p.x + m[4] * p.y + m[8]  * p.z + m[12];
        cy = m[1] * p.x + m[5] * p.y + m[9]  * p.z + m[13];
        cz = m[2] * p.x + m[6] * p.y + m[10] * p.z + m[14];
        cw = m[3] * p.x + m[7] * p.y + m[11] * p.z + m[15];
    }
    if (cw < 0.05f) return NO;
    float nx = cx / cw;
    float ny = cy / cw;
    if (nx < -1.6f || nx > 1.6f || ny < -1.6f || ny > 1.6f) return NO;
    out->x = (nx * 0.5f + 0.5f) * size.width;
    out->y = (-ny * 0.5f + 0.5f) * size.height;
    return YES;
}

@interface SREngine ()
@property (nonatomic, assign) uintptr_t matrixCache;
@property (nonatomic, assign) uintptr_t matchCache;
@end

@implementation SREngine

+ (instancetype)shared
{
    static SREngine *e;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        e = [SREngine new];
        e.enableBox = YES;
        e.enableSkeleton = YES;
        e.enableLine = NO;
        e.enableName = YES;
        e.enableDistance = YES;
        e.enableHealth = YES;
        e.showTeammates = NO;
        e.maxDistance = SR_MAX_DISTANCE_DEFAULT;
        e.crosshair = CGPointZero;
    });
    return e;
}

#pragma mark - Memoria del juego

- (uintptr_t)matchBase
{
    SRConfig *cfg = SRConfig.shared;
    uintptr_t img = SRImageBase(cfg.imageName.UTF8String);
    if (!img) return 0;
    if (cfg.matchChain.count == 0) return 0;

    uint64_t chain[16];
    NSUInteger n = MIN(cfg.matchChain.count, (NSUInteger)16);
    for (NSUInteger i = 0; i < n; i++) chain[i] = cfg.matchChain[i].unsignedLongLongValue;

    uintptr_t base = SRFollowChain(img, chain, (int)n);
    _matchCache = base;
    return base;
}

- (BOOL)hasLiveGame
{
    SRConfig *cfg = SRConfig.shared;
    if (cfg.matchChain.count == 0) return NO;
    if (cfg.entityListOff == 0 && cfg.localPlayerOff == 0) return NO;
    return [self matchBase] != 0;
}

- (BOOL)readMatrix:(float[16])m
{
    SRConfig *cfg = SRConfig.shared;
    if (cfg.matrixOff == 0) return NO;
    uintptr_t match = [self matchBase];
    if (!match) return NO;

    uintptr_t field = match + cfg.matrixOff;
    uintptr_t ptr = SRReadPtr(field);
    uintptr_t src = (ptr && SRIsReadable(ptr, 64)) ? ptr : field;
    if (!SRIsReadable(src, 64)) return NO;
    _matrixCache = src;
    return SRReadMem(src, m, sizeof(float) * 16);
}

- (SRVec3)localPosition
{
    SRConfig *cfg = SRConfig.shared;
    uintptr_t match = [self matchBase];
    if (!match) return (SRVec3){0, 0, 0};
    uintptr_t local = SRReadPtr(match + cfg.localPlayerOff);
    SRVec3 v = {0, 0, 0};
    if (local && cfg.posOff) {
        SRReadVec3(local + cfg.posOff, (float *)&v);
    }
    return v;
}

#pragma mark - Tick

- (SRSnapshot *)tickWithScreenSize:(CGSize)size
{
    SRSnapshot *snap = [SRSnapshot new];
    snap.screenSize = size;
    snap.gameReady = [self hasLiveGame];

    SRConfig *cfg = SRConfig.shared;
    float matrix[16];
    BOOL haveMatrix = [self readMatrix:matrix];

    if (!haveMatrix) {
        snap.targets = (cfg.demoMode && !snap.gameReady) ? [self demoTargetsForSize:size] : @[];
        return snap;
    }

    uintptr_t match = [self matchBase];
    if (!match) {
        snap.targets = (cfg.demoMode && !snap.gameReady) ? [self demoTargetsForSize:size] : @[];
        return snap;
    }

    uintptr_t local = cfg.localPlayerOff ? SRReadPtr(match + cfg.localPlayerOff) : 0;
    SRVec3 localPos = [self localPosition];
    int32_t localTeam = 0;
    if (local && cfg.teamOff) localTeam = SRReadInt(local + cfg.teamOff);

    // Lista de jugadores: soporta List<T> (array en +0x10, count en +0x18) y array plano.
    uintptr_t arrayPtr = 0;
    int32_t count = 0;
    uintptr_t listField = cfg.entityListOff ? (match + cfg.entityListOff) : 0;
    if (listField) {
        uintptr_t list = SRReadPtr(listField);
        if (list) {
            arrayPtr = SRReadPtr(list + 0x10);
            count = SRReadInt(list + 0x18);
        }
        if ((count <= 0 || count > SR_MAX_ENTITIES) && cfg.entityCountOff) {
            count = SRReadInt(match + cfg.entityCountOff);
            arrayPtr = list ? list : SRReadPtr(listField);
        }
    }

    NSMutableArray<SRTarget *> *out = [NSMutableArray array];
    if (arrayPtr && count > 0 && count <= SR_MAX_ENTITIES) {
        for (int32_t i = 0; i < count; i++) {
            uintptr_t ent = SRReadPtr(arrayPtr + (uintptr_t)i * cfg.entityStride);
            if (!ent || ent == local) continue;
            if (cfg.deadOff && SRReadInt(ent + cfg.deadOff) != 0) continue;

            SRTarget *t = [self targetFromEntity:ent matrix:matrix size:size localPos:localPos localTeam:localTeam];
            if (t) [out addObject:t];
        }
    }

    if (out.count == 0 && cfg.demoMode && !snap.gameReady) {
        snap.targets = [self demoTargetsForSize:size];
        return snap;
    }

    snap.targets = out;
    return snap;
}

- (SRTarget *)targetFromEntity:(uintptr_t)ent
                        matrix:(const float *)matrix
                          size:(CGSize)size
                      localPos:(SRVec3)localPos
                     localTeam:(int32_t)localTeam
{
    SRConfig *cfg = SRConfig.shared;

    SRVec3 pos = {0, 0, 0}, head = {0, 0, 0};
    if (!cfg.posOff || !SRReadVec3(ent + cfg.posOff, (float *)&pos)) return nil;
    if (cfg.headOff && SRReadVec3(ent + cfg.headOff, (float *)&head)) {
        // ok, cabeza real
    } else {
        head = (SRVec3){pos.x, pos.y + 1.65f, pos.z};
    }

    SRVec3 cam = (localPos.x == 0 && localPos.y == 0 && localPos.z == 0) ? head : localPos;
    float dist = sr_len(sr_sub(pos, cam));
    if (dist <= 0.1f || dist > self.maxDistance) return nil;

    CGPoint bottom, top;
    BOOL tr = SRConfig.shared.matrixTranspose;
    if (!sr_world_to_screen(matrix, pos, size, &bottom, tr)) return nil;
    if (!sr_world_to_screen(matrix, head, size, &top, tr)) return nil;

    CGFloat h = fabs(bottom.y - top.y);
    if (h < 6 || h > size.height * 1.2) return nil;
    CGFloat w = h * 0.52;

    SRTarget *t = [SRTarget new];
    t.box = CGRectMake(top.x - w / 2, top.y, w, h);
    t.lineStart = CGPointMake(size.width / 2, size.height);
    t.lineEnd = CGPointMake(top.x, bottom.y);
    t.worldPos = pos;

    int32_t team = cfg.teamOff ? SRReadInt(ent + cfg.teamOff) : 0;
    t.isTeammate = (team != 0 && team == localTeam);
    t.isKnocked = cfg.knockedOff ? (SRReadInt(ent + cfg.knockedOff) != 0) : NO;

    t.health = cfg.healthOff ? SRReadFloat(ent + cfg.healthOff) : 100.f;
    t.maxHealth = cfg.maxHealthOff ? SRReadFloat(ent + cfg.maxHealthOff) : 100.f;
    if (t.maxHealth <= 0) t.maxHealth = 100.f;

    if (cfg.nameOff) {
        char buf[64] = {0};
        uintptr_t namePtr = SRReadPtr(ent + cfg.nameOff);
        if (namePtr && SRReadUnityString(namePtr, buf, sizeof(buf))) {
            t.name = [NSString stringWithUTF8String:buf];
        }
    }
    if (!t.name.length) t.name = [NSString stringWithFormat:@"Player %lu", (unsigned long)(ent & 0xFFF)];

    t.distance = dist;
    t.joints = [self jointsForBox:t.box];
    return t;
}

/// Huesos aproximados calculados en pantalla a partir de la caja.
/// Si luego tienes offsets de huesos reales (head/neck/pelvis), los metes
/// y aqui se usan tal cual.
- (NSArray<NSValue *> *)jointsForBox:(CGRect)box
{
    CGFloat x = CGRectGetMidX(box);
    CGFloat top = CGRectGetMinY(box);
    CGFloat h = CGRectGetHeight(box);
    CGFloat w = CGRectGetWidth(box);

    CGPoint p[SRBoneCount];
    p[SRBoneHead]      = CGPointMake(x, top + h * 0.06);
    p[SRBoneNeck]      = CGPointMake(x, top + h * 0.14);
    p[SRBoneChest]     = CGPointMake(x, top + h * 0.32);
    p[SRBonePelvis]    = CGPointMake(x, top + h * 0.52);
    p[SRBoneLShoulder] = CGPointMake(x - w * 0.26, top + h * 0.34);
    p[SRBoneRShoulder] = CGPointMake(x + w * 0.26, top + h * 0.34);
    p[SRBoneLElbow]    = CGPointMake(x - w * 0.34, top + h * 0.48);
    p[SRBoneRElbow]    = CGPointMake(x + w * 0.34, top + h * 0.48);
    p[SRBoneLHip]      = CGPointMake(x - w * 0.16, top + h * 0.54);
    p[SRBoneRHip]      = CGPointMake(x + w * 0.16, top + h * 0.54);
    p[SRBoneLKnee]     = CGPointMake(x - w * 0.18, top + h * 0.76);
    p[SRBoneRKnee]     = CGPointMake(x + w * 0.18, top + h * 0.76);
    p[SRBoneLFoot]     = CGPointMake(x - w * 0.18, top + h * 0.98);
    p[SRBoneRFoot]     = CGPointMake(x + w * 0.18, top + h * 0.98);

    NSMutableArray *arr = [NSMutableArray arrayWithCapacity:SRBoneCount];
    for (int i = 0; i < SRBoneCount; i++) [arr addObject:[NSValue valueWithCGPoint:p[i]]];
    return arr;
}

#pragma mark - Demo (para probar el overlay sin offsets)

- (NSArray<SRTarget *> *)demoTargetsForSize:(CGSize)size
{
    if (size.width < 10 || size.height < 10) return @[];
    double t = CACurrentMediaTime();
    NSMutableArray *arr = [NSMutableArray array];

    for (int i = 0; i < 3; i++) {
        CGFloat phase = t * (0.6 + i * 0.15) + i * 2.1;
        CGFloat cx = size.width * (0.28 + 0.2 * i) + sin(phase) * size.width * 0.06;
        CGFloat h = size.height * (0.22 + i * 0.03);
        CGFloat w = h * 0.52;
        CGFloat top = size.height * 0.30 + cos(phase) * 30;

        SRTarget *tg = [SRTarget new];
        tg.box = CGRectMake(cx - w / 2, top, w, h);
        tg.lineStart = CGPointMake(size.width / 2, size.height);
        tg.lineEnd = CGPointMake(cx, top + h);
        tg.name = [NSString stringWithFormat:@"DEMO %d", i + 1];
        tg.distance = 12.0f + i * 27.0f;
        tg.health = 100.f - i * 24.f;
        tg.maxHealth = 100.f;
        tg.isTeammate = (i == 2);
        tg.worldPos = (SRVec3){0, 0, 0};
        tg.joints = [self jointsForBox:tg.box];
        [arr addObject:tg];
    }
    return arr;
}

#pragma mark - AIM

- (void)runAimAssist
{
    SRConfig *cfg = SRConfig.shared;
    if (!cfg.aimToggle || cfg.rotationOff == 0) return;

    uintptr_t match = [self matchBase];
    if (!match) return;
    uintptr_t local = cfg.localPlayerOff ? SRReadPtr(match + cfg.localPlayerOff) : 0;
    if (!local) return;

    SRSnapshot *snap = [self tickWithScreenSize:UIScreen.mainScreen.bounds.size];
    SRTarget *best = nil;
    CGFloat bestDist = cfg.aimFov;

    for (SRTarget *t in snap.targets) {
        if (t.isTeammate) continue;
        CGFloat d = hypot(CGRectGetMidX(t.box) - snap.screenSize.width / 2,
                          CGRectGetMidY(t.box) - snap.screenSize.height / 2);
        if (d < bestDist) { bestDist = d; best = t; }
    }
    if (!best) return;

    SRVec3 origin = [self localPosition];
    SRVec3 v = sr_sub(best.worldPos, origin);
    float yaw = atan2f(v.x, v.z) * (180.f / M_PI);
    float pitch = -atan2f(v.y, sqrtf(v.x * v.x + v.z * v.z)) * (180.f / M_PI);

    float rot[3] = {0, 0, 0};
    if (!SRReadMem(local + cfg.rotationOff, rot, sizeof(rot))) return;

    float k = sr_clampf(1.0f / MAX(cfg.aimSmooth, 1.0f), 0.02f, 1.0f);
    float dy = yaw - rot[1];
    while (dy > 180.f) dy -= 360.f;
    while (dy < -180.f) dy += 360.f;
    rot[1] += dy * k;
    rot[0] += (pitch - rot[0]) * k;

    SRWriteMem(local + cfg.rotationOff, rot, sizeof(rot));
}

@end
