//OJSINST  JOB (OJS),'OJS INSTALL',CLASS=A,MSGCLASS=A,
//             NOTIFY=&SYSUID
//*--------------------------------------------------------------*
//* OPENJES SCHEDULER - MAINFRAME BATCH JOB AUTOMATION SUBSYSTEM  *
//* INSTALLATION JOB                                               *
//* ALLOCATES CONTROL/STATE/LOG/HISTORY DATASETS, THE REXX/JCL/    *
//* ISPF SOURCE LIBRARIES, AND (V1.1) OJS.ASM/OJS.LOADLIB FOR THE  *
//* ASSEMBLER PREVIEW.                                            *
//* MAY BE RERUN - THE FIRST STEP DELETES THE TARGETS FIRST.      *
//*--------------------------------------------------------------*
//*--------------------------------------------------------------*
//* DELETE EXISTING TARGETS SO THIS JOB CAN BE RERUN CLEANLY      *
//*--------------------------------------------------------------*
//DELDS    EXEC PGM=IEFBR14
//D1        DD DSN=OPENJES.CONTROL,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D2        DD DSN=OPENJES.STATE,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D3        DD DSN=OPENJES.LOG,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D4        DD DSN=OPENJES.HISTORY,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D5        DD DSN=OJS.EXEC,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D6        DD DSN=USER.JCL,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D7        DD DSN=OJS.PANELS,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D8        DD DSN=OJS.MSGS,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D9        DD DSN=OJS.ASM,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D10       DD DSN=OJS.LEARN,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//D11       DD DSN=OJS.LOADLIB,DISP=(MOD,DELETE,DELETE),
//            SPACE=(TRK,0),UNIT=SYSDA
//ALLOCDS  EXEC PGM=IEFBR14
//CTL      DD   DSN=OPENJES.CONTROL,DISP=(NEW,CATLG),
//             SPACE=(TRK,(5,5)),
//             DCB=(DSORG=PS,RECFM=FB,LRECL=80,BLKSIZE=8000),
//             UNIT=SYSDA
//STATE    DD   DSN=OPENJES.STATE,DISP=(NEW,CATLG),
//             SPACE=(TRK,(5,5)),
//             DCB=(DSORG=PS,RECFM=FB,LRECL=80,BLKSIZE=8000),
//             UNIT=SYSDA
//LOG      DD   DSN=OPENJES.LOG,DISP=(NEW,CATLG),
//             SPACE=(TRK,(10,10)),
//             DCB=(DSORG=PS,RECFM=FB,LRECL=80,BLKSIZE=8000),
//             UNIT=SYSDA
//HISTORY  DD   DSN=OPENJES.HISTORY,DISP=(NEW,CATLG),
//             SPACE=(TRK,(10,10)),
//             DCB=(DSORG=PS,RECFM=FB,LRECL=80,BLKSIZE=8000),
//             UNIT=SYSDA
//EXECLIB  DD   DSN=OJS.EXEC,DISP=(NEW,CATLG),
//             SPACE=(TRK,(10,10,10)),
//             DCB=(RECFM=FB,LRECL=80,BLKSIZE=8000,DSORG=PO),
//             UNIT=SYSDA
//JCLLIB   DD   DSN=USER.JCL,DISP=(NEW,CATLG),
//             SPACE=(TRK,(5,5,10)),
//             DCB=(RECFM=FB,LRECL=80,BLKSIZE=8000,DSORG=PO),
//             UNIT=SYSDA
//PANLIB   DD   DSN=OJS.PANELS,DISP=(NEW,CATLG),
//             SPACE=(TRK,(5,5,10)),
//             DCB=(RECFM=FB,LRECL=80,BLKSIZE=8000,DSORG=PO),
//             UNIT=SYSDA
//MSGLIB   DD   DSN=OJS.MSGS,DISP=(NEW,CATLG),
//             SPACE=(TRK,(5,5,5)),
//             DCB=(RECFM=FB,LRECL=80,BLKSIZE=8000,DSORG=PO),
//             UNIT=SYSDA
//ASMLIB   DD   DSN=OJS.ASM,DISP=(NEW,CATLG),
//             SPACE=(TRK,(10,10,10)),
//             DCB=(RECFM=FB,LRECL=80,BLKSIZE=8000,DSORG=PO),
//             UNIT=SYSDA
//LEARNLIB DD   DSN=OJS.LEARN,DISP=(NEW,CATLG),
//             SPACE=(TRK,(10,10,10)),
//             DCB=(RECFM=FB,LRECL=80,BLKSIZE=8000,DSORG=PO),
//             UNIT=SYSDA
//LOADLIB  DD   DSN=OJS.LOADLIB,DISP=(NEW,CATLG),
//             SPACE=(TRK,(10,10,5)),
//             DCB=(RECFM=U,BLKSIZE=19069,DSORG=PO),
//             UNIT=SYSDA
