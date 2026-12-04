//MIDYEAR1 JOB (OJS),'SEMIANNUAL CLOSE',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DEMONSTRATES CYCLE=SEMIANNUAL (MONTHS=JUN,DEC,      *
//* DOM=30) CALENDAR TRIGGERING. SCHEDULER KEY IS MIDYEAR01 (9       *
//* CHARS) BUT THE ACTUAL JOB CARD/MEMBER NAME MUST FIT MVS'S 8-      *
//* CHARACTER LIMIT, HENCE MIDYEAR1 HERE AND THE EXPLICIT             *
//* MEMBER=MIDYEAR1 OVERRIDE IN OPENJES.CONTROL.                       *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.MIDYEAR1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
