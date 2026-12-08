export TARGET = iphone:clang:latest:14.0
export ARCHS = arm64 arm64e
export DEBUG = 0

# Rootless (Dopamine / Xina / palera1n rootless) -> deja XINA/ROOTLESS en 1.
# Rootful (unc0ver / checkra1n / palera1n rootful) -> deja ROOTLESS en 0.
export ROOTLESS = 1

ifeq ($(ROOTLESS),1)
THEOS_PACKAGE_SCHEME = rootless
endif

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SensiReyes

SensiReyes_FILES = Sources/Tweak.xm \
                   Sources/SRMemory.m \
                   Sources/SRConfig.m \
                   Sources/SREngine.m \
                   Sources/SROverlay.m \
                   Sources/SRMenu.m
SensiReyes_CFLAGS = -fobjc-arc -ISources -Wno-deprecated-declarations -Wno-unused-function
SensiReyes_FRAMEWORKS = UIKit Foundation QuartzCore CoreGraphics CoreImage
SensiReyes_LIBRARIES = substrate
# El logo y el offsets.plist se instalan desde layout/ (Library/Application Support/SensiReyes)

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 FreeFire FreeFireMAX 2>/dev/null || true"
