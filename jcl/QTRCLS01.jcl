//QTRCLS01 JOB (OJS),'QUARTERLY CLOSE',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DEMONSTRATES CYCLE=QUARTERLY (MONTHS=MAR,JUN,SEP,   *
//* DEC, DOM=LAST) CALENDAR TRIGGERING. SCHEDULER KEY IS QTRCLOSE01  *
//* (10 CHARS - FINE FOR THE SCHEDULER'S OWN CONTROL TABLE) BUT      *
//* THE ACTUAL JOB CARD/MEMBER NAME MUST FIT MVS'S 8-CHARACTER       *
//* LIMIT, HENCE QTRCLS01 HERE AND THE EXPLICIT MEMBER=QTRCLS01      *
//* OVERRIDE IN OPENJES.CONTROL.                                      *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.QTRCLS01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
