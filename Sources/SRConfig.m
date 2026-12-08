#import "SRConfig.h"
#include <stdlib.h>
#import "SRMemory.h"

static NSString *const kSRDefaultsSuite = @"com.sensireyes.esp";

/// Acepta "0x1234AB", "1234AB" con 0x o numeros normales del plist.
static uint64_t SRParseNum(id v)
{
    if ([v isKindOfClass:NSString.class]) {
        NSString *s = [(NSString *)v stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!s.length) return 0;
        return strtoull(s.UTF8String, NULL, 0);
    }
    if ([v isKindOfClass:NSNumber.class]) return [(NSNumber *)v unsignedLongLongValue];
    return 0;
}

@implementation SRConfig

+ (instancetype)shared
{
    static SRConfig *cfg;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cfg = [SRConfig new]; [cfg load]; });
    return cfg;
}

+ (NSString *)supportPath
{
    NSArray *candidates = @[
        @"/var/jb/Library/Application Support/SensiReyes",
        @"/Library/Application Support/SensiReyes",
        @"/usr/lib/SensiReyes",
    ];
    NSFileManager *fm = NSFileManager.defaultManager;
    for (NSString *p in candidates) {
        if ([fm fileExistsAtPath:p]) return p;
    }
    NSString *fallback = @"/var/mobile/Library/Application Support/SensiReyes";
    [fm createDirectoryAtPath:fallback withIntermediateDirectories:YES attributes:nil error:nil];
    return fallback;
}

+ (NSString *)resourcePath:(NSString *)name
{
    NSArray *dirs = @[
        [[self supportPath] stringByAppendingPathComponent:@"Resources"],
        [self supportPath],
        @"/var/jb/usr/lib/SensiReyes",
    ];
    for (NSString *d in dirs) {
        NSString *full = [d stringByAppendingPathComponent:name];
        if ([NSFileManager.defaultManager fileExistsAtPath:full]) return full;
    }
    return nil;
}

- (void)load
{
    // --- defaults (editables desde offsets.plist) ---
    _imageName        = @"UnityFramework";
    _matchChain       = @[];
    _localPlayerOff   = 0;
    _entityListOff    = 0;
    _entityCountOff   = 0;
    _matrixOff        = 0;
    _cameraOff        = 0;
    _entityStride     = 0x8;
    _posOff           = 0x0;
    _headOff          = 0x0;
    _healthOff        = 0x0;
    _maxHealthOff     = 0x0;
    _nameOff          = 0x0;
    _teamOff          = 0x0;
    _deadOff          = 0x0;
    _knockedOff       = 0x0;
    _rotationOff      = 0x0;
    _matrixTranspose  = NO;
    _demoMode         = YES;
    _aimFov           = 180.f;
    _aimSmooth        = 3.0f;
    _aimToggle        = NO;

    NSString *plist = [[SRConfig supportPath] stringByAppendingPathComponent:@"offsets.plist"];
    NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:plist];
    if (!d) {
        // tambien acepta offsets.json
        NSString *jsonPath = [[SRConfig supportPath] stringByAppendingPathComponent:@"offsets.json"];
        NSData *jd = [NSData dataWithContentsOfFile:jsonPath];
        if (jd) d = [NSJSONSerialization JSONObjectWithData:jd options:0 error:nil];
    }
    if ([d isKindOfClass:NSDictionary.class]) {
        id v = nil;
        if ((v = d[@"imageName"]))      _imageName = [v description];
        if ((v = d[@"matchChain"])) {
            NSMutableArray *chain = [NSMutableArray array];
            for (id o in v) [chain addObject:@(SRParseNum(o))];
            _matchChain = chain;
        }
        if ((v = d[@"localPlayerOff"])) _localPlayerOff = SRParseNum(v);
        if ((v = d[@"entityListOff"]))  _entityListOff  = SRParseNum(v);
        if ((v = d[@"entityCountOff"])) _entityCountOff = SRParseNum(v);
        if ((v = d[@"matrixOff"]))      _matrixOff      = SRParseNum(v);
        if ((v = d[@"cameraOff"]))      _cameraOff      = SRParseNum(v);
        if ((v = d[@"entityStride"]))   _entityStride   = SRParseNum(v);
        if ((v = d[@"posOff"]))         _posOff         = SRParseNum(v);
        if ((v = d[@"headOff"]))        _headOff        = SRParseNum(v);
        if ((v = d[@"healthOff"]))      _healthOff      = SRParseNum(v);
        if ((v = d[@"maxHealthOff"]))   _maxHealthOff   = SRParseNum(v);
        if ((v = d[@"nameOff"]))        _nameOff        = SRParseNum(v);
        if ((v = d[@"teamOff"]))        _teamOff        = SRParseNum(v);
        if ((v = d[@"deadOff"]))        _deadOff        = SRParseNum(v);
        if ((v = d[@"knockedOff"]))     _knockedOff     = SRParseNum(v);
        if ((v = d[@"rotationOff"]))    _rotationOff    = SRParseNum(v);
        if ((v = d[@"matrixTranspose"])) _matrixTranspose = [v boolValue];
        if ((v = d[@"demoMode"]))       _demoMode       = [v boolValue];
        if ((v = d[@"aimFov"]))         _aimFov         = [v doubleValue];
        if ((v = d[@"aimSmooth"]))      _aimSmooth      = [v doubleValue];
    }

    NSUserDefaults *ud = [[NSUserDefaults alloc] initWithSuiteName:kSRDefaultsSuite];
    if ([ud objectForKey:@"aimFov"])    _aimFov    = [ud doubleForKey:@"aimFov"];
    if ([ud objectForKey:@"aimSmooth"]) _aimSmooth = [ud doubleForKey:@"aimSmooth"];
    if ([ud objectForKey:@"aimToggle"]) _aimToggle = [ud boolForKey:@"aimToggle"];
    NSLog(@"[SensiReyes] config: image=%@ chain=%@ stride=0x%llx demo=%d",
          _imageName, _matchChain, _entityStride, _demoMode);
}

- (void)save
{
    NSUserDefaults *ud = [[NSUserDefaults alloc] initWithSuiteName:kSRDefaultsSuite];
    [ud setDouble:_aimFov forKey:@"aimFov"];
    [ud setDouble:_aimSmooth forKey:@"aimSmooth"];
    [ud setBool:_aimToggle forKey:@"aimToggle"];
    [ud synchronize];
}

- (void)reload
{
    [[NSNotificationCenter defaultCenter] postNotificationName:@"SRSettingsChanged" object:nil];
}

@end
