//OJSSTOP  JOB (OJS),'STOP OJSRES',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* RUNS THE OJSSTOP UTILITY - REQUESTS A CLEAN SHUTDOWN OF THE   *
//* RESIDENT OJSRES TASK. SAFE TO SUBMIT EVEN IF OJSRES ISN'T     *
//* CURRENTLY ACTIVE - SEE OJSSTOP.asm'S OWN HEADER COMMENTS.      *
//*--------------------------------------------------------------*
//RUN      EXEC PGM=OJSSTOP
//STEPLIB  DD   DSN=OJS.LOADLIB,DISP=SHR
//SYSUDUMP DD   SYSOUT=*
