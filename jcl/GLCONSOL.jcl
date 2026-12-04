//GLCONSOL JOB (OJS),'GL CONSOLIDATION',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - DEPENDS ON *ALL THREE* CLOSEUS1, CLOSEEU1, AND      *
//* CLOSEAP1 (WAITFOR=CLOSEUS1,CLOSEEU1,CLOSEAP1 IN                  *
//* OPENJES.CONTROL) - DELIBERATELY HAS NO TIME= FIELD AT ALL.       *
//* FIRES THE INSTANT THE LAST REGION REPORTS, WHATEVER TIME THAT     *
//* ACTUALLY IS, RATHER THAN WAITING FOR A SCHEDULED TIME ON TOP OF   *
//* THAT. SEE doc/learning-platform/02-dependencies.md.               *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.GLCONSOL.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
