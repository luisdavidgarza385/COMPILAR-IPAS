//
//  SRConfig.h
//  Sensi Reyes
//
//  Todos los valores del juego (offsets) viven aqui y se cargan desde
//  offsets.plist, asi cuando Free Fire actualiza solo cambias el plist
//  (sin recompilar).
//

#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@interface SRConfig : NSObject

@property (nonatomic, copy)   NSString *imageName;
@property (nonatomic, strong) NSArray<NSNumber *> *matchChain;

@property (nonatomic, assign) uint64_t localPlayerOff;
@property (nonatomic, assign) uint64_t entityListOff;
@property (nonatomic, assign) uint64_t entityCountOff;
@property (nonatomic, assign) uint64_t matrixOff;
@property (nonatomic, assign) uint64_t cameraOff;
@property (nonatomic, assign) uint64_t entityStride;

@property (nonatomic, assign) uint64_t posOff;
@property (nonatomic, assign) uint64_t headOff;
@property (nonatomic, assign) uint64_t healthOff;
@property (nonatomic, assign) uint64_t maxHealthOff;
@property (nonatomic, assign) uint64_t nameOff;
@property (nonatomic, assign) uint64_t teamOff;
@property (nonatomic, assign) uint64_t deadOff;
@property (nonatomic, assign) uint64_t knockedOff;
@property (nonatomic, assign) uint64_t rotationOff;

@property (nonatomic, assign) BOOL demoMode;          // dibuja ESP de prueba si no hay offsets
@property (nonatomic, assign) BOOL matrixTranspose;
@property (nonatomic, assign) CGFloat aimFov;
@property (nonatomic, assign) CGFloat aimSmooth;
@property (nonatomic, assign) BOOL aimToggle;

+ (instancetype)shared;
- (void)load;
- (void)save;
- (void)reload;

/// Ruta de la carpeta de soporte (rootless o rootful).
+ (NSString *)supportPath;
/// Ruta de un recurso (logo.png etc.) buscando en todas las ubicaciones posibles.
+ (NSString *)resourcePath:(NSString *)name;
@end
