#define WIN32_LEAN_AND_MEAN
#define UNICODE
#include <windows.h>
#include <windowsx.h>
#include <mmsystem.h>
#include <math.h>
#include "Host.h"

static Frame render;
static Input dispatch;
static HDC dc;
static HFONT fonts[80];
static LARGE_INTEGER frequency;
static int width=1000, height=680;

double hostTime(void) {
    LARGE_INTEGER value;
    QueryPerformanceCounter(&value);
    return (double)value.QuadPart/frequency.QuadPart;
}

static COLORREF rgb(int n) {return RGB(n>>16,(n>>8)&255,n&255);}
void box(int x,int y,int w,int h,int color,int r) {
    SetDCBrushColor(dc,rgb(color));
    RoundRect(dc,x,y,x+w,y+h,r*2,r*2);
}
void stroke(int x,int y,int x2,int y2,int color,int size) {
    HPEN pen=CreatePen(PS_SOLID,size,rgb(color));
    HGDIOBJ old=SelectObject(dc,pen);
    MoveToEx(dc,x,y,NULL);
    LineTo(dc,x2,y2);
    SelectObject(dc,old);
    DeleteObject(pen);
}
void label(const char *text,int x,int y,int w,int size,int color,int center) {
    WCHAR s[1024];
    if (!MultiByteToWideChar(CP_UTF8,0,text,-1,s,1024)) return;
    if (size<1 || size>=80) return;
    if(!fonts[size]) fonts[size]=CreateFontW(-size,0,0,0,size>=19?FW_BOLD:FW_NORMAL,
        0,0,0,DEFAULT_CHARSET,0,0,CLEARTYPE_QUALITY,0,L"Microsoft YaHei UI");
    SelectObject(dc,fonts[size]);
    SetTextColor(dc,rgb(color));
    RECT area={x,y,x+w,y+size+12};
    DrawTextW(dc,s,-1,&area,DT_SINGLELINE|DT_VCENTER|DT_END_ELLIPSIS|DT_NOPREFIX|(center?DT_CENTER:DT_LEFT));
}

// Submit 5 ms PCM blocks from a bounded cue queue. All producer and consumer
// calls run on the window thread; the device owns submitted buffers.
#define BLOCK 240
#define QUEUE 5
static HWAVEOUT sound;
static WAVEHDR headers[QUEUE];
static short samples[QUEUE][BLOCK];
static int cursor;
static double nextSample;
typedef struct {double time, frequency, amplitude;} Tone;
static Tone tones[128];
static int count;
int audioReady(void) {return sound!=NULL;}
void silence(void) {
    count=0;
    if(sound) waveOutReset(sound);
    nextSample=0;
    cursor=0;
}
void playTone(double when,int tone,double volume) {
    static const double frequencies[]={1160,1750,830,540,690};
    if(!sound || count==128 || tone<0 || tone>4) return;
    tones[count++]=(Tone){fmax(when,nextSample),frequencies[tone],volume};
}
static void pump(void) {
    if(!sound) return;
    double now=hostTime();
    if(nextSample<now) nextSample=now;
    for(int b=0;b<QUEUE;b++) {
        WAVEHDR *header=headers+cursor;
        if(header->dwFlags&WHDR_INQUEUE) break;
        for(int i=count-1;i>=0;i--)
            if(tones[i].time+0.016<nextSample) tones[i]=tones[--count];
        for(int j=0;j<BLOCK;j++) {
            double value=0;
            for(int i=0;i<count;i++){
                double t=nextSample+j/48000.0-tones[i].time;
                if(t>=0 && t<0.016) value+=tones[i].amplitude*sin(t*6.2831853*tones[i].frequency)*exp(-330*t);
            }
            samples[cursor][j]=(short)(fmax(-1,fmin(1,value))*26000);
        }
        if(waveOutWrite(sound,header,sizeof(*header))!=MMSYSERR_NOERROR) break;
        nextSample+=0.005;
        cursor=(cursor+1)%QUEUE;
    }
}

