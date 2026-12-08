//
//  Tweak.xm
//  Sensi Reyes — punto de entrada del dylib
//
//  En iOS no existe un "external" real: el proceso del juego no deja leer su
//  memoria desde fuera. La forma que funciona (la que usan todos los menus de
//  iOS) es inyectar el dylib dentro del juego con jailbreak, leer la memoria
//  desde dentro y dibujar el ESP en una ventana transparente encima.
//

#import <substrate.h>
#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import "SRConfig.h"
#import "SRMenu.h"
#import "SROverlay.h"
#import "SREngine.h"

static int sr_bootTries = 0;

static void SRBootStep(void)
{
    sr_bootTries++;

    if (!SROverlay.shared.running) [SROverlay.shared start];
    if (SROverlay.shared.running)  [SRMenu.shared show];

    if (sr_bootTries == 1 || sr_bootTries == 10) {
        NSLog(@"[SensiReyes] boot %d (overlay=%d)", sr_bootTries, SROverlay.shared.running);
    }

    if (sr_bootTries < 40 && !SROverlay.shared.running) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.75 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{ SRBootStep(); });
    }
}

static void SRStart(void)
{
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        sr_bootTries = 0;
        SRBootStep();
    });
}

%ctor
{
    @autoreleasepool {
        [SRConfig.shared load];
        NSLog(@"[SensiReyes] dylib cargado");

        NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
        NSOperationQueue *q = [NSOperationQueue mainQueue];

        [nc addObserverForName:UIApplicationDidFinishLaunchingNotification
                        object:nil queue:q
                    usingBlock:^(NSNotification *n) { SRStart(); }];

        [nc addObserverForName:UIApplicationDidBecomeActiveNotification
                        object:nil queue:q
                    usingBlock:^(NSNotification *n) {
                        if (!SROverlay.shared.running) SRStart();
                        else [SRMenu.shared show];
                    }];

        [nc addObserverForName:UIApplicationWillEnterForegroundNotification
                        object:nil queue:q
                    usingBlock:^(NSNotification *n) {
                        if (!SROverlay.shared.running) SRStart();
                    }];

        // Fallback: si la app ya estaba lanzada cuando carga el dylib.
        SRStart();
    }
}
