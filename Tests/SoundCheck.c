#include "../Nocturne/Tide.h"
#include <math.h>
#include <stdio.h>
#include <assert.h>
int main(void){
    float a[4][4]={{.85,0,.14,.60},{0,.8,.13,.42},{.08,.06,.93,.33},{0,0,.22,.96}};
    for(int i=0;i<4;i++){
        Tide *d=tideCreate();
        tideSet(d,a[i][0],a[i][1],a[i][2],a[i][3],.30,.82);
        double last=0;
        for(int m=0;m<3;m++){
            tideWake(d,.5*m);
            double sum=0,peak=0;
            for(int j=0;j<3000;j++){
                float l[441],r[441];
                tideRender(d,l,r,441);
                assert(tideBreath(d)>=0 && tideBreath(d)<=2 && tidePower(d)>0);
                if(m==0 && j==380) assert(tideBreath(d)>.9f && tideBreath(d)<1.1f);
                for(int k=0;k<441;k++){
                    assert(isfinite(l[k])&&isfinite(r[k]));
                    if(j>150)sum+=l[k]*l[k];
                    peak=fmax(peak,fabs(l[k]));
                }
            }
            double rms=sqrt(sum/(441*2849));
            printf("%d %d rms %.5f peak %.4f\n",i,m,rms,peak);
            assert(rms>last && peak<.95);
            last=rms;
        }
        tideDestroy(d);
    }
}
