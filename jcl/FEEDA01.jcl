//FEEDA01  JOB (OJS),'FEED A',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - MULTI-PREDECESSOR EXAMPLE, INDEPENDENT FEED "A".  *
//* RUNS ON ITS OWN TIME TRIGGER, UNRELATED TO FEEDB01. MERGE01     *
//* WAITS ON BOTH. SEE doc/learning-platform/02-dependencies.md.   *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.FEEDA01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
