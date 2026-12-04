//MERGE01  JOB (OJS),'MERGE FEEDS',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - REQUIRES *BOTH* FEEDA01 AND FEEDB01 COMPLETE      *
//* (WAITFOR=FEEDA01,FEEDB01 IN OPENJES.CONTROL) - THE MULTI-      *
//* PREDECESSOR DEPENDENCY DEMONSTRATION. SEE                      *
//* doc/learning-platform/02-dependencies.md.                      *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.MERGE01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
