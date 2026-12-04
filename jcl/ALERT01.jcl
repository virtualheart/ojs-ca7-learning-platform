//ALERT01  JOB (OJS),'OR-CONDITION ALERT',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - REQUIRES *EITHER* MONITORA OR MONITORB, NOT BOTH   *
//* (WAITFORANY=MONITORA,MONITORB IN OPENJES.CONTROL) - THE          *
//* OR-CONDITION DEPENDENCY DEMONSTRATION. SEE                       *
//* doc/learning-platform/14-or-and-due-out.md.                      *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.ALERT01.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
