//FEEDB01  JOB (OJS),'FEED B',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - MULTI-PREDECESSOR EXAMPLE, INDEPENDENT FEED "B".  *
//* RUNS ON ITS OWN TIME TRIGGER, UNRELATED TO FEEDA01. MERGE01     *
//* WAITS ON BOTH. SEE doc/learning-platform/02-dependencies.md.   *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.FEEDB01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
