//
//  SROverlay.h
//  Sensi Reyes
//
//  Ventana transparente encima del juego + dibujo del ESP a 60 fps.
//

#import <UIKit/UIKit.h>

@interface SROverlay : NSObject
+ (instancetype)shared;
- (void)start;
- (void)stop;
@property (nonatomic, assign) BOOL running;

/// Stream mode: deja de dibujar el ESP pero el motor sigue leyendo
/// (el aim assist sigue funcionando).
@property (nonatomic, assign) BOOL hideESP;
@end
