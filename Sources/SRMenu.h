//
//  SRMenu.h
//  Sensi Reyes
//
//  Menú compacto sin logo flotante: se abre y se cierra con 3 dedos en pantalla.
//

#import <UIKit/UIKit.h>

@interface SRMenu : NSObject

+ (instancetype)shared;

/// Crea la ventana del menú (queda oculto) y engancha el gesto de 3 dedos.
- (void)show;

/// Suelta la ventana y los timers.
- (void)hide;

/// Abre / cierra el panel.
- (void)toggleMenu;

/// Aplica el "Stream mode (hide UI)": oculta el ESP y el botón flotante.
- (void)applyStreamMode;

@property (nonatomic, assign, readonly) BOOL streamMode;
@property (nonatomic, assign, readonly) BOOL panelOpen;

@end
