//MONITORB JOB (OJS),'MONITOR SOURCE B',CLASS=A,MSGCLASS=A
//*--------------------------------------------------------------*
//* SAMPLE JOB - OR-CONDITION DEMONSTRATION, ONE OF TWO            *
//* INDEPENDENT MONITOR SOURCES. ALERT01 FIRES ONCE *EITHER*        *
//* THIS OR MONITORA COMPLETES. SEE                                *
//* doc/learning-platform/14-or-and-due-out.md.                    *
//*--------------------------------------------------------------*
//STEP1    EXEC PGM=IEFBR14
//DD1      DD   DSN=OJS.SAMPLE.MONITORB.OUTPUT,
//             DISP=(NEW,CATLG,DELETE),
//             SPACE=(TRK,(1,1)),
//             DCB=(RECFM=FB,LRECL=80),
//             UNIT=SYSDA
