//LATERPT1 JOB (OJS),'DUE-OUT DEMONSTRATION',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DUE-OUT (LATE-JOB) DEMONSTRATION. HAS DUEOUT=0615  *
//* IN OPENJES.CONTROL - IF IT HASN'T REACHED COMPLETE BY THEN,      *
//* LQ/RQMTS/FLOW ALL SHOW IT AS LATE INSTEAD OF ITS NORMAL QUEUE     *
//* CODE. SEE doc/learning-platform/14-or-and-due-out.md.             *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.LATERPT1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
