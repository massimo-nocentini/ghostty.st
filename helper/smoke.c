#include <assert.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
typedef struct P P;
P *pgt_new(uint32_t,uint32_t,uint32_t,uint32_t,uint64_t); void pgt_free(P*); void pgt_feed(P*,const char*,uint64_t);
int pgt_frame(P*,uint32_t*,uint32_t*,uint32_t,uint32_t*,uint32_t,uint8_t*,uint32_t); int pgt_take_reply(P*,uint8_t*,uint32_t);
int pgt_key(P*,int,int,uint32_t,uint32_t,const char*,uint32_t,uint32_t,uint8_t*,uint32_t); int pgt_resize(P*,uint32_t,uint32_t,uint32_t,uint32_t);
int pgt_mouse(P*,int,int,uint32_t,int,float,float,uint8_t*,uint32_t); int pgt_paste(P*,const char*,uint32_t,uint8_t*,uint32_t); int pgt_is_held(P*);
int main(void){ uint32_t h[32], *g=calloc(80*24*4,4), d[100]; uint8_t c[256], o[256]; P*p=pgt_new(80,24,8,16,1000000); assert(p);
 #define F(s) pgt_feed(p,s,strlen(s))
 #define FR pgt_frame(p,h,g,80*24*4,d,100,c,256)
 F("\033[1;31mRED\033[0m \033[7minv\033[0m e\xcc\x81 \xe4\xb8\xad."); int n=FR; printf("first frame %d rows\n",n); assert(n==24);
 assert(g[0]=='R' && (g[3]&1) && g[1]!=h[8]); printf("red fg=%06x default fg=%06x bg=%06x\n",g[1],h[8],h[9]);
 assert(g[4*4+1]==h[9] && g[4*4+2]==h[8]); assert((g[8*4+3]>>20)&1); assert(h[10]==12 && !memcmp(c+8,"e\xcc\x81",3));
 assert(((g[10*4+3]>>16)&3)==1 && ((g[11*4+3]>>16)&3)==2 && g[12*4]=='.');
 assert(FR==0); F("x"); n=FR; assert(n==1&&d[0]==0);
 F("\033[6n"); n=pgt_take_reply(p,o,256); o[n]=0; printf("DSR reply %s\n",o+1); assert(!strcmp((char*)o,"\033[1;15R"));
 n=pgt_key(p,1,22,2,0,"",0,'c',o,256); assert(n==1&&o[0]==3); n=pgt_key(p,1,78,0,0,"",0,0,o,256); assert(n==3&&!memcmp(o,"\033[A",3));
 F("\033[?1h"); n=pgt_key(p,1,78,0,0,"",0,0,o,256); assert(n==3&&!memcmp(o,"\033OA",3));
 n=pgt_key(p,1,21,4,0,"b",1,'b',o,256); printf("alt-b %d\n",n); assert(n==2&&o[0]==27&&o[1]=='b');
 F("\033[?1000h\033[?1006h"); n=pgt_mouse(p,0,1,0,1,20,40,o,256); o[n]=0; printf("mouse %s\n",o+1); assert(!strcmp((char*)o,"\033[<0;3;3M"));
 F("\033[?2004h"); n=pgt_paste(p,"ab",2,o,256); assert(n==14);
 F("\033[?2026h"); assert(pgt_is_held(p)); F("\033[?2026l"); assert(!pgt_is_held(p));
 assert(pgt_resize(p,100,30,8,16)==0); assert(FR==-3 && h[1]==100 && h[2]==30);
 pgt_free(p); free(g); puts("helper smoke ok"); }
