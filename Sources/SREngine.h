//
//  SREngine.h
//  Sensi Reyes
//
//  Motor: lee memoria del juego, calcula world-to-screen y produce un
//  snapshot (cajas, huesos, nombres, distancia, vida) que el overlay pinta.
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

typedef struct { float x, y, z; } SRVec3;

typedef NS_ENUM(NSInteger, SRBoneIndex) {
    SRBoneHead = 0,
    SRBoneNeck,
    SRBoneChest,
    SRBonePelvis,
    SRBoneLShoulder,
    SRBoneRShoulder,
    SRBoneLElbow,
    SRBoneRElbow,
    SRBoneLHip,
    SRBoneRHip,
    SRBoneLKnee,
    SRBoneRKnee,
    SRBoneLFoot,
    SRBoneRFoot,
    SRBoneCount
};

@interface SRTarget : NSObject
@property (nonatomic, assign) CGRect  box;
@property (nonatomic, assign) CGPoint lineStart;
@property (nonatomic, assign) CGPoint lineEnd;
@property (nonatomic, assign) SRVec3  worldPos;
@property (nonatomic, strong) NSArray<NSValue *> *joints; // SRBoneCount puntos
@property (nonatomic, copy)   NSString *name;
@property (nonatomic, assign) float distance;
@property (nonatomic, assign) float health;
@property (nonatomic, assign) float maxHealth;
@property (nonatomic, assign) BOOL  isTeammate;
@property (nonatomic, assign) BOOL  isKnocked;
@end

@interface SRSnapshot : NSObject
@property (nonatomic, strong) NSArray<SRTarget *> *targets;
@property (nonatomic, assign) CGSize screenSize;
@property (nonatomic, assign) BOOL   gameReady;
@end

@interface SREngine : NSObject

@property (nonatomic, assign) BOOL enableBox;
@property (nonatomic, assign) BOOL enableSkeleton;
@property (nonatomic, assign) BOOL enableLine;
@property (nonatomic, assign) BOOL enableName;
@property (nonatomic, assign) BOOL enableDistance;
@property (nonatomic, assign) BOOL enableHealth;
@property (nonatomic, assign) BOOL showTeammates;
@property (nonatomic, assign) CGFloat maxDistance;
@property (nonatomic, assign) CGPoint crosshair;

+ (instancetype)shared;

/// Un tick: lee el juego y devuelve lo que hay que pintar.
- (SRSnapshot *)tickWithScreenSize:(CGSize)size;

/// AIM: mueve la camara hacia el objetivo mas cercano a la mira.
- (void)runAimAssist;

/// true si hay offsets cargados y el juego esta en partida.
- (BOOL)hasLiveGame;

@end
