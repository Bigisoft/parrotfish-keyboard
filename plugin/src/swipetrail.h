// SPDX-FileCopyrightText: 2026 ccontino84
// SPDX-License-Identifier: LGPL-2.1-or-later
#pragma once

#include <QColor>
#include <QPointF>
#include <QQuickItem>
#include <QVector>

// The finger's path over the keys while a word is swiped (QML SwipeTrail):
// its last `length` pixels, thinner and fainter towards the tail.
class SwipeTrail : public QQuickItem
{
    Q_OBJECT
    Q_PROPERTY(QColor color MEMBER m_color NOTIFY changed)
    Q_PROPERTY(qreal lineWidth MEMBER m_lineWidth NOTIFY changed)
    Q_PROPERTY(qreal length MEMBER m_length NOTIFY changed)

public:
    explicit SwipeTrail(QQuickItem *parent = nullptr);

    Q_INVOKABLE void add(qreal x, qreal y);
    Q_INVOKABLE void clear();

signals:
    void changed();

protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override;

private:
    QColor m_color = Qt::white;
    qreal m_lineWidth = 8;
    qreal m_length = 400;
    QVector<QPointF> m_points;   // oldest first
};
