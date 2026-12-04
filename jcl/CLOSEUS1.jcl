//CLOSEUS1 JOB (OJS),'US REGION CLOSE',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - ONE OF THREE INDEPENDENT REGIONAL CLOSE JOBS.       *
//* GLCONSOL FIRES ONLY ONCE THIS, CLOSEEU1, AND CLOSEAP1 HAVE ALL   *
//* COMPLETED - THE THREE-WAY MULTI-PREDECESSOR, NO-TIME=            *
//* DEMONSTRATION. SEE doc/learning-platform/02-dependencies.md.      *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.CLOSEUS1.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
