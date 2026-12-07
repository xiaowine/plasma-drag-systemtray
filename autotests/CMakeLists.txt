ecm_add_tests(systemtraymodeltest.cpp sortedsystemtraymodeltest.cpp
    LINK_LIBRARIES dragtray_static Qt::Test
)

ecm_add_tests(reordergeometrytest.cpp LINK_LIBRARIES Qt::Quick Qt::Test)
