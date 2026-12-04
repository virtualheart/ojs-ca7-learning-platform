//ANNUAL01 JOB (OJS),'ANNUAL RUN',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DEMONSTRATES CYCLE=YEARLY (MONTHS=JAN, DOM=1)       *
//* CALENDAR TRIGGERING. ANNUAL01 IS ALREADY EXACTLY 8 CHARACTERS,    *
//* SO NO MEMBER= OVERRIDE IS NEEDED IN OPENJES.CONTROL - UNLIKE      *
//* QTRCLS01/MIDYEAR1/SPECIAL1 ALONGSIDE IT.                           *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.ANNUAL01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
