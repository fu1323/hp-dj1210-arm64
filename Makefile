SRC_ROOT = hplip-3.24.4+dfsg0
HPCUPS_DIR = $(SRC_ROOT)/prnt/hpcups
COMMON_DIR = $(SRC_ROOT)/common
BUILD_DIR = build

CC = /usr/bin/clang
CXX = /usr/bin/clang++

JPEG_INC = /opt/homebrew/opt/jpeg-turbo/include
JPEG_STATIC_LIB = /opt/homebrew/opt/jpeg-turbo/lib/libjpeg.a

COMMON_FLAGS = -arch arm64 -O2 \
	-DAPDK_LITTLE_ENDIAN \
	-DDISABLE_IMAGEPROCESSOR \
	-DCONFDIR=\"/Library/Printers/hp/hplip\" \
	-I$(SRC_ROOT) \
	-I$(HPCUPS_DIR) \
	-I$(COMMON_DIR) \
	-I$(SRC_ROOT)/io/hpmud \
	-I$(JPEG_INC) \
	-Wno-deprecated-declarations \
	-Wno-deprecated-register \
	-Wno-writable-strings \
	-Wno-c++11-narrowing

CFLAGS = $(COMMON_FLAGS)
CXXFLAGS = $(COMMON_FLAGS) -std=gnu++14

CPP_SRCS = \
	$(HPCUPS_DIR)/HPCupsFilter.cpp \
	$(HPCUPS_DIR)/dbuscomm.cpp \
	$(HPCUPS_DIR)/Compressor.cpp \
	$(HPCUPS_DIR)/Mode2.cpp \
	$(HPCUPS_DIR)/Mode3.cpp \
	$(HPCUPS_DIR)/Mode9.cpp \
	$(HPCUPS_DIR)/Mode10.cpp \
	$(HPCUPS_DIR)/ModeDeltaPlus.cpp \
	$(HPCUPS_DIR)/ModeJbig.cpp \
	$(HPCUPS_DIR)/ErnieFilter.cpp \
	$(HPCUPS_DIR)/EncapsulatorFactory.cpp \
	$(HPCUPS_DIR)/Encapsulator.cpp \
	$(HPCUPS_DIR)/Pcl3.cpp \
	$(HPCUPS_DIR)/Pcl3Gui.cpp \
	$(HPCUPS_DIR)/Pcl3Gui2.cpp \
	$(HPCUPS_DIR)/LJMono.cpp \
	$(HPCUPS_DIR)/LJColor.cpp \
	$(HPCUPS_DIR)/LJFastRaster.cpp \
	$(HPCUPS_DIR)/LJJetReady.cpp \
	$(HPCUPS_DIR)/LJZjStream.cpp \
	$(HPCUPS_DIR)/LJZxStream.cpp \
	$(HPCUPS_DIR)/Job.cpp \
	$(HPCUPS_DIR)/Pipeline.cpp \
	$(HPCUPS_DIR)/Processor.cpp \
	$(HPCUPS_DIR)/RasterSender.cpp \
	$(HPCUPS_DIR)/ColorMatcher.cpp \
	$(HPCUPS_DIR)/Halftoner.cpp \
	$(HPCUPS_DIR)/Scaler.cpp \
	$(HPCUPS_DIR)/dj400ColorMaps.cpp \
	$(HPCUPS_DIR)/dj600ColorMaps.cpp \
	$(HPCUPS_DIR)/dj970ColorMaps.cpp \
	$(HPCUPS_DIR)/dj8xxColorMaps.cpp \
	$(HPCUPS_DIR)/dj4100ColorMaps.cpp \
	$(HPCUPS_DIR)/BreakTables.cpp \
	$(HPCUPS_DIR)/Utils.cpp \
	$(HPCUPS_DIR)/SystemServices.cpp \
	$(HPCUPS_DIR)/QuickConnect.cpp \
	$(HPCUPS_DIR)/ModeJpeg.cpp \
	$(HPCUPS_DIR)/Lidil.cpp \
	$(HPCUPS_DIR)/LidilCompress.cpp \
	$(HPCUPS_DIR)/dj3320ColorMaps.cpp \
	$(HPCUPS_DIR)/dj3600ColorMaps.cpp \
	$(HPCUPS_DIR)/Hbpl1.cpp \
	$(HPCUPS_DIR)/Hbpl1_Wrapper.cpp \
	$(HPCUPS_DIR)/genPCLm.cpp \
	$(HPCUPS_DIR)/genJPEGStrips.cpp \
	$(HPCUPS_DIR)/RunLenEncoding.cpp

C_SRCS = \
	$(HPCUPS_DIR)/jccolor.c \
	$(HPCUPS_DIR)/jdatadbf.c \
	$(COMMON_DIR)/utils.c

CPP_OBJS = $(patsubst $(HPCUPS_DIR)/%.cpp,$(BUILD_DIR)/%.o,$(CPP_SRCS))
C_OBJS = $(BUILD_DIR)/jccolor.o $(BUILD_DIR)/jdatadbf.o $(BUILD_DIR)/common_utils.o

all: $(BUILD_DIR)/hpcups

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

$(BUILD_DIR)/%.o: $(HPCUPS_DIR)/%.cpp | $(BUILD_DIR)
	$(CXX) $(CXXFLAGS) -c $< -o $@

$(BUILD_DIR)/jccolor.o: $(HPCUPS_DIR)/jccolor.c | $(BUILD_DIR)
	$(CC) $(CFLAGS) -I$(SRC_ROOT)/prnt/hpijs -c $< -o $@

$(BUILD_DIR)/jdatadbf.o: $(HPCUPS_DIR)/jdatadbf.c | $(BUILD_DIR)
	$(CC) $(CFLAGS) -c $< -o $@

$(BUILD_DIR)/common_utils.o: $(COMMON_DIR)/utils.c | $(BUILD_DIR)
	$(CC) $(CFLAGS) -c $< -o $@

$(BUILD_DIR)/hpcups: $(CPP_OBJS) $(C_OBJS)
	$(CXX) -arch arm64 $(CPP_OBJS) $(C_OBJS) $(JPEG_STATIC_LIB) -lcups -lz -o $@

clean:
	rm -rf $(BUILD_DIR)
