//SPECIAL1 JOB (OJS),'CUSTOM DATE RUN',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DEMONSTRATES CYCLE=CUSTOM (DATES=20261127,          *
//* 20261225) CALENDAR TRIGGERING. SCHEDULER KEY IS SPECIAL01 (9      *
//* CHARS) BUT THE ACTUAL JOB CARD/MEMBER NAME MUST FIT MVS'S 8-       *
//* CHARACTER LIMIT, HENCE SPECIAL1 HERE AND THE EXPLICIT              *
//* MEMBER=SPECIAL1 OVERRIDE IN OPENJES.CONTROL.                        *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.SPECIAL1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
