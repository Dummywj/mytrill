#pragma once
#include <stdint.h>
// Coordinates are in a logical 1000 x 680 viewport. All times are seconds.
typedef void (*Frame)(double);
typedef void (*Input)(int32_t,int32_t,int32_t,double);
int32_t hostRun(Frame frame, Input input, int32_t smoke);
double hostTime(void);
void box(int32_t x,int32_t y,int32_t w,int32_t h,int32_t color,int32_t radius);
void label(const char *text,int32_t x,int32_t y,int32_t width,int32_t size,int32_t color,int32_t center);
void stroke(int32_t x,int32_t y,int32_t x2,int32_t y2,int32_t color,int32_t width);
void playTone(double when,int32_t tone,double volume);
void silence(void);
int32_t audioReady(void);