static LRESULT CALLBACK procedure(HWND window,UINT msg,WPARAM w,LPARAM l) {
    switch(msg){
    case WM_SIZE:
        width=max(1,LOWORD(l)); height=max(1,HIWORD(l)); return 0;
    case WM_GETMINMAXINFO:
        ((MINMAXINFO*)l)->ptMinTrackSize=(POINT){760,560};return 0;
    case WM_KEYDOWN: case WM_KEYUP: {
        if(msg==WM_KEYDOWN && (l&(1LL<<30))) return 0;
        DWORD age=GetTickCount()-(DWORD)GetMessageTime();
        dispatch(msg==WM_KEYDOWN?1:2,(int)w,GetKeyState(VK_SHIFT)<0,hostTime()-min(age,500)/1000.0);
        return 0;
    }
    case WM_LBUTTONDOWN:
        dispatch(3,GET_X_LPARAM(l)*1000/width,GET_Y_LPARAM(l)*680/height,hostTime());return 0;
    case WM_KILLFOCUS: dispatch(4,0,0,hostTime());return 0;
    case WM_ERASEBKGND:return 1;
    case WM_PAINT: {
        PAINTSTRUCT ps;
        HDC screen=BeginPaint(window,&ps);
        dc=CreateCompatibleDC(screen);
        HBITMAP buffer=CreateCompatibleBitmap(screen,width,height);
        HGDIOBJ old=SelectObject(dc,buffer);
        SetMapMode(dc,MM_ANISOTROPIC);
        SetWindowExtEx(dc,1000,680,NULL);
        SetViewportExtEx(dc,width,height,NULL);
        SelectObject(dc,GetStockObject(DC_BRUSH));
        SelectObject(dc,GetStockObject(NULL_PEN));
        SetBkMode(dc,TRANSPARENT);
        render(hostTime());
        SetMapMode(dc,MM_TEXT);
        BitBlt(screen,0,0,width,height,dc,0,0,SRCCOPY);
        SelectObject(dc,old);
        DeleteObject(buffer);
        DeleteDC(dc);
        EndPaint(window,&ps);
        return 0;
    }
    case WM_DESTROY:PostQuitMessage(0);return 0;
    }
    return DefWindowProcW(window,msg,w,l);
}
int hostRun(Frame frame,Input input,int smoke){
    render=frame;dispatch=input;
    QueryPerformanceFrequency(&frequency);
    SetProcessDPIAware();
    WNDCLASSW wc={0};
    wc.lpfnWndProc=procedure;
    wc.hInstance=GetModuleHandleW(NULL);
    wc.lpszClassName=L"MyTrillWindow";
    wc.hCursor=LoadCursorW(NULL,IDC_ARROW);
    if(!RegisterClassW(&wc)) return 1;
    HWND window=CreateWindowW(wc.lpszClassName,L"mytrill",WS_OVERLAPPEDWINDOW,
        CW_USEDEFAULT,CW_USEDEFAULT,1020,730,NULL,NULL,wc.hInstance,NULL);
    if(!window)return 2;
    WAVEFORMATEX fmt={WAVE_FORMAT_PCM,1,48000,96000,2,16,0};
    if(waveOutOpen(&sound,WAVE_MAPPER,&fmt,0,0,CALLBACK_NULL)==MMSYSERR_NOERROR){
        for(int i=0;i<QUEUE;i++){
            headers[i].lpData=(LPSTR)samples[i];headers[i].dwBufferLength=sizeof(samples[i]);
            waveOutPrepareHeader(sound,headers+i,sizeof(WAVEHDR));
        }
    } else sound=NULL;
    timeBeginPeriod(1);
    ShowWindow(window,SW_SHOW);
    double redraw=0;
    MSG m;
    int frames=0;
    for(;;){
        while(PeekMessageW(&m,NULL,0,0,PM_REMOVE)){
            if(m.message==WM_QUIT)goto done;
            TranslateMessage(&m);DispatchMessageW(&m);
        }
        pump();
        if(hostTime()>=redraw){
            redraw=hostTime()+0.008;
            InvalidateRect(window,NULL,FALSE); UpdateWindow(window);
            if(smoke && ++frames==5) DestroyWindow(window);
        }
        MsgWaitForMultipleObjects(0,NULL,FALSE,2,QS_ALLINPUT);
    }
done:
    timeEndPeriod(1);
    silence();
    if(sound){
        for(int i=0;i<QUEUE;i++)waveOutUnprepareHeader(sound,headers+i,sizeof(WAVEHDR));
        waveOutClose(sound);
    }
    for(int i=0;i<80;i++)if(fonts[i])DeleteObject(fonts[i]);
    return 0;
}
