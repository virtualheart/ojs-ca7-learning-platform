//MONTHE01 JOB (OJS),'MONTH-END RUN',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DEMONSTRATES FREQ=MONTHEND CALENDAR TRIGGERING   *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.MONTHEND01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
