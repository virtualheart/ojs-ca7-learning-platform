//ARCHIV01 JOB (OJS),'ARCHIVE RUN',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - STANDS IN FOR AN ARCHIVE STEP DEPENDENT ON       *
//* REPORT01 COMPLETING SUCCESSFULLY                              *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.ARCHIVE01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
